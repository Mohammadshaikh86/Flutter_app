import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';

/// Emits initial connectivity status and updates reactively on network changes.
final connectivityStatusProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield await service.isConnected;
  yield* service.onConnectivityChanged;
});

/// Emits live pending/failed sync counts and operations from local SQLite.
final syncSummaryProvider = StreamProvider<SyncSummary>((ref) {
  final repo = ref.watch(contactsRepositoryProvider);
  return repo.watchSyncSummary();
});

/// Coordinates automatic queue flushing when connectivity returns, plus manual retries.
class SyncAutoFlushController extends Notifier<void> {
  bool? _wasOnline;

  @override
  void build() {
    ref.listen<AsyncValue<bool>>(
      connectivityStatusProvider,
      (previous, next) {
        final isOnline = next.value;
        if (isOnline == null) return;
        final transitionedOnline = _wasOnline == false && isOnline;
        final startedOnline = _wasOnline == null && isOnline;
        _wasOnline = isOnline;
        if (transitionedOnline || startedOnline) {
          unawaited(ref.read(flushSyncQueueUseCaseProvider).call());
        }
      },
      fireImmediately: true,
    );
  }

  Future<void> syncNow() {
    return ref.read(flushSyncQueueUseCaseProvider).call(ignoreBackoff: true);
  }

  Future<void> retryFailed() {
    return ref.read(retryFailedSyncsUseCaseProvider).call();
  }
}

final syncAutoFlushControllerProvider =
    NotifierProvider<SyncAutoFlushController, void>(
  SyncAutoFlushController.new,
);
