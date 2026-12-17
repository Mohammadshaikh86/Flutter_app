import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:contacts_manager/data/datasources/local/app_database.dart';
import 'package:contacts_manager/data/datasources/local/contacts_local_datasource.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_operation.dart';

void main() {
  sqfliteFfiInit();

  late Database db;
  late ContactsLocalDataSourceImpl local;

  setUp(() async {
    db = await AppDatabase.openInMemory(databaseFactoryFfi);
    local = ContactsLocalDataSourceImpl(db);
  });

  tearDown(() async {
    await local.dispose();
    await db.close();
  });

  Contact makeContact({
    required String localId,
    int? remoteId,
    String firstName = 'Ada',
    String lastName = 'Lovelace',
    String email = 'ada@example.com',
    String phone = '+1 555 010 1234',
    String? city = 'London',
    SyncStatus syncStatus = SyncStatus.synced,
  }) {
    return Contact(
      localId: localId,
      remoteId: remoteId,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      city: city,
      syncStatus: syncStatus,
      updatedAt: DateTime.utc(2026, 1, 1),
    );
  }

  test('upsertRemoteContacts protects local pending/deleted mutations', () async {
    final syncedContact = makeContact(
      localId: 'remote_1',
      remoteId: 1,
      firstName: 'Original',
      syncStatus: SyncStatus.synced,
    );
    await local.upsertRemoteContacts([syncedContact]);

    // Local user edits contact offline -> becomes pending.
    final edited = syncedContact.copyWith(
      firstName: 'Edited Offline',
      syncStatus: SyncStatus.pending,
    );
    await local.updateContactAndEnqueue(
      edited,
      SyncOperation(
        id: 'op_1',
        contactLocalId: 'remote_1',
        type: SyncOperationType.update,
        payloadJson: '{"firstName":"Edited Offline"}',
        createdAt: DateTime.utc(2026, 1, 2),
      ),
    );

    // Pull-to-refresh returns stale server snapshot for remoteId = 1.
    await local.upsertRemoteContacts([
      makeContact(
        localId: 'remote_1',
        remoteId: 1,
        firstName: 'Stale Server Name',
      ),
    ]);

    final fetched = await local.getContact('remote_1');
    expect(fetched?.firstName, 'Edited Offline');
    expect(fetched?.syncStatus, SyncStatus.pending);
  });

  test('create offline then edit offline coalesces into a single CREATE op', () async {
    final created = makeContact(
      localId: 'local_1',
      remoteId: null,
      firstName: 'Draft',
      syncStatus: SyncStatus.pending,
    );
    await local.insertCreatedContact(
      created,
      SyncOperation(
        id: 'op_create',
        contactLocalId: 'local_1',
        type: SyncOperationType.create,
        payloadJson: '{"firstName":"Draft"}',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );

    await local.updateContactAndEnqueue(
      created.copyWith(firstName: 'Final Draft'),
      SyncOperation(
        id: 'op_update_ignored',
        contactLocalId: 'local_1',
        type: SyncOperationType.update,
        payloadJson: '{"firstName":"Final Draft"}',
        createdAt: DateTime.utc(2026, 1, 2),
      ),
    );

    final ops = await local.getAllSyncOperations();
    expect(ops, hasLength(1));
    expect(ops.first.type, SyncOperationType.create);
    expect(ops.first.payloadJson, '{"firstName":"Final Draft"}');
  });

  test('create offline then delete offline cancels create and purges row', () async {
    final created = makeContact(
      localId: 'local_2',
      remoteId: null,
      syncStatus: SyncStatus.pending,
    );
    await local.insertCreatedContact(
      created,
      SyncOperation(
        id: 'op_create_2',
        contactLocalId: 'local_2',
        type: SyncOperationType.create,
        payloadJson: '{"firstName":"Temp"}',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );

    final queuedRemote = await local.deleteContactAndReconcileQueue(
      'local_2',
      SyncOperation(
        id: 'op_del_ignored',
        contactLocalId: 'local_2',
        type: SyncOperationType.delete,
        payloadJson: '{}',
        createdAt: DateTime.utc(2026, 1, 2),
      ),
    );

    expect(queuedRemote, isFalse);
    expect(await local.getAllSyncOperations(), isEmpty);
    expect(await local.getContact('local_2'), isNull);
  });

  test('edit offline then delete offline on synced contact replaces update with delete', () async {
    final synced = makeContact(
      localId: 'remote_5',
      remoteId: 5,
      syncStatus: SyncStatus.synced,
    );
    await local.upsertRemoteContacts([synced]);

    await local.updateContactAndEnqueue(
      synced.copyWith(firstName: 'Changed', syncStatus: SyncStatus.pending),
      SyncOperation(
        id: 'op_upd',
        contactLocalId: 'remote_5',
        type: SyncOperationType.update,
        payloadJson: '{"firstName":"Changed"}',
        createdAt: DateTime.utc(2026, 1, 2),
      ),
    );

    final queuedRemote = await local.deleteContactAndReconcileQueue(
      'remote_5',
      SyncOperation(
        id: 'op_del',
        contactLocalId: 'remote_5',
        type: SyncOperationType.delete,
        payloadJson: '{}',
        createdAt: DateTime.utc(2026, 1, 3),
      ),
    );

    expect(queuedRemote, isTrue);
    expect(await local.getContact('remote_5'), isNull);
    final ops = await local.getAllSyncOperations();
    expect(ops, hasLength(1));
    expect(ops.first.type, SyncOperationType.delete);
    expect(ops.first.payloadJson, '{"remoteId":5}');
  });

  test('offline search and sorting filter local SQLite accurately', () async {
    await local.upsertRemoteContacts([
      makeContact(
        localId: 'r1',
        remoteId: 1,
        firstName: 'Zara',
        lastName: 'Khan',
        email: 'zara@meru.dev',
        city: 'Berlin',
      ),
      makeContact(
        localId: 'r2',
        remoteId: 2,
        firstName: 'Alan',
        lastName: 'Turing',
        email: 'alan@bletchley.uk',
        city: 'Amsterdam',
      ),
    ]);

    final searchByEmail = await local.getContacts(query: 'bletchley');
    expect(searchByEmail.map((c) => c.localId), ['r2']);

    final sortedByName = await local.getContacts(sort: ContactSortOption.nameAsc);
    expect(sortedByName.map((c) => c.firstName), ['Alan', 'Zara']);

    final sortedByCity = await local.getContacts(sort: ContactSortOption.cityAsc);
    expect(sortedByCity.map((c) => c.city), ['Amsterdam', 'Berlin']);
  });
}
