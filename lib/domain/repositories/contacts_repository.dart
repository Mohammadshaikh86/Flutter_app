import 'package:equatable/equatable.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';

/// Input payload used when creating or editing a contact.
class ContactDraft extends Equatable {
  const ContactDraft({
    required this.firstName,
    this.lastName = '',
    required this.email,
    required this.phone,
    this.companyName,
    this.jobTitle,
    this.city,
    this.addressLine,
    this.country,
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String? companyName;
  final String? jobTitle;
  final String? city;
  final String? addressLine;
  final String? country;

  @override
  List<Object?> get props => [
        firstName,
        lastName,
        email,
        phone,
        companyName,
        jobTitle,
        city,
        addressLine,
        country,
      ];
}

/// Abstract repository contract separating domain/presentation from data sources.
abstract interface class ContactsRepository {
  /// Watches non-deleted contacts from the local database (single source of truth).
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  });

  /// Watches a single contact by its local identifier.
  Stream<Contact?> watchContact(String localId);

  /// Watches pending/failed sync queue operations and syncing state.
  Stream<SyncSummary> watchSyncSummary();

  /// Reads non-deleted contacts directly from local storage once.
  Future<List<Contact>> getLocalContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  });

  /// Reads a single contact from local storage once.
  Future<Contact?> getLocalContact(String localId);

  /// Fetches a page of contacts from the remote API and caches them locally.
  Future<PageSyncResult> fetchPage({
    required int limit,
    required int skip,
  });

  /// Synchronizes search results from the remote API into local storage when online.
  /// Local storage still serves the filtered UI stream offline or online.
  Future<PageSyncResult> syncSearch({
    required String query,
    required int limit,
    required int skip,
    Object? cancelToken,
  });

  /// Refreshes a single contact's full details from remote if online and synced.
  Future<void> refreshContactDetail(String localId);

  /// Creates a contact locally first, queues a sync operation, and triggers sync.
  Future<Contact> createContact(ContactDraft draft);

  /// Updates a contact locally first, coalesces/queues sync, and triggers sync.
  Future<Contact> updateContact(String localId, ContactDraft draft);

  /// Optimistically deletes a contact locally and reconciles with the sync queue.
  Future<void> deleteContact(String localId);

  /// Flushes eligible pending operations in FIFO order using exponential backoff.
  Future<void> flushSyncQueue({bool ignoreBackoff = false});

  /// Resets backoff timers for failed operations and immediately attempts sync.
  Future<void> retryFailedSyncs();
}
