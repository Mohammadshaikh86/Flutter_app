import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/presentation/providers/contacts_list_controller.dart';

class MockContactsRepository extends Mock implements ContactsRepository {}

void main() {
  late MockContactsRepository mockRepo;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(ContactSortOption.defaultOrder);
  });

  setUp(() {
    mockRepo = MockContactsRepository();
    when(() => mockRepo.fetchPage(limit: any(named: 'limit'), skip: any(named: 'skip')))
        .thenAnswer(
      (_) async => const PageSyncResult(
        fetchedCount: 20,
        totalRemote: 100,
        hasMore: true,
        fromRemote: true,
      ),
    );
    when(() => mockRepo.watchContacts(
          query: any(named: 'query'),
          sort: any(named: 'sort'),
        )).thenAnswer((_) => Stream.value(const <Contact>[]));
    when(() => mockRepo.watchSyncSummary())
        .thenAnswer((_) => Stream.value(const SyncSummary()));

    container = ProviderContainer(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(mockRepo),
      ],
    );
  });

  tearDown(() {
    container.dispose();
  });

  test('debounces rapid typing and ignores stale search responses', () async {
    // Allow initial microtask fetchPage to settle.
    container.read(contactsListControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final cancelledTokens = <CancelToken>[];
    final completers = <String, Completer<PageSyncResult>>{
      'ali': Completer<PageSyncResult>(),
      'alice': Completer<PageSyncResult>(),
    };

    when(() => mockRepo.syncSearch(
          query: any(named: 'query'),
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          cancelToken: any(named: 'cancelToken'),
        )).thenAnswer((invocation) {
      final q = invocation.namedArguments[#query] as String;
      final token = invocation.namedArguments[#cancelToken] as CancelToken?;
      if (token != null) {
        token.whenCancel.then((_) => cancelledTokens.add(token));
      }
      return completers[q]!.future;
    });

    final notifier = container.read(contactsListControllerProvider.notifier);

    // Rapid keystrokes within debounce window: only 'ali' should fire after 350ms.
    notifier.onSearchChanged('a');
    notifier.onSearchChanged('al');
    notifier.onSearchChanged('ali');
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(container.read(contactsListControllerProvider).searchQuery, 'ali');
    expect(container.read(contactsListControllerProvider).isSearchingRemote, isTrue);

    // User types 'alice' while 'ali' is still in flight -> cancels 'ali' token.
    notifier.onSearchChanged('alice');
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(cancelledTokens, hasLength(1));
    expect(container.read(contactsListControllerProvider).searchQuery, 'alice');

    // Stale 'ali' completes late -> must NOT clear isSearchingRemote for 'alice'.
    completers['ali']!.complete(
      const PageSyncResult(
        fetchedCount: 1,
        totalRemote: 1,
        hasMore: false,
        fromRemote: true,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(contactsListControllerProvider).isSearchingRemote, isTrue);

    // Current 'alice' completes -> clears isSearchingRemote.
    completers['alice']!.complete(
      const PageSyncResult(
        fetchedCount: 1,
        totalRemote: 1,
        hasMore: false,
        fromRemote: true,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(contactsListControllerProvider).isSearchingRemote, isFalse);
  });
}
