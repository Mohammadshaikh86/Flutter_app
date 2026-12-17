import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/core/router/app_router.dart';
import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/presentation/providers/contact_form_controller.dart';
import 'package:contacts_manager/presentation/providers/sync_status_controller.dart';
import 'package:contacts_manager/presentation/widgets/contact_avatar.dart';
import 'package:contacts_manager/presentation/widgets/state_views.dart';
import 'package:contacts_manager/presentation/widgets/sync_status_badge.dart';

class ContactDetailScreen extends ConsumerStatefulWidget {
  const ContactDetailScreen({
    super.key,
    required this.localId,
  });

  final String localId;

  @override
  ConsumerState<ContactDetailScreen> createState() =>
      _ContactDetailScreenState();
}

class _ContactDetailScreenState extends ConsumerState<ContactDetailScreen> {
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      unawaited(
        ref.read(refreshContactDetailUseCaseProvider).call(widget.localId).catchError((_) {}),
      );
    });
  }

  Future<void> _confirmAndDelete(Contact contact) async {
    if (_isDeleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Contact?'),
        content: Text(
          'Remove ${contact.fullName}? This updates your contacts immediately and syncs with the server when online.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isDeleting = true);
    try {
      await ref.read(deleteContactUseCaseProvider).call(contact.localId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${contact.fullName} deleted')),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete contact: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final contactAsync = ref.watch(contactDetailStreamProvider(widget.localId));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contact Details'),
        actions: [
          if (contactAsync.value != null) ...[
            IconButton(
              tooltip: 'Edit contact',
              onPressed: _isDeleting
                  ? null
                  : () => context.push(
                        AppRoutes.editContact(contactAsync.value!.localId),
                      ),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Delete contact',
              onPressed: _isDeleting
                  ? null
                  : () => _confirmAndDelete(contactAsync.value!),
              icon: Icon(Icons.delete_outline, color: scheme.error),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: contactAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => StateView(
            icon: Icons.error_outline,
            title: 'Error Loading Contact',
            subtitle: err.toString(),
            isError: true,
          ),
          data: (contact) {
            if (contact == null) {
              return StateView(
                icon: Icons.person_off_outlined,
                title: 'Contact Not Found',
                subtitle: 'This contact may have been deleted.',
                primaryLabel: 'Back to List',
                onPrimaryPressed: () => context.go(AppRoutes.contacts),
              );
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          ContactAvatar(
                            fullName: contact.fullName,
                            imageUrl: contact.imageUrl,
                            radius: 40,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            contact.fullName,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (contact.jobTitle != null ||
                              contact.companyName != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              [
                                if (contact.jobTitle != null) contact.jobTitle!,
                                if (contact.companyName != null)
                                  contact.companyName!,
                              ].join(' · '),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          SyncStatusBadge(status: contact.syncStatus),
                          if (contact.syncStatus == SyncStatus.failed &&
                              contact.lastSyncError != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: scheme.errorContainer.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    size: 18,
                                    color: scheme.error,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      contact.lastSyncError!,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: scheme.onErrorContainer,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      ref
                                          .read(
                                            syncAutoFlushControllerProvider
                                                .notifier,
                                          )
                                          .retryFailed();
                                    },
                                    child: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _InfoSectionCard(
                    title: 'Contact Information',
                    rows: [
                      _InfoRowData(
                        icon: Icons.email_outlined,
                        label: 'Email',
                        value: contact.displayEmail,
                      ),
                      _InfoRowData(
                        icon: Icons.phone_outlined,
                        label: 'Phone',
                        value: contact.displayPhone,
                      ),
                      if (contact.username != null)
                        _InfoRowData(
                          icon: Icons.alternate_email,
                          label: 'Username',
                          value: contact.username!,
                        ),
                    ],
                  ),
                  if (contact.displayLocation.isNotEmpty ||
                      contact.companyName != null) ...[
                    const SizedBox(height: 12),
                    _InfoSectionCard(
                      title: 'Work & Address',
                      rows: [
                        if (contact.companyName != null)
                          _InfoRowData(
                            icon: Icons.business_outlined,
                            label: 'Company',
                            value: contact.companyName!,
                          ),
                        if (contact.jobTitle != null)
                          _InfoRowData(
                            icon: Icons.work_outline,
                            label: 'Role',
                            value: contact.jobTitle!,
                          ),
                        if (contact.displayLocation.isNotEmpty)
                          _InfoRowData(
                            icon: Icons.location_on_outlined,
                            label: 'Location',
                            value: contact.displayLocation,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isDeleting
                              ? null
                              : () => context.push(
                                    AppRoutes.editContact(contact.localId),
                                  ),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: scheme.error,
                            foregroundColor: scheme.onError,
                          ),
                          onPressed: _isDeleting
                              ? null
                              : () => _confirmAndDelete(contact),
                          icon: const Icon(Icons.delete_outline),
                          label: Text(_isDeleting ? 'Deleting...' : 'Delete'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _InfoRowData {
  const _InfoRowData({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;
}

class _InfoSectionCard extends StatelessWidget {
  const _InfoSectionCard({
    required this.title,
    required this.rows,
  });

  final String title;
  final List<_InfoRowData> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const Divider(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(rows[i].icon, size: 20, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rows[i].label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rows[i].value,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
