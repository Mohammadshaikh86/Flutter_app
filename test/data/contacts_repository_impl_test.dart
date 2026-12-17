import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:contacts_manager/core/error/app_failure.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/data/datasources/local/app_database.dart';
import 'package:contacts_manager/data/datasources/local/contacts_local_datasource.dart';
import 'package:contacts_manager/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/data/models/contact_dto.dart';
import 'package:contacts_manager/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

class MockRemoteDataSource extends Mock implements ContactsRemoteDataSource {}

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({this.connected = true});

  bool connected;
  final _controller = StreamController<bool>.broadcast();

  void setConnected(bool value) {
    connected = value;
    _controller.add(value);
  }

  @override
  Future<bool> get isConnected async => connected;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  Future<void> dispose() => _controller.close();
}

void main() {
  sqfliteFfiInit();

  late Database db;
  late ContactsLocalDataSourceImpl local;
  late MockRemoteDataSource remote;
  late FakeConnectivityService connectivity;
  late DateTime fakeNow;
  late ContactsRepositoryImpl repository;

  setUp(() async {
    db = await AppDatabase.openInMemory(databaseFactoryFfi);
    local = ContactsLocalDataSourceImpl(db);
    remote = MockRemoteDataSource();
    connectivity = FakeConnectivityService(connected: true);
    fakeNow = DateTime.utc(2026, 6, 1, 12, 0, 0);
    repository = ContactsRepositoryImpl(
      localDataSource: local,
      remoteDataSource: remote,
      connectivityService: connectivity,
      clock: () => fakeNow,
    );
  });

  tearDown(() async {
    await repository.dispose();
    await connectivity.dispose();
    await local.dispose();
    await db.close();
  });

  group('fetchPage & syncSearch', () {
    test('fetchPage caches remote contacts locally when online', () async {
      when(() => remote.fetchUsers(limit: 20, skip: 0)).thenAnswer(
        (_) async => PaginatedUsersResponse(
          users: [
            ContactDto(
              localId: 'remote_1',
              remoteId: 1,
              firstName: 'Emily',
              lastName: 'Johnson',
              email: 'emily@dummyjson.com',
              phone: '+1 555 111 2222',
              updatedAt: fakeNow,
            ),
          ],
          total: 208,
          skip: 0,
          limit: 20,
        ),
      );

      final result = await repository.fetchPage(limit: 20, skip: 0);
      expect(result.fetchedCount, 1);
      expect(result.hasMore, isTrue);

      final cached = await repository.getLocalContacts();
      expect(cached, hasLength(1));
      expect(cached.first.fullName, 'Emily Johnson');
    });

    test('fetchPage throws OfflineFailure when offline', () async {
      connectivity.setConnected(false);

      await expectLater(
        repository.fetchPage(limit: 20, skip: 0),
        throwsA(isA<OfflineFailure>()),
      );
      verifyNever(() => remote.fetchUsers(limit: any(named: 'limit'), skip: any(named: 'skip')));
    });

    test('syncSearch returns fromRemote=false cleanly when offline', () async {
      connectivity.setConnected(false);
      final result = await repository.syncSearch(
        query: 'emily',
        limit: 20,
        skip: 0,
      );
      expect(result.fromRemote, isFalse);
      verifyNever(() => remote.searchUsers(
            query: any(named: 'query'),
            limit: any(named: 'limit'),
            skip: any(named: 'skip'),
            cancelToken: any(named: 'cancelToken'),
          ));
    });
  });

  group('offline mutations & sync queue', () {
    test('offline create saves locally as pending, then syncs on reconnect', () async {
      connectivity.setConnected(false);

      final created = await repository.createContact(
        const ContactDraft(
          firstName: 'Grace',
          lastName: 'Hopper',
          email: 'grace@navy.mil',
          phone: '+1 555 333 4444',
        ),
      );

      expect(created.syncStatus, SyncStatus.pending);
      expect((await repository.getLocalContacts()).single.fullName, 'Grace Hopper');
      verifyNever(() => remote.createUser(any()));

      when(() => remote.createUser(any())).thenAnswer((_) async => 209);

      connectivity.setConnected(true);
      await repository.flushSyncQueue();

      final synced = await repository.getLocalContact(created.localId);
      expect(synced?.syncStatus, SyncStatus.synced);
      expect(synced?.remoteId, 209);
      expect(await local.getAllSyncOperations(), isEmpty);
    });

    test('handles DummyJSON duplicate remote id 209 across multiple offline creates', () async {
      connectivity.setConnected(false);

      final first = await repository.createContact(
        const ContactDraft(
          firstName: 'First',
          email: 'first@test.com',
          phone: '+1 555 000 0001',
        ),
      );
      final second = await repository.createContact(
        const ContactDraft(
          firstName: 'Second',
          email: 'second@test.com',
          phone: '+1 555 000 0002',
        ),
      );

      when(() => remote.createUser(any())).thenAnswer((_) async => 209);

      connectivity.setConnected(true);
      await repository.flushSyncQueue();

      final savedFirst = await repository.getLocalContact(first.localId);
      final savedSecond = await repository.getLocalContact(second.localId);
      expect(savedFirst?.syncStatus, SyncStatus.synced);
      expect(savedSecond?.syncStatus, SyncStatus.synced);
      expect(await local.getAllSyncOperations(), isEmpty);
    });

    test('retries failed syncs with exponential backoff and supports manual retry', () async {
      connectivity.setConnected(false);
      final created = await repository.createContact(
        const ContactDraft(
          firstName: 'Linus',
          lastName: 'Torvalds',
          email: 'linus@kernel.org',
          phone: '+1 555 888 9999',
        ),
      );

      when(() => remote.createUser(any()))
          .thenThrow(const ServerFailure('Temporary 500', statusCode: 500));

      connectivity.setConnected(true);
      await repository.flushSyncQueue();

      var ops = await local.getAllSyncOperations();
      expect(ops, hasLength(1));
      expect(ops.first.retryCount, 1);
      expect(ops.first.lastError, 'Temporary 500');
      // First failure backoff is 2s -> nextRetryAt == fakeNow + 2s.
      expect(ops.first.nextRetryAt, fakeNow.add(const Duration(seconds: 2)));
      expect((await repository.getLocalContact(created.localId))?.syncStatus,
          SyncStatus.failed);

      // Flushing after only 1 second skips the operation due to backoff.
      fakeNow = fakeNow.add(const Duration(seconds: 1));
      await repository.flushSyncQueue();
      verify(() => remote.createUser(any())).called(1);

      // Advance past 2s backoff -> retries and doubles backoff to 4s.
      fakeNow = fakeNow.add(const Duration(seconds: 2));
      await repository.flushSyncQueue();
      ops = await local.getAllSyncOperations();
      expect(ops.first.retryCount, 2);
      expect(ops.first.nextRetryAt, fakeNow.add(const Duration(seconds: 4)));

      // Server recovers; manual retry bypasses backoff and succeeds.
      when(() => remote.createUser(any())).thenAnswer((_) async => 210);
      await repository.retryFailedSyncs();

      expect(await local.getAllSyncOperations(), isEmpty);
      final finalContact = await repository.getLocalContact(created.localId);
      expect(finalContact?.syncStatus, SyncStatus.synced);
      expect(finalContact?.remoteId, 210);
    });

    test('stops flushing queue early when connection drops mid-sync', () async {
      connectivity.setConnected(false);
      await repository.createContact(
        const ContactDraft(
          firstName: 'One',
          email: 'one@test.com',
          phone: '+1 555 111 0001',
        ),
      );
      await repository.createContact(
        const ContactDraft(
          firstName: 'Two',
          email: 'two@test.com',
          phone: '+1 555 111 0002',
        ),
      );
      await repository.createContact(
        const ContactDraft(
          firstName: 'Three',
          email: 'three@test.com',
          phone: '+1 555 111 0003',
        ),
      );

      var callCount = 0;
      when(() => remote.createUser(any())).thenAnswer((_) async {
        callCount++;
        if (callCount == 1) return 209;
        throw const OfflineFailure('Dropped mid-sync');
      });

      connectivity.setConnected(true);
      await repository.flushSyncQueue();

      // Call 1 succeeded; Call 2 threw OfflineFailure and aborted the loop before Call 3.
      verify(() => remote.createUser(any())).called(2);
      final remaining = await local.getAllSyncOperations();
      expect(remaining, hasLength(2));
      expect(remaining[0].retryCount, 1);
      expect(remaining[1].retryCount, 0);
    });

    test('updateContact and deleteContact sync cleanly and emit SyncSummary', () async {
      connectivity.setConnected(false);
      await local.upsertRemoteContacts([
        Contact(
          localId: 'remote_10',
          remoteId: 10,
          firstName: 'Old',
          lastName: 'Name',
          email: 'old@test.com',
          phone: '+1 555 123 0010',
          syncStatus: SyncStatus.synced,
          updatedAt: fakeNow,
        ),
      ]);

      final summaries = <SyncSummary>[];
      final sub = repository.watchSyncSummary().listen(summaries.add);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final updated = await repository.updateContact(
        'remote_10',
        const ContactDraft(
          firstName: 'New',
          lastName: 'Name',
          email: 'new@test.com',
          phone: '+1 555 123 0010',
        ),
      );
      expect(updated.syncStatus, SyncStatus.pending);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(summaries.last.pendingCount, 1);

      await repository.deleteContact('remote_10');
      expect(await repository.getLocalContact('remote_10'), isNull);

      when(() => remote.deleteUser(10)).thenAnswer((_) async {});
      connectivity.setConnected(true);
      await repository.flushSyncQueue();

      verify(() => remote.deleteUser(10)).called(1);
      verifyNever(() => remote.updateUser(any(), any()));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(summaries.last.totalUnsynced, 0);

      await sub.cancel();
    });
  });
}
