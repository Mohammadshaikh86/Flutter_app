import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/core/network/dio_client.dart';
import 'package:contacts_manager/data/datasources/local/contacts_local_datasource.dart';
import 'package:contacts_manager/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/domain/usecases/contact_usecases.dart';

/// Overridden at startup in [main.dart] or in unit/widget tests.
final databaseProvider = Provider<Database>((ref) {
  throw UnimplementedError('databaseProvider must be overridden in ProviderScope');
});

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
    'sharedPreferencesProvider must be overridden in ProviderScope',
  );
});

final dioProvider = Provider<Dio>((ref) {
  final dio = DioClient.create();
  ref.onDispose(dio.close);
  return dio;
});

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return ConnectivityPlusService();
});

final contactsLocalDataSourceProvider = Provider<ContactsLocalDataSource>((ref) {
  final db = ref.watch(databaseProvider);
  final ds = ContactsLocalDataSourceImpl(db);
  ref.onDispose(ds.dispose);
  return ds;
});

final contactsRemoteDataSourceProvider =
    Provider<ContactsRemoteDataSource>((ref) {
  return DummyJsonRemoteDataSource(ref.watch(dioProvider));
});

final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  final repo = ContactsRepositoryImpl(
    localDataSource: ref.watch(contactsLocalDataSourceProvider),
    remoteDataSource: ref.watch(contactsRemoteDataSourceProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
  );
  ref.onDispose(repo.dispose);
  return repo;
});

// Domain use-case providers
final watchContactsUseCaseProvider = Provider<WatchContactsUseCase>((ref) {
  return WatchContactsUseCase(ref.watch(contactsRepositoryProvider));
});

final watchContactDetailUseCaseProvider =
    Provider<WatchContactDetailUseCase>((ref) {
  return WatchContactDetailUseCase(ref.watch(contactsRepositoryProvider));
});

final fetchContactsPageUseCaseProvider =
    Provider<FetchContactsPageUseCase>((ref) {
  return FetchContactsPageUseCase(ref.watch(contactsRepositoryProvider));
});

final syncSearchContactsUseCaseProvider =
    Provider<SyncSearchContactsUseCase>((ref) {
  return SyncSearchContactsUseCase(ref.watch(contactsRepositoryProvider));
});

final createContactUseCaseProvider = Provider<CreateContactUseCase>((ref) {
  return CreateContactUseCase(ref.watch(contactsRepositoryProvider));
});

final updateContactUseCaseProvider = Provider<UpdateContactUseCase>((ref) {
  return UpdateContactUseCase(ref.watch(contactsRepositoryProvider));
});

final deleteContactUseCaseProvider = Provider<DeleteContactUseCase>((ref) {
  return DeleteContactUseCase(ref.watch(contactsRepositoryProvider));
});

final flushSyncQueueUseCaseProvider = Provider<FlushSyncQueueUseCase>((ref) {
  return FlushSyncQueueUseCase(ref.watch(contactsRepositoryProvider));
});

final retryFailedSyncsUseCaseProvider =
    Provider<RetryFailedSyncsUseCase>((ref) {
  return RetryFailedSyncsUseCase(ref.watch(contactsRepositoryProvider));
});

final refreshContactDetailUseCaseProvider =
    Provider<RefreshContactDetailUseCase>((ref) {
  return RefreshContactDetailUseCase(ref.watch(contactsRepositoryProvider));
});
