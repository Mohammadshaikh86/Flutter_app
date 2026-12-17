import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';

class WatchContactsUseCase {
  const WatchContactsUseCase(this._repository);
  final ContactsRepository _repository;

  Stream<List<Contact>> call({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) {
    return _repository.watchContacts(query: query, sort: sort);
  }
}

class WatchContactDetailUseCase {
  const WatchContactDetailUseCase(this._repository);
  final ContactsRepository _repository;

  Stream<Contact?> call(String localId) => _repository.watchContact(localId);
}

class FetchContactsPageUseCase {
  const FetchContactsPageUseCase(this._repository);
  final ContactsRepository _repository;

  Future<PageSyncResult> call({
    required int limit,
    required int skip,
  }) {
    return _repository.fetchPage(limit: limit, skip: skip);
  }
}

class SyncSearchContactsUseCase {
  const SyncSearchContactsUseCase(this._repository);
  final ContactsRepository _repository;

  Future<PageSyncResult> call({
    required String query,
    required int limit,
    required int skip,
    Object? cancelToken,
  }) {
    return _repository.syncSearch(
      query: query,
      limit: limit,
      skip: skip,
      cancelToken: cancelToken,
    );
  }
}

class CreateContactUseCase {
  const CreateContactUseCase(this._repository);
  final ContactsRepository _repository;

  Future<Contact> call(ContactDraft draft) => _repository.createContact(draft);
}

class UpdateContactUseCase {
  const UpdateContactUseCase(this._repository);
  final ContactsRepository _repository;

  Future<Contact> call(String localId, ContactDraft draft) {
    return _repository.updateContact(localId, draft);
  }
}

class DeleteContactUseCase {
  const DeleteContactUseCase(this._repository);
  final ContactsRepository _repository;

  Future<void> call(String localId) => _repository.deleteContact(localId);
}

class FlushSyncQueueUseCase {
  const FlushSyncQueueUseCase(this._repository);
  final ContactsRepository _repository;

  Future<void> call({bool ignoreBackoff = false}) {
    return _repository.flushSyncQueue(ignoreBackoff: ignoreBackoff);
  }
}

class RetryFailedSyncsUseCase {
  const RetryFailedSyncsUseCase(this._repository);
  final ContactsRepository _repository;

  Future<void> call() => _repository.retryFailedSyncs();
}

class RefreshContactDetailUseCase {
  const RefreshContactDetailUseCase(this._repository);
  final ContactsRepository _repository;

  Future<void> call(String localId) => _repository.refreshContactDetail(localId);
}
