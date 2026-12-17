import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/presentation/screens/contact_form_screen.dart';

class MockContactsRepository extends Mock implements ContactsRepository {}

void main() {
  late MockContactsRepository mockRepo;

  setUpAll(() {
    registerFallbackValue(
      const ContactDraft(
        firstName: 'Test',
        email: 'test@example.com',
        phone: '+1 555 123 4567',
      ),
    );
  });

  setUp(() {
    mockRepo = MockContactsRepository();
  });

  Widget buildFormApp() {
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
          routes: [
            GoRoute(
              path: 'new',
              builder: (_, _) => const ContactFormScreen(),
            ),
          ],
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('displays inline validation errors for invalid inputs', (tester) async {
    await tester.pumpWidget(buildFormApp());
    await tester.pumpAndSettle();

    // Tap Create Contact with empty fields.
    final submitFinder = find.text('Create Contact');
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pumpAndSettle();

    expect(find.text('First name is required'), findsOneWidget);
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Phone number is required'), findsOneWidget);

    // Enter invalid email and short phone.
    await tester.enterText(find.widgetWithText(TextFormField, 'First Name *'), 'Ada');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email *'), 'bad-email');
    await tester.enterText(find.widgetWithText(TextFormField, 'Phone *'), '12');
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Enter a valid phone number (7–15 digits)'), findsOneWidget);
    verifyNever(() => mockRepo.createContact(any()));
  });

  testWidgets('prevents duplicate submission on double-tap Save', (tester) async {
    final completer = Completer<Contact>();
    when(() => mockRepo.createContact(any())).thenAnswer((_) => completer.future);

    await tester.pumpWidget(buildFormApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'First Name *'), 'Ada');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email *'), 'ada@meru.dev');
    await tester.enterText(find.widgetWithText(TextFormField, 'Phone *'), '+1 555 234 5678');

    final submitFinder = find.text('Create Contact');
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pump();

    // Button shows 'Saving...' and is disabled; tapping again does not re-trigger.
    expect(find.text('Saving...'), findsOneWidget);
    await tester.tap(find.text('Saving...'));
    await tester.pump();

    verify(() => mockRepo.createContact(any())).called(1);

    completer.complete(
      Contact(
        localId: 'local_1',
        firstName: 'Ada',
        email: 'ada@meru.dev',
        phone: '+1 555 234 5678',
        syncStatus: SyncStatus.pending,
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await tester.pumpAndSettle();
  });
}
