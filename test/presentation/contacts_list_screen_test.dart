import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:contacts_manager/core/error/app_failure.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/presentation/screens/contacts_list_screen.dart';

class MockContactsRepository extends Mock implements ContactsRepository {}

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({this.connected = true});
  bool connected;

  @override
  Future<bool> get isConnected async => connected;

  @override
  Stream<bool> get onConnectivityChanged => Stream.value(connected);
}

void main() {
  late MockContactsRepository mockRepo;
  late SharedPreferences prefs;

  setUpAll(() {
    registerFallbackValue(ContactSortOption.defaultOrder);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    mockRepo = MockContactsRepository();

    when(() => mockRepo.watchSyncSummary())
        .thenAnswer((_) => Stream.value(const SyncSummary()));
    when(() => mockRepo.flushSyncQueue(ignoreBackoff: any(named: 'ignoreBackoff')))
        .thenAnswer((_) async {});
  });

  Widget buildTestableScreen({
    required bool isOnline,
    Size screenSize = const Size(411, 891),
    double textScale = 1.0,
  }) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        connectivityServiceProvider.overrideWithValue(
          FakeConnectivityService(connected: isOnline),
        ),
        contactsRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: screenSize,
            textScaler: TextScaler.linear(textScale),
          ),
          child: const ContactsListScreen(),
        ),
      ),
    );
  }

  testWidgets('first run offline with empty cache shows offline view without infinite spinner',
      (tester) async {
    when(() => mockRepo.watchContacts(
          query: any(named: 'query'),
          sort: any(named: 'sort'),
        )).thenAnswer((_) => Stream.value(const <Contact>[]));
    when(() => mockRepo.fetchPage(limit: any(named: 'limit'), skip: any(named: 'skip')))
        .thenThrow(const OfflineFailure());

    await tester.pumpWidget(buildTestableScreen(isOnline: false));
    await tester.pumpAndSettle();

    expect(find.text('You Are Offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Add Contact Offline'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('renders long names and pending badge without overflow on small scaled screen',
      (tester) async {
    final contacts = [
      Contact(
        localId: '1',
        firstName: 'Alexandria-Bartholomew',
        lastName: 'Von-Schwarzenegger-Superlonglastname 🚀',
        email: 'alexandria.super.long.email.address@enterprise-domain.example.com',
        phone: '+44 20 7946 0958',
        syncStatus: SyncStatus.pending,
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    ];

    when(() => mockRepo.watchContacts(
          query: any(named: 'query'),
          sort: any(named: 'sort'),
        )).thenAnswer((_) => Stream.value(contacts));
    when(() => mockRepo.fetchPage(limit: any(named: 'limit'), skip: any(named: 'skip')))
        .thenAnswer(
      (_) async => const PageSyncResult(
        fetchedCount: 1,
        totalRemote: 1,
        hasMore: false,
        fromRemote: true,
      ),
    );

    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      buildTestableScreen(
        isOnline: true,
        screenSize: const Size(320, 568),
        textScale: 1.8,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Alexandria-Bartholomew'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('search input debounces and queries local repository', (tester) async {
    when(() => mockRepo.watchContacts(
          query: any(named: 'query'),
          sort: any(named: 'sort'),
        )).thenAnswer((_) => Stream.value(const <Contact>[]));
    when(() => mockRepo.fetchPage(limit: any(named: 'limit'), skip: any(named: 'skip')))
        .thenAnswer(
      (_) async => const PageSyncResult(
        fetchedCount: 0,
        totalRemote: 0,
        hasMore: false,
        fromRemote: true,
      ),
    );
    when(() => mockRepo.syncSearch(
          query: any(named: 'query'),
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          cancelToken: any(named: 'cancelToken'),
        )).thenAnswer(
      (_) async => const PageSyncResult(
        fetchedCount: 0,
        totalRemote: 0,
        hasMore: false,
        fromRemote: true,
      ),
    );

    await tester.pumpWidget(buildTestableScreen(isOnline: true));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'emily');
    // Before 350ms debounce finishes, syncSearch has not been invoked.
    await tester.pump(const Duration(milliseconds: 100));
    verifyNever(() => mockRepo.syncSearch(
          query: 'emily',
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          cancelToken: any(named: 'cancelToken'),
        ));

    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    verify(() => mockRepo.syncSearch(
          query: 'emily',
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
          cancelToken: any(named: 'cancelToken'),
        )).called(1);
  });
}
