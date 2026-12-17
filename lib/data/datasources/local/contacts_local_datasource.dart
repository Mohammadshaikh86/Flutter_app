import 'dart:async';
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:contacts_manager/data/datasources/local/app_database.dart';
import 'package:contacts_manager/data/models/contact_dto.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_operation.dart';

/// Local persistence contract for contacts and the pending-sync queue.
abstract interface class ContactsLocalDataSource {
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  });

  Stream<Contact?> watchContact(String localId);

  Stream<List<SyncOperation>> watchSyncQueue();

  Future<List<Contact>> getContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  });

  Future<Contact?> getContact(String localId);

  Future<void> upsertRemoteContacts(List<Contact> remoteContacts);

  Future<void> upsertRemoteDetail(Contact remoteContact);

  Future<void> insertCreatedContact(Contact contact, SyncOperation operation);

  Future<void> updateContactAndEnqueue(
    Contact updatedContact,
    SyncOperation fallbackOperation,
  );

  /// Returns true if a sync operation remains queued, false if cancelled locally.
  Future<bool> deleteContactAndReconcileQueue(
    String localId,
    SyncOperation fallbackDeleteOp,
  );

  Future<List<SyncOperation>> getDueSyncOperations(
    DateTime now, {
    bool ignoreBackoff = false,
  });

  Future<List<SyncOperation>> getAllSyncOperations();

  Future<void> markOperationSucceeded({
    required SyncOperation operation,
    int? assignedRemoteId,
  });

  Future<void> markOperationFailed({
    required SyncOperation operation,
    required int nextRetryCount,
    required DateTime nextRetryAt,
    required String errorMessage,
  });

  Future<void> resetFailedOperationsBackoff();

  Future<int> getCachedContactCount();

  Future<void> dispose();
}

class ContactsLocalDataSourceImpl implements ContactsLocalDataSource {
  ContactsLocalDataSourceImpl(this._db);

  final Database _db;
  final StreamController<void> _changesController =
      StreamController<void>.broadcast();

  void _notifyChanged() {
    if (!_changesController.isClosed) {
      _changesController.add(null);
    }
  }

