import 'dart:io';
import 'package:dio/dio.dart';
import 'package:contacts_manager/core/error/app_failure.dart';

/// Builds a configured [Dio] instance for DummyJSON endpoints and maps
/// network exceptions to typed [AppFailure] subclasses.
class DioClient {
  DioClient._();

  static const String defaultBaseUrl = 'https://dummyjson.com';

  static Dio create({String baseUrl = defaultBaseUrl}) {
    return Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );
  }

  static AppFailure mapException(Object error) {
    if (error is AppFailure) return error;
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.cancel:
          return const CancelledFailure();
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.transformTimeout:
          return const TimeoutFailure();
        case DioExceptionType.connectionError:
          return const OfflineFailure(
            'Unable to reach the server. Check your internet connection.',
          );
        case DioExceptionType.badResponse:
          final status = error.response?.statusCode;
          final serverMsg = _extractServerMessage(error.response?.data);
          return ServerFailure(
            serverMsg ?? 'Server error (${status ?? 'unknown'})',
            statusCode: status,
            cause: error,
          );
        case DioExceptionType.badCertificate:
          return NetworkFailure('SSL certificate validation failed', cause: error);
        case DioExceptionType.unknown:
          if (error.error is SocketException) {
            return const OfflineFailure(
              'Network unavailable. Operating in offline mode.',
            );
          }
          return NetworkFailure(
            error.message ?? 'Unexpected network error',
            cause: error,
          );
      }
    }
    if (error is SocketException) {
      return const OfflineFailure();
    }
    return NetworkFailure(error.toString(), cause: error);
  }

  static String? _extractServerMessage(dynamic data) {
    if (data is Map<String, dynamic>) {
      final msg = data['message'];
      if (msg is String && msg.trim().isNotEmpty) {
        return msg.trim();
      }
    }
    return null;
  }
}
