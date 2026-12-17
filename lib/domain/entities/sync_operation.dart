import 'package:equatable/equatable.dart';

/// Operation types stored in the persistent offline sync queue.
enum SyncOperationType {
  create,
  update,
  delete;

  static SyncOperationType fromString(String value) {
    return SyncOperationType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SyncOperationType.update,
    );
  }
}

/// Persistent queue entry representing a pending or failed local mutation.
class SyncOperation extends Equatable {
  const SyncOperation({
    required this.id,
    required this.contactLocalId,
    required this.type,
    required this.payloadJson,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
    required this.createdAt,
  });

  final String id;
  final String contactLocalId;
  final SyncOperationType type;
  final String payloadJson;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;
  final DateTime createdAt;

  bool get hasFailed => lastError != null && retryCount > 0;

  SyncOperation copyWith({
    String? id,
    String? contactLocalId,
    SyncOperationType? type,
    String? payloadJson,
    int? retryCount,
    DateTime? Function()? nextRetryAt,
    String? Function()? lastError,
    DateTime? createdAt,
  }) {
    return SyncOperation(
      id: id ?? this.id,
      contactLocalId: contactLocalId ?? this.contactLocalId,
      type: type ?? this.type,
      payloadJson: payloadJson ?? this.payloadJson,
      retryCount: retryCount ?? this.retryCount,
      nextRetryAt: nextRetryAt != null ? nextRetryAt() : this.nextRetryAt,
      lastError: lastError != null ? lastError() : this.lastError,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        contactLocalId,
        type,
        payloadJson,
        retryCount,
        nextRetryAt,
        lastError,
        createdAt,
      ];
}
