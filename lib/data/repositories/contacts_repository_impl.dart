import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import 'package:contacts_manager/core/error/app_failure.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/data/datasources/local/contacts_local_datasource.dart';
import 'package:contacts_manager/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/data/models/contact_dto.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_operation.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

typedef Clock = DateTime Function();
typedef BackoffCalculator = Duration Function(int retryCount);

/// Offline-first implementation of [ContactsRepository] backed by SQLite
/// (single source of truth) and DummyJSON remote API.
class ContactsRepositoryImpl implements ContactsRepository {
  ContactsRepositoryImpl({
    required ContactsLocalDataSource localDataSource,
    required ContactsRemoteDataSource remoteDataSource,
    required ConnectivityService connectivityService,
    Uuid? uuid,
    Clock? clock,
    BackoffCalculator? backoffCalculator,
    this.maxAutoRetries = 5,
  })  : _local = localDataSource,
        _remote = remoteDataSource,
        _connectivity = connectivityService,
        _uuid = uuid ?? const Uuid(),
        _now = clock ?? (() => DateTime.now().toUtc()),
        _backoffCalculator = backoffCalculator ?? defaultBackoff;

  final ContactsLocalDataSource _local;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final Uuid _uuid;
  final Clock _now;
  final BackoffCalculator _backoffCalculator;
  final int maxAutoRetries;

  bool _isSyncing = false;
  DateTime? _lastSyncAt;
  Timer? _retryTimer;
  final StreamController<void> _syncMetaController =
      StreamController<void>.broadcast();

  /// Exponential backoff: 2s, 4s, 8s, 16s, 32s... capped at 5 minutes.
  static Duration defaultBackoff(int retryCount) {
    final exponent = math.min(retryCount, 8);
    final seconds = math.min(300, 2 * math.pow(2, exponent).toInt());
    return Duration(seconds: seconds);
  }

  void _notifySyncMetaChanged() {
    if (!_syncMetaController.isClosed) {
      _syncMetaController.add(null);
    }
  }

