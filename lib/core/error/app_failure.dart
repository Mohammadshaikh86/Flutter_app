import 'package:equatable/equatable.dart';

/// Base sealed class for typed domain/data failures across the application.
sealed class AppFailure extends Equatable implements Exception {
  const AppFailure(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  List<Object?> get props => [message, cause];
}

final class OfflineFailure extends AppFailure {
  const OfflineFailure([
    super.message = 'No internet connection. Changes are saved locally.',
  ]);
}

final class NetworkFailure extends AppFailure {
  const NetworkFailure(super.message, {super.cause});
}

final class TimeoutFailure extends AppFailure {
  const TimeoutFailure([
    super.message = 'Request timed out. Please try again.',
  ]);
}

final class ServerFailure extends AppFailure {
  const ServerFailure(
    super.message, {
    this.statusCode,
    super.cause,
  });

  final int? statusCode;

  @override
  List<Object?> get props => [message, statusCode, cause];
}

final class CacheFailure extends AppFailure {
  const CacheFailure(super.message, {super.cause});
}

final class ValidationFailure extends AppFailure {
  const ValidationFailure(super.message);
}

final class CancelledFailure extends AppFailure {
  const CancelledFailure([super.message = 'Request was cancelled.']);
}
