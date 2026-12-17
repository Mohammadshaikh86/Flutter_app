import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/core/error/app_failure.dart';
import 'package:contacts_manager/core/network/dio_client.dart';
import 'package:contacts_manager/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/data/models/contact_dto.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

class MockDio extends Mock implements Dio {}

void main() {
  late MockDio mockDio;
  late DummyJsonRemoteDataSource remote;

  setUp(() {
    mockDio = MockDio();
    remote = DummyJsonRemoteDataSource(mockDio);
  });

  test('fetchUsers parses paginated DummyJSON payload including missing fields', () async {
    when(
      () => mockDio.get<Map<String, dynamic>>(
        '/users',
        queryParameters: {'limit': 20, 'skip': 0},
      ),
    ).thenAnswer(
      (_) async => Response<Map<String, dynamic>>(
        requestOptions: RequestOptions(path: '/users'),
        statusCode: 200,
        data: {
          'users': [
            {
              'id': 1,
              'firstName': 'Emily',
              'lastName': 'Johnson',
              'email': 'emily@dummyjson.com',
              'phone': '+81 965-431-3024',
              'address': {'city': 'Phoenix', 'country': 'United States'},
              'company': {'name': 'Dooley Inc', 'title': 'Sales Manager'},
            },
            {
              'id': 2,
              'firstName': 'Minimal',
            },
          ],
          'total': 208,
          'skip': 0,
          'limit': 20,
        },
      ),
    );

    final res = await remote.fetchUsers(limit: 20, skip: 0);
    expect(res.total, 208);
    expect(res.hasMore, isTrue);
    expect(res.users, hasLength(2));
    expect(res.users.first.city, 'Phoenix');
    expect(res.users.first.companyName, 'Dooley Inc');
    expect(res.users.last.email, '');
    expect(res.users.last.phone, '');
  });

  test('createUser, updateUser, deleteUser, and fetchUserDetail call expected endpoints', () async {
    final payload = ContactDto.draftToDummyJsonPayload(
      const ContactDraft(
        firstName: 'Ada',
        lastName: 'Lovelace',
        email: 'ada@meru.dev',
        phone: '+1 555 000 1234',
        companyName: 'Analytical',
        city: 'London',
      ),
    );

    when(() => mockDio.post<Map<String, dynamic>>('/users/add', data: payload))
        .thenAnswer(
      (_) async => Response<Map<String, dynamic>>(
        requestOptions: RequestOptions(path: '/users/add'),
        statusCode: 201,
        data: {'id': 209},
      ),
    );
    when(() => mockDio.put<Map<String, dynamic>>('/users/1', data: payload))
        .thenAnswer(
      (_) async => Response<Map<String, dynamic>>(
        requestOptions: RequestOptions(path: '/users/1'),
        statusCode: 200,
        data: {'id': 1},
      ),
    );
    when(() => mockDio.delete<Map<String, dynamic>>('/users/1')).thenAnswer(
      (_) async => Response<Map<String, dynamic>>(
        requestOptions: RequestOptions(path: '/users/1'),
        statusCode: 200,
        data: {'id': 1, 'isDeleted': true},
      ),
    );
    when(() => mockDio.get<Map<String, dynamic>>('/users/1')).thenAnswer(
      (_) async => Response<Map<String, dynamic>>(
        requestOptions: RequestOptions(path: '/users/1'),
        statusCode: 200,
        data: {'id': 1, 'firstName': 'Ada', 'email': 'a@b.co', 'phone': '1234567'},
      ),
    );

    expect(await remote.createUser(payload), 209);
    await remote.updateUser(1, payload);
    await remote.deleteUser(1);
    final detail = await remote.fetchUserDetail(1);
    expect(detail.firstName, 'Ada');
  });

  test('DioClient.mapException maps timeouts, server errors, cancellation, and offline', () {
    final req = RequestOptions(path: '/users');
    expect(
      DioClient.mapException(
        DioException(requestOptions: req, type: DioExceptionType.connectionTimeout),
      ),
      isA<TimeoutFailure>(),
    );
    expect(
      DioClient.mapException(
        DioException(requestOptions: req, type: DioExceptionType.cancel),
      ),
      isA<CancelledFailure>(),
    );
    expect(
      DioClient.mapException(
        DioException(
          requestOptions: req,
          type: DioExceptionType.connectionError,
          error: const SocketException('No route to host'),
        ),
      ),
      isA<OfflineFailure>(),
    );
    final serverFailure = DioClient.mapException(
      DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 503,
          data: {'message': 'Service unavailable'},
        ),
      ),
    );
    expect(serverFailure, isA<ServerFailure>());
    expect((serverFailure as ServerFailure).statusCode, 503);
    expect(serverFailure.message, 'Service unavailable');
  });
}