  @override
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) {
    return _local.watchContacts(query: query, sort: sort);
  }

  @override
  Stream<Contact?> watchContact(String localId) => _local.watchContact(localId);

  @override
  Stream<SyncSummary> watchSyncSummary() {
    late StreamController<SyncSummary> controller;
    StreamSubscription<List<SyncOperation>>? queueSub;
    StreamSubscription<void>? metaSub;
    List<SyncOperation> latestOps = const [];

    void emitSummary() {
      if (controller.isClosed) return;
      final failed = latestOps.where((op) => op.hasFailed).length;
      final pending = latestOps.length - failed;
      controller.add(
        SyncSummary(
          pendingCount: pending,
          failedCount: failed,
          isSyncing: _isSyncing,
          operations: latestOps,
          lastSyncAt: _lastSyncAt,
        ),
      );
    }

    controller = StreamController<SyncSummary>(
      onListen: () {
        emitSummary();
        queueSub = _local.watchSyncQueue().listen(
          (ops) {
            latestOps = ops;
            emitSummary();
          },
          onError: (Object err, StackTrace st) {
            if (!controller.isClosed) controller.addError(err, st);
          },
        );
        metaSub = _syncMetaController.stream.listen((_) => emitSummary());
      },
      onCancel: () async {
        await queueSub?.cancel();
        await metaSub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Future<List<Contact>> getLocalContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) {
    return _local.getContacts(query: query, sort: sort);
  }

  @override
  Future<Contact?> getLocalContact(String localId) {
    return _local.getContact(localId);
  }

  @override
  Future<PageSyncResult> fetchPage({
    required int limit,
    required int skip,
  }) async {
    if (!await _connectivity.isConnected) {
      throw const OfflineFailure();
    }
    final response = await _remote.fetchUsers(limit: limit, skip: skip);
    final entities = response.users.map((dto) => dto.toEntity()).toList();
    await _local.upsertRemoteContacts(entities);
    return PageSyncResult(
      fetchedCount: response.users.length,
      totalRemote: response.total,
      hasMore: response.hasMore,
      fromRemote: true,
    );
  }

  @override
  Future<PageSyncResult> syncSearch({
    required String query,
    required int limit,
    required int skip,
    Object? cancelToken,
  }) async {
    if (!await _connectivity.isConnected) {
      return const PageSyncResult(
        fetchedCount: 0,
        totalRemote: 0,
        hasMore: false,
        fromRemote: false,
      );
    }

    final response = await _remote.searchUsers(
      query: query,
      limit: limit,
      skip: skip,
      cancelToken: cancelToken is CancelToken ? cancelToken : null,
    );
    final entities = response.users.map((dto) => dto.toEntity()).toList();
    await _local.upsertRemoteContacts(entities);

    return PageSyncResult(
      fetchedCount: response.users.length,
      totalRemote: response.total,
      hasMore: response.hasMore,
      fromRemote: true,
    );
  }

  @override
  Future<void> refreshContactDetail(String localId) async {
    final existing = await _local.getContact(localId);
    if (existing == null || existing.remoteId == null) return;
    if (existing.syncStatus != SyncStatus.synced) return;
    if (!await _connectivity.isConnected) return;

    final remoteDto = await _remote.fetchUserDetail(existing.remoteId!);
    await _local.upsertRemoteDetail(
      remoteDto.toEntity().copyWith(localId: existing.localId),
    );
  }

  @override
  Future<Contact> createContact(ContactDraft draft) async {
    final now = _now();
    final localId = _uuid.v4();
    final contact = Contact(
      localId: localId,
      remoteId: null,
      firstName: draft.firstName.trim(),
      lastName: draft.lastName.trim(),
      email: draft.email.trim(),
      phone: draft.phone.trim(),
      companyName: _trimOrNull(draft.companyName),
      jobTitle: _trimOrNull(draft.jobTitle),
      city: _trimOrNull(draft.city),
      addressLine: _trimOrNull(draft.addressLine),
      country: _trimOrNull(draft.country),
      syncStatus: SyncStatus.pending,
      isDeleted: false,
      updatedAt: now,
    );

    final op = SyncOperation(
      id: _uuid.v4(),
      contactLocalId: localId,
      type: SyncOperationType.create,
      payloadJson: ContactDto.encodeDraftPayload(draft),
      createdAt: now,
    );

    await _local.insertCreatedContact(contact, op);
    unawaited(flushSyncQueue());
    return contact;
  }

  @override
  Future<Contact> updateContact(String localId, ContactDraft draft) async {
    final existing = await _local.getContact(localId);
    if (existing == null) {
      throw const CacheFailure('Contact no longer exists locally.');
    }

    final now = _now();
    final updated = existing.copyWith(
      firstName: draft.firstName.trim(),
      lastName: draft.lastName.trim(),
      email: draft.email.trim(),
      phone: draft.phone.trim(),
      companyName: () => _trimOrNull(draft.companyName),
      jobTitle: () => _trimOrNull(draft.jobTitle),
      city: () => _trimOrNull(draft.city),
      addressLine: () => _trimOrNull(draft.addressLine),
      country: () => _trimOrNull(draft.country),
      syncStatus: SyncStatus.pending,
      lastSyncError: () => null,
      updatedAt: now,
    );

    final fallbackOp = SyncOperation(
      id: _uuid.v4(),
      contactLocalId: localId,
      type: SyncOperationType.update,
      payloadJson: ContactDto.encodeDraftPayload(draft),
      createdAt: now,
    );

    await _local.updateContactAndEnqueue(updated, fallbackOp);
    unawaited(flushSyncQueue());
    return updated;
  }

  @override
  Future<void> deleteContact(String localId) async {
    final now = _now();
    final fallbackOp = SyncOperation(
      id: _uuid.v4(),
      contactLocalId: localId,
      type: SyncOperationType.delete,
      payloadJson: '{}',
      createdAt: now,
    );

    final queuedRemoteDelete = await _local.deleteContactAndReconcileQueue(
      localId,
      fallbackOp,
    );
    if (queuedRemoteDelete) {
      unawaited(flushSyncQueue());
    }
  }

  @override
  Future<void> flushSyncQueue({bool ignoreBackoff = false}) async {
    if (_isSyncing) return;
    if (!await _connectivity.isConnected) return;

    _isSyncing = true;
    _retryTimer?.cancel();
    _notifySyncMetaChanged();

    try {
      final ops = await _local.getDueSyncOperations(
        _now(),
        ignoreBackoff: ignoreBackoff,
      );

      for (final op in ops) {
        if (!await _connectivity.isConnected) {
          break;
        }
        if (!ignoreBackoff && op.retryCount >= maxAutoRetries) {
          continue;
        }

        try {
          final assignedRemoteId = await _executeSyncOperation(op);
          await _local.markOperationSucceeded(
            operation: op,
            assignedRemoteId: assignedRemoteId,
          );
          _lastSyncAt = _now();
        } catch (err) {
          final failure = err is AppFailure
              ? err
              : NetworkFailure(err.toString(), cause: err);

          final nextRetryCount = op.retryCount + 1;
          final delay = _backoffCalculator(op.retryCount);
          final nextRetryAt = _now().add(delay);

          await _local.markOperationFailed(
            operation: op,
            nextRetryCount: nextRetryCount,
            nextRetryAt: nextRetryAt,
            errorMessage: failure.message,
          );

          if (failure is OfflineFailure) {
            // Stop flushing remaining items once connectivity drops mid-sync.
            break;
          }
        }
      }

      await _scheduleNextBackoffFlush();
    } finally {
      _isSyncing = false;
      _notifySyncMetaChanged();
    }
  }

  @override
  Future<void> retryFailedSyncs() async {
    await _local.resetFailedOperationsBackoff();
    await flushSyncQueue(ignoreBackoff: true);
  }

  Future<int?> _executeSyncOperation(SyncOperation op) async {
    final payload = jsonDecode(op.payloadJson) as Map<String, dynamic>;
    switch (op.type) {
      case SyncOperationType.create:
        return _remote.createUser(payload);
      case SyncOperationType.update:
        final contact = await _local.getContact(op.contactLocalId);
        final remoteId = contact?.remoteId;
        if (remoteId == null) {
          return _remote.createUser(payload);
        }
        await _remote.updateUser(remoteId, payload);
        return null;
      case SyncOperationType.delete:
        final remoteId = payload['remoteId'] as int?;
        if (remoteId != null) {
          await _remote.deleteUser(remoteId);
        }
        return null;
    }
  }

  Future<void> _scheduleNextBackoffFlush() async {
    final allOps = await _local.getAllSyncOperations();
    final eligible = allOps.where(
      (op) => op.nextRetryAt != null && op.retryCount < maxAutoRetries,
    );
    if (eligible.isEmpty) return;

    DateTime? earliest;
    for (final op in eligible) {
      final t = op.nextRetryAt!;
      if (earliest == null || t.isBefore(earliest)) {
        earliest = t;
      }
    }
    if (earliest == null) return;

    final delay = earliest.difference(_now());
    final clampedDelay =
        delay.isNegative ? const Duration(milliseconds: 250) : delay;

    _retryTimer?.cancel();
    _retryTimer = Timer(clampedDelay, () {
      unawaited(flushSyncQueue());
    });
  }

  String? _trimOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> dispose() async {
    _retryTimer?.cancel();
    await _syncMetaController.close();
  }
}
