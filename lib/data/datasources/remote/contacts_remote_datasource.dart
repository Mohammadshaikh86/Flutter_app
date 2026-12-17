import 'package:dio/dio.dart';
import 'package:contacts_manager/core/network/dio_client.dart';
import 'package:contacts_manager/data/models/contact_dto.dart';

/// Remote API contract for fetching and mutating contacts on DummyJSON.
abstract interface class ContactsRemoteDataSource {
  Future<PaginatedUsersResponse> fetchUsers({
    required int limit,
    required int skip,
  });

  Future<PaginatedUsersResponse> searchUsers({
    required String query,
    required int limit,
    required int skip,
    CancelToken? cancelToken,
  });

  Future<ContactDto> fetchUserDetail(int remoteId);

  Future<int?> createUser(Map<String, dynamic> payload);

  Future<void> updateUser(int remoteId, Map<String, dynamic> payload);

  Future<void> deleteUser(int remoteId);
}

class DummyJsonRemoteDataSource implements ContactsRemoteDataSource {
  DummyJsonRemoteDataSource(this._dio);

  final Dio _dio;

  @override
  Future<PaginatedUsersResponse> fetchUsers({
    required int limit,
    required int skip,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users',
        queryParameters: {'limit': limit, 'skip': skip},
      );
      return PaginatedUsersResponse.fromJson(response.data ?? const {});
    } catch (e) {
      throw DioClient.mapException(e);
    }
  }

  @override
  Future<PaginatedUsersResponse> searchUsers({
    required String query,
    required int limit,
    required int skip,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/search',
        queryParameters: {'q': query, 'limit': limit, 'skip': skip},
        cancelToken: cancelToken,
      );
      return PaginatedUsersResponse.fromJson(response.data ?? const {});
    } catch (e) {
      throw DioClient.mapException(e);
    }
  }

  @override
  Future<ContactDto> fetchUserDetail(int remoteId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/users/$remoteId');
      return ContactDto.fromDummyJson(response.data ?? const {});
    } catch (e) {
      throw DioClient.mapException(e);
    }
  }

  @override
  Future<int?> createUser(Map<String, dynamic> payload) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/users/add',
        data: payload,
      );
      final rawId = response.data?['id'];
      return rawId is int ? rawId : int.tryParse('$rawId');
    } catch (e) {
      throw DioClient.mapException(e);
    }
  }

  @override
  Future<void> updateUser(int remoteId, Map<String, dynamic> payload) async {
    try {
      await _dio.put<Map<String, dynamic>>(
        '/users/$remoteId',
        data: payload,
      );
    } catch (e) {
      throw DioClient.mapException(e);
    }
  }

  @override
  Future<void> deleteUser(int remoteId) async {
    try {
      await _dio.delete<Map<String, dynamic>>('/users/$remoteId');
    } catch (e) {
      throw DioClient.mapException(e);
    }
  }
}
