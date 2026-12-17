import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/presentation/screens/contact_detail_screen.dart';
import 'package:contacts_manager/presentation/screens/contact_form_screen.dart';
import 'package:contacts_manager/presentation/screens/contacts_list_screen.dart';

class AppRoutes {
  AppRoutes._();

  static const String contacts = '/';
  static const String createContact = '/contacts/new';
  static String contactDetail(String localId) => '/contacts/$localId';
  static String editContact(String localId) => '/contacts/$localId/edit';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.contacts,
    routes: [
      GoRoute(
        path: AppRoutes.contacts,
        builder: (context, state) => const ContactsListScreen(),
      ),
      GoRoute(
        path: AppRoutes.createContact,
        builder: (context, state) => const ContactFormScreen(),
      ),
      GoRoute(
        path: '/contacts/:localId',
        builder: (context, state) {
          final localId = state.pathParameters['localId']!;
          return ContactDetailScreen(localId: localId);
        },
        routes: [
          GoRoute(
            path: 'edit',
            builder: (context, state) {
              final localId = state.pathParameters['localId']!;
              return ContactFormScreen(localId: localId);
            },
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Page Not Found')),
      body: Center(
        child: FilledButton(
          onPressed: () => context.go(AppRoutes.contacts),
          child: const Text('Back to Contacts'),
        ),
      ),
    ),
  );
});
