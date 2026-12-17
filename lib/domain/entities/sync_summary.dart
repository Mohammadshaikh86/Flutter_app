import 'package:equatable/equatable.dart';
import 'package:contacts_manager/domain/entities/sync_operation.dart';

/// Aggregated sync queue telemetry observed by the UI.
class SyncSummary extends Equatable {
  const SyncSummary({
    this.pendingCount = 0,
    this.failedCount = 0,
    this.isSyncing = false,
    this.operations = const [],
    this.lastSyncAt,
  });

  final int pendingCount;
  final int failedCount;
  final bool isSyncing;
  final List<SyncOperation> operations;
  final DateTime? lastSyncAt;

  int get totalUnsynced => pendingCount + failedCount;
  bool get hasIssues => failedCount > 0;
  bool get hasPending => totalUnsynced > 0;

  SyncSummary copyWith({
    int? pendingCount,
    int? failedCount,
    bool? isSyncing,
    List<SyncOperation>? operations,
    DateTime? Function()? lastSyncAt,
  }) {
    return SyncSummary(
      pendingCount: pendingCount ?? this.pendingCount,
      failedCount: failedCount ?? this.failedCount,
      isSyncing: isSyncing ?? this.isSyncing,
      operations: operations ?? this.operations,
      lastSyncAt: lastSyncAt != null ? lastSyncAt() : this.lastSyncAt,
    );
  }

  @override
  List<Object?> get props => [
        pendingCount,
        failedCount,
        isSyncing,
        operations,
        lastSyncAt,
      ];
}

/// Outcome metadata of a page fetch or search synchronization call.
class PageSyncResult extends Equatable {
  const PageSyncResult({
    required this.fetchedCount,
    required this.totalRemote,
    required this.hasMore,
    required this.fromRemote,
  });

  final int fetchedCount;
  final int totalRemote;
  final bool hasMore;
  final bool fromRemote;

  @override
  List<Object?> get props => [fetchedCount, totalRemote, hasMore, fromRemote];
}
