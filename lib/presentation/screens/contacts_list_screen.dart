import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/core/error/app_failure.dart';
import 'package:contacts_manager/core/router/app_router.dart';
import 'package:contacts_manager/core/theme/theme_provider.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_summary.dart';
import 'package:contacts_manager/presentation/providers/contacts_list_controller.dart';
import 'package:contacts_manager/presentation/providers/sync_status_controller.dart';
import 'package:contacts_manager/presentation/widgets/contact_list_tile.dart';
import 'package:contacts_manager/presentation/widgets/state_views.dart';
import 'package:contacts_manager/presentation/widgets/sync_queue_sheet.dart';

class ContactsListScreen extends ConsumerStatefulWidget {
  const ContactsListScreen({super.key});

  @override
  ConsumerState<ContactsListScreen> createState() => _ContactsListScreenState();
}

class _ContactsListScreenState extends ConsumerState<ContactsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      ref.read(contactsListControllerProvider.notifier).loadMore();
    }
  }

  void _openSyncSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const SyncQueueSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keep auto-sync connectivity listener alive.
    ref.watch(syncAutoFlushControllerProvider);

    final listState = ref.watch(contactsListControllerProvider);
    final contactsAsync = ref.watch(contactsStreamProvider);
    final syncSummary =
        ref.watch(syncSummaryProvider).value ?? const SyncSummary();
    final isOnline = ref.watch(connectivityStatusProvider).value ?? true;
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          IconButton(
            tooltip: 'Sync Queue',
            onPressed: _openSyncSheet,
            icon: Badge(
              isLabelVisible: syncSummary.hasPending,
              backgroundColor: syncSummary.hasIssues
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
              label: Text('${syncSummary.totalUnsynced}'),
              child: Icon(
                syncSummary.isSyncing
                    ? Icons.sync
                    : syncSummary.hasIssues
                        ? Icons.sync_problem_outlined
                        : Icons.cloud_done_outlined,
              ),
            ),
          ),
          PopupMenuButton<ContactSortOption>(
            tooltip: 'Sort contacts',
            icon: const Icon(Icons.sort),
            initialValue: listState.sortOption,
            onSelected: (option) {
              ref
                  .read(contactsListControllerProvider.notifier)
                  .setSortOption(option);
            },
            itemBuilder: (context) => ContactSortOption.values
                .map(
                  (option) => PopupMenuItem(
                    value: option,
                    child: Row(
                      children: [
                        Icon(
                          option == listState.sortOption
                              ? Icons.check
                              : Icons.radio_button_unchecked,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(option.label),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          IconButton(
            tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
            onPressed: () {
              ref.read(themeModeProvider.notifier).toggleTheme();
            },
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _StatusBanner(
              isOnline: isOnline,
              syncSummary: syncSummary,
              onOpenQueue: _openSyncSheet,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search by name, email, or phone...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: listState.searchQuery.isNotEmpty ||
                          _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(contactsListControllerProvider.notifier)
                                .clearSearch();
                            setState(() {});
                          },
                          icon: const Icon(Icons.clear),
                        )
                      : null,
                ),
                onChanged: (value) {
                  setState(() {});
                  ref
                      .read(contactsListControllerProvider.notifier)
                      .onSearchChanged(value);
                },
              ),
            ),
            if (listState.isSearchingRemote)
              const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: contactsAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(),
                ),
                error: (err, _) => StateView(
                  icon: Icons.storage_rounded,
                  title: 'Local Storage Error',
                  subtitle: err.toString(),
                  isError: true,
                  primaryLabel: 'Retry',
                  onPrimaryPressed: () {
                    ref
                        .read(contactsListControllerProvider.notifier)
                        .loadInitial();
                  },
                ),
                data: (contacts) => _buildBody(
                  context: context,
                  contacts: contacts,
                  listState: listState,
                  isOnline: isOnline,
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add contact',
        onPressed: () => context.push(AppRoutes.createContact),
        child: const Icon(Icons.person_add_alt_1),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required List<Contact> contacts,
    required ContactsListState listState,
    required bool isOnline,
  }) {
    final controller = ref.read(contactsListControllerProvider.notifier);

    if (contacts.isEmpty && listState.isInitialLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Loading contacts...'),
          ],
        ),
      );
    }

    if (contacts.isEmpty && listState.searchQuery.isNotEmpty) {
      return StateView(
        icon: Icons.search_off_rounded,
        title: 'No Matching Contacts',
        subtitle:
            'No contacts matched "${listState.searchQuery}"${isOnline ? '' : ' in offline storage'}.',
        primaryLabel: 'Clear Search',
        onPrimaryPressed: () {
          _searchController.clear();
          controller.clearSearch();
          setState(() {});
        },
      );
    }

    if (contacts.isEmpty && listState.initialError != null) {
      final isOfflineErr = listState.initialError is OfflineFailure || !isOnline;
      return StateView(
        icon: isOfflineErr ? Icons.cloud_off_rounded : Icons.error_outline,
        title: isOfflineErr ? 'You Are Offline' : 'Could Not Load Contacts',
        subtitle: isOfflineErr
            ? 'No cached contacts yet. Connect to the internet to sync, or create a contact offline now.'
            : listState.initialError!.message,
        isError: true,
        primaryLabel: 'Retry',
        onPrimaryPressed: controller.loadInitial,
        secondaryLabel: 'Add Contact Offline',
        onSecondaryPressed: () => context.push(AppRoutes.createContact),
      );
    }

    if (contacts.isEmpty) {
      return StateView(
        icon: Icons.contacts_outlined,
        title: 'No Contacts Yet',
        subtitle: 'Create a contact or pull to refresh from the server.',
        primaryLabel: 'Add Contact',
        onPrimaryPressed: () => context.push(AppRoutes.createContact),
      );
    }

    final showFooter = listState.searchQuery.isEmpty &&
        (listState.isLoadingMore ||
            listState.paginationError != null ||
            !listState.hasMore);

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.builder(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4, bottom: 88),
        itemCount: contacts.length + (showFooter ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == contacts.length) {
            return _PaginationFooter(
              isLoadingMore: listState.isLoadingMore,
              error: listState.paginationError,
              hasMore: listState.hasMore,
              onRetry: controller.loadMore,
            );
          }

          final contact = contacts[index];
          return ContactListTile(
            key: ValueKey(contact.localId),
            contact: contact,
            onTap: () => context.push(AppRoutes.contactDetail(contact.localId)),
          );
        },
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.isOnline,
    required this.syncSummary,
    required this.onOpenQueue,
  });

  final bool isOnline;
  final SyncSummary syncSummary;
  final VoidCallback onOpenQueue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (isOnline && !syncSummary.hasPending && !syncSummary.isSyncing) {
      return const SizedBox.shrink();
    }

    final Color bg;
    final Color fg;
    final IconData icon;
    final String text;

    if (!isOnline) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.onSurface;
      icon = Icons.cloud_off;
      text = syncSummary.hasPending
          ? 'Offline · ${syncSummary.totalUnsynced} change(s) queued'
          : 'Offline · Showing local contacts';
    } else if (syncSummary.isSyncing) {
      bg = scheme.primaryContainer;
      fg = scheme.onPrimaryContainer;
      icon = Icons.sync;
      text = 'Syncing pending changes...';
    } else if (syncSummary.hasIssues) {
      bg = scheme.errorContainer;
      fg = scheme.onErrorContainer;
      icon = Icons.error_outline;
      text = '${syncSummary.failedCount} sync item(s) failed';
    } else {
      bg = scheme.tertiaryContainer;
      fg = scheme.onTertiaryContainer;
      icon = Icons.schedule;
      text = '${syncSummary.pendingCount} change(s) pending sync';
    }

    return Material(
      color: bg,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            TextButton(
              onPressed: onOpenQueue,
              style: TextButton.styleFrom(
                foregroundColor: fg,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('Details'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    required this.isLoadingMore,
    required this.error,
    required this.hasMore,
    required this.onRetry,
  });

  final bool isLoadingMore;
  final AppFailure? error;
  final bool hasMore;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Text('Loading more contacts...'),
            ],
          ),
        ),
      );
    }

    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.wifi_off,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    error!.message,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(
            'End of contacts',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
