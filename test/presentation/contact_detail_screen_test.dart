import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/presentation/screens/contact_detail_screen.dart';

class MockContactsRepository extends Mock implements ContactsRepository {}

void main() {
  late MockContactsRepository mockRepo;

  setUp(() {
    mockRepo = MockContactsRepository();
  });

  testWidgets('shows contact info and confirms delete before optimistic deletion',
      (tester) async {
    final contact = Contact(
      localId: 'remote_1',
      remoteId: 1,
      firstName: 'Emily',
      lastName: 'Johnson',
      email: 'emily@dummyjson.com',
      phone: '+81 965-431-3024',
      companyName: 'Dooley Inc',
      jobTitle: 'Sales Manager',
      city: 'Phoenix',
      syncStatus: SyncStatus.synced,
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    when(() => mockRepo.watchContact('remote_1'))
        .thenAnswer((_) => Stream.value(contact));
    when(() => mockRepo.refreshContactDetail('remote_1'))
        .thenAnswer((_) async {});
    when(() => mockRepo.deleteContact('remote_1')).thenAnswer((_) async {});

    final router = GoRouter(
      initialLocation: '/contacts/remote_1',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
          routes: [
            GoRoute(
              path: 'contacts/:localId',
              builder: (_, state) => ContactDetailScreen(
                localId: state.pathParameters['localId']!,
              ),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactsRepositoryProvider.overrideWithValue(mockRepo),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Emily Johnson'), findsOneWidget);
    expect(find.text('emily@dummyjson.com'), findsOneWidget);
    expect(find.text('Dooley Inc'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete contact'));
    await tester.pumpAndSettle();

    expect(find.text('Delete Contact?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Delete'),
      ),
    );
    await tester.pumpAndSettle();

    verify(() => mockRepo.deleteContact('remote_1')).called(1);
    expect(find.text('Home'), findsOneWidget);
  });
}