  @override
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) {
    late StreamController<List<Contact>> controller;
    StreamSubscription<void>? sub;

    Future<void> emitCurrent() async {
      try {
        final items = await getContacts(query: query, sort: sort);
        if (!controller.isClosed) {
          controller.add(items);
        }
      } catch (e, st) {
        if (!controller.isClosed) {
          controller.addError(e, st);
        }
      }
    }

    controller = StreamController<List<Contact>>(
      onListen: () {
        emitCurrent();
        sub = _changesController.stream.listen((_) => emitCurrent());
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Stream<Contact?> watchContact(String localId) {
    late StreamController<Contact?> controller;
    StreamSubscription<void>? sub;

    Future<void> emitCurrent() async {
      try {
        final item = await getContact(localId);
        if (!controller.isClosed) {
          controller.add(item);
        }
      } catch (e, st) {
        if (!controller.isClosed) {
          controller.addError(e, st);
        }
      }
    }

    controller = StreamController<Contact?>(
      onListen: () {
        emitCurrent();
        sub = _changesController.stream.listen((_) => emitCurrent());
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Stream<List<SyncOperation>> watchSyncQueue() {
    late StreamController<List<SyncOperation>> controller;
    StreamSubscription<void>? sub;

    Future<void> emitCurrent() async {
      try {
        final ops = await getAllSyncOperations();
        if (!controller.isClosed) {
          controller.add(ops);
        }
      } catch (e, st) {
        if (!controller.isClosed) {
          controller.addError(e, st);
        }
      }
    }

    controller = StreamController<List<SyncOperation>>(
      onListen: () {
        emitCurrent();
        sub = _changesController.stream.listen((_) => emitCurrent());
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Future<List<Contact>> getContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) async {
    final trimmed = query.trim().toLowerCase();
    final whereParts = <String>['is_deleted = 0'];
    final args = <Object?>[];

    if (trimmed.isNotEmpty) {
      final pattern = '%$trimmed%';
      whereParts.add(
        "(LOWER(first_name || ' ' || last_name) LIKE ? "
        'OR LOWER(first_name) LIKE ? '
        'OR LOWER(last_name) LIKE ? '
        'OR LOWER(email) LIKE ? '
        'OR LOWER(phone) LIKE ?)',
      );
      args.addAll([pattern, pattern, pattern, pattern, pattern]);
    }

    final orderBy = switch (sort) {
      ContactSortOption.defaultOrder =>
        'CASE WHEN remote_id IS NULL THEN 0 ELSE 1 END ASC, '
            'CASE WHEN remote_id IS NULL THEN -updated_at ELSE remote_id END ASC',
      ContactSortOption.nameAsc =>
        'LOWER(first_name) ASC, LOWER(last_name) ASC',
      ContactSortOption.cityAsc =>
        "CASE WHEN city IS NULL OR TRIM(city) = '' THEN 1 ELSE 0 END ASC, "
            'LOWER(city) ASC, LOWER(first_name) ASC',
    };

    final rows = await _db.query(
      AppDatabase.contactsTable,
      where: whereParts.join(' AND '),
      whereArgs: args,
      orderBy: orderBy,
    );

    return rows.map((row) => ContactDto.fromDbMap(row).toEntity()).toList();
  }

  @override
  Future<Contact?> getContact(String localId) async {
    final rows = await _db.query(
      AppDatabase.contactsTable,
      where: 'local_id = ? AND is_deleted = 0',
      whereArgs: [localId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ContactDto.fromDbMap(rows.first).toEntity();
  }

  @override
  Future<void> upsertRemoteContacts(List<Contact> remoteContacts) async {
    if (remoteContacts.isEmpty) return;
    await _db.transaction((txn) async {
      for (final remote in remoteContacts) {
        await _upsertSingleRemote(txn, remote);
      }
    });
    _notifyChanged();
  }

  @override
  Future<void> upsertRemoteDetail(Contact remoteContact) async {
    await _db.transaction((txn) async {
      await _upsertSingleRemote(txn, remoteContact);
    });
    _notifyChanged();
  }

  Future<void> _upsertSingleRemote(Transaction txn, Contact remote) async {
    if (remote.remoteId == null) return;
    final existing = await txn.query(
      AppDatabase.contactsTable,
      where: 'remote_id = ?',
      whereArgs: [remote.remoteId],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final local = ContactDto.fromDbMap(existing.first);
      // Never overwrite pending/failed local edits or soft-deleted rows with
      // stale server snapshots (essential because DummyJSON CUD is simulated).
      if (local.syncStatus != SyncStatus.synced || local.isDeleted) {
        return;
      }
      final merged = ContactDto.fromEntity(
        remote.copyWith(localId: local.localId),
      ).toDbMap();
      await txn.update(
        AppDatabase.contactsTable,
        merged,
        where: 'local_id = ?',
        whereArgs: [local.localId],
      );
    } else {
      await txn.insert(
        AppDatabase.contactsTable,
        ContactDto.fromEntity(remote).toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  @override
  Future<void> insertCreatedContact(
    Contact contact,
    SyncOperation operation,
  ) async {
    await _db.transaction((txn) async {
      await txn.insert(
        AppDatabase.contactsTable,
        ContactDto.fromEntity(contact).toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        AppDatabase.syncQueueTable,
        _opToDbMap(operation),
      );
    });
    _notifyChanged();
  }

  @override
  Future<void> updateContactAndEnqueue(
    Contact updatedContact,
    SyncOperation fallbackOperation,
  ) async {
    await _db.transaction((txn) async {
      await txn.update(
        AppDatabase.contactsTable,
        ContactDto.fromEntity(updatedContact).toDbMap(),
        where: 'local_id = ?',
        whereArgs: [updatedContact.localId],
      );

      final existingOps = await txn.query(
        AppDatabase.syncQueueTable,
        where: 'contact_local_id = ?',
        whereArgs: [updatedContact.localId],
        orderBy: 'created_at ASC',
      );

      final createOp = existingOps.where(
        (row) => row['operation'] == SyncOperationType.create.name,
      );

      if (createOp.isNotEmpty) {
        // Coalesce: editing a not-yet-synced offline contact updates its
        // pending CREATE payload instead of queuing an impossible UPDATE.
        final id = createOp.first['id']! as String;
        await txn.update(
          AppDatabase.syncQueueTable,
          {
            'payload_json': fallbackOperation.payloadJson,
            'retry_count': 0,
            'next_retry_at': null,
            'last_error': null,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        return;
      }

      final updateOp = existingOps.where(
        (row) => row['operation'] == SyncOperationType.update.name,
      );

      if (updateOp.isNotEmpty) {
        // Coalesce consecutive offline edits into a single UPDATE payload.
        final id = updateOp.first['id']! as String;
        await txn.update(
          AppDatabase.syncQueueTable,
          {
            'payload_json': fallbackOperation.payloadJson,
            'retry_count': 0,
            'next_retry_at': null,
            'last_error': null,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        return;
      }

      await txn.insert(
        AppDatabase.syncQueueTable,
        _opToDbMap(fallbackOperation),
      );
    });
    _notifyChanged();
  }

  @override
  Future<bool> deleteContactAndReconcileQueue(
    String localId,
    SyncOperation fallbackDeleteOp,
  ) async {
    var queuedRemoteDelete = false;
    await _db.transaction((txn) async {
      final rows = await txn.query(
        AppDatabase.contactsTable,
        where: 'local_id = ?',
        whereArgs: [localId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final existing = ContactDto.fromDbMap(rows.first);
      if (existing.remoteId == null) {
        // Created offline and never synced to server: cancel pending create
        // and purge locally with zero network overhead.
        await txn.delete(
          AppDatabase.syncQueueTable,
          where: 'contact_local_id = ?',
          whereArgs: [localId],
        );
        await txn.delete(
          AppDatabase.contactsTable,
          where: 'local_id = ?',
          whereArgs: [localId],
        );
        queuedRemoteDelete = false;
        return;
      }

      // Soft-delete immediately for optimistic UI, clear pending updates, and
      // enqueue a single DELETE operation.
      await txn.update(
        AppDatabase.contactsTable,
        {
          'is_deleted': 1,
          'sync_status': SyncStatus.pending.name,
          'last_sync_error': null,
          'updated_at': DateTime.now().toUtc().millisecondsSinceEpoch,
        },
        where: 'local_id = ?',
        whereArgs: [localId],
      );

      await txn.delete(
        AppDatabase.syncQueueTable,
        where: 'contact_local_id = ? AND operation != ?',
        whereArgs: [localId, SyncOperationType.delete.name],
      );

      final existingDelete = await txn.query(
        AppDatabase.syncQueueTable,
        where: 'contact_local_id = ? AND operation = ?',
        whereArgs: [localId, SyncOperationType.delete.name],
        limit: 1,
      );

      if (existingDelete.isEmpty) {
        final payload = jsonEncode({'remoteId': existing.remoteId});
        await txn.insert(
          AppDatabase.syncQueueTable,
          _opToDbMap(fallbackDeleteOp.copyWith(payloadJson: payload)),
        );
      }
      queuedRemoteDelete = true;
    });

    _notifyChanged();
    return queuedRemoteDelete;
  }

  @override
  Future<List<SyncOperation>> getDueSyncOperations(
    DateTime now, {
    bool ignoreBackoff = false,
  }) async {
    final nowMs = now.toUtc().millisecondsSinceEpoch;
    final rows = await _db.query(
      AppDatabase.syncQueueTable,
      where: ignoreBackoff
          ? null
          : 'next_retry_at IS NULL OR next_retry_at <= ?',
      whereArgs: ignoreBackoff ? null : [nowMs],
      orderBy: 'created_at ASC',
    );
    return rows.map(_opFromDbMap).toList();
  }

  @override
  Future<List<SyncOperation>> getAllSyncOperations() async {
    final rows = await _db.query(
      AppDatabase.syncQueueTable,
      orderBy: 'created_at ASC',
    );
    return rows.map(_opFromDbMap).toList();
  }

  @override
  Future<void> markOperationSucceeded({
    required SyncOperation operation,
    int? assignedRemoteId,
  }) async {
    await _db.transaction((txn) async {
      await txn.delete(
        AppDatabase.syncQueueTable,
        where: 'id = ?',
        whereArgs: [operation.id],
      );

      if (operation.type == SyncOperationType.delete) {
        await txn.delete(
          AppDatabase.contactsTable,
          where: 'local_id = ?',
          whereArgs: [operation.contactLocalId],
        );
        return;
      }

      // Guard: only promote remote_id if no conflict with an existing cached row.
      int? safeRemoteId = assignedRemoteId;
      if (safeRemoteId != null) {
        final conflict = await txn.query(
          AppDatabase.contactsTable,
          columns: ['local_id'],
          where: 'remote_id = ? AND local_id != ?',
          whereArgs: [safeRemoteId, operation.contactLocalId],
          limit: 1,
        );
        if (conflict.isNotEmpty) {
          safeRemoteId = null;
        }
      }

      final values = <String, Object?>{
        'sync_status': SyncStatus.synced.name,
        'last_sync_error': null,
        if (safeRemoteId != null) 'remote_id': safeRemoteId,
      };

      await txn.update(
        AppDatabase.contactsTable,
        values,
        where: 'local_id = ?',
        whereArgs: [operation.contactLocalId],
      );
    });
    _notifyChanged();
  }

  @override
  Future<void> markOperationFailed({
    required SyncOperation operation,
    required int nextRetryCount,
    required DateTime nextRetryAt,
    required String errorMessage,
  }) async {
    await _db.transaction((txn) async {
      await txn.update(
        AppDatabase.syncQueueTable,
        {
          'retry_count': nextRetryCount,
          'next_retry_at': nextRetryAt.toUtc().millisecondsSinceEpoch,
          'last_error': errorMessage,
        },
        where: 'id = ?',
        whereArgs: [operation.id],
      );

      await txn.update(
        AppDatabase.contactsTable,
        {
          'sync_status': SyncStatus.failed.name,
          'last_sync_error': errorMessage,
        },
        where: 'local_id = ?',
        whereArgs: [operation.contactLocalId],
      );
    });
    _notifyChanged();
  }

  @override
  Future<void> resetFailedOperationsBackoff() async {
    await _db.transaction((txn) async {
      await txn.update(
        AppDatabase.syncQueueTable,
        {
          'next_retry_at': null,
        },
      );
      await txn.update(
        AppDatabase.contactsTable,
        {
          'sync_status': SyncStatus.pending.name,
          'last_sync_error': null,
        },
        where: 'sync_status = ?',
        whereArgs: [SyncStatus.failed.name],
      );
    });
    _notifyChanged();
  }

  @override
  Future<int> getCachedContactCount() async {
    final result = await _db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM ${AppDatabase.contactsTable} WHERE is_deleted = 0',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Map<String, Object?> _opToDbMap(SyncOperation op) {
    return {
      'id': op.id,
      'contact_local_id': op.contactLocalId,
      'operation': op.type.name,
      'payload_json': op.payloadJson,
      'retry_count': op.retryCount,
      'next_retry_at': op.nextRetryAt?.toUtc().millisecondsSinceEpoch,
      'last_error': op.lastError,
      'created_at': op.createdAt.toUtc().millisecondsSinceEpoch,
    };
  }

  SyncOperation _opFromDbMap(Map<String, Object?> row) {
    final nextRetryMs = row['next_retry_at'] as int?;
    return SyncOperation(
      id: row['id']! as String,
      contactLocalId: row['contact_local_id']! as String,
      type: SyncOperationType.fromString(row['operation']! as String),
      payloadJson: row['payload_json']! as String,
      retryCount: (row['retry_count'] as int?) ?? 0,
      nextRetryAt: nextRetryMs != null
          ? DateTime.fromMillisecondsSinceEpoch(nextRetryMs, isUtc: true)
          : null,
      lastError: row['last_error'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (row['created_at'] as int?) ?? 0,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> dispose() async {
    await _changesController.close();
  }
}
