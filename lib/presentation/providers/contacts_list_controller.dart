import 'dart:async';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:contacts_manager/core/error/app_failure.dart';
import 'package:contacts_manager/data/providers/data_providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';

class ContactsListState extends Equatable {
  const ContactsListState({
    this.searchQuery = '',
    this.sortOption = ContactSortOption.defaultOrder,
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.isSearchingRemote = false,
    this.hasMore = true,
    this.remoteSkip = 0,
    this.initialError,
    this.paginationError,
  });

  final String searchQuery;
  final ContactSortOption sortOption;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool isSearchingRemote;
  final bool hasMore;
  final int remoteSkip;
  final AppFailure? initialError;
  final AppFailure? paginationError;

  ContactsListState copyWith({
    String? searchQuery,
    ContactSortOption? sortOption,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? isSearchingRemote,
    bool? hasMore,
    int? remoteSkip,
    AppFailure? Function()? initialError,
    AppFailure? Function()? paginationError,
  }) {
    return ContactsListState(
      searchQuery: searchQuery ?? this.searchQuery,
      sortOption: sortOption ?? this.sortOption,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isSearchingRemote: isSearchingRemote ?? this.isSearchingRemote,
      hasMore: hasMore ?? this.hasMore,
      remoteSkip: remoteSkip ?? this.remoteSkip,
      initialError: initialError != null ? initialError() : this.initialError,
      paginationError:
          paginationError != null ? paginationError() : this.paginationError,
    );
  }

  @override
  List<Object?> get props => [
        searchQuery,
        sortOption,
        isInitialLoading,
        isRefreshing,
        isLoadingMore,
        isSearchingRemote,
        hasMore,
        remoteSkip,
        initialError,
        paginationError,
      ];
}

class ContactsListController extends Notifier<ContactsListState> {
  static const int pageSize = 20;
  static const Duration searchDebounceDuration = Duration(milliseconds: 350);

  Timer? _searchDebounce;
  CancelToken? _activeSearchCancelToken;
  int _searchGeneration = 0;

  @override
  ContactsListState build() {
    ref.onDispose(() {
      _searchDebounce?.cancel();
      _activeSearchCancelToken?.cancel('Controller disposed');
    });

    Future.microtask(loadInitial);
    return const ContactsListState();
  }

  Future<void> loadInitial() async {
    state = state.copyWith(
      isInitialLoading: true,
      initialError: () => null,
      paginationError: () => null,
    );

    try {
      final result = await ref
          .read(fetchContactsPageUseCaseProvider)
          .call(limit: pageSize, skip: 0);
      state = state.copyWith(
        isInitialLoading: false,
        remoteSkip: result.fetchedCount,
        hasMore: result.hasMore,
        initialError: () => null,
      );
    } on AppFailure catch (failure) {
      state = state.copyWith(
        isInitialLoading: false,
        initialError: () => failure,
      );
    } catch (e) {
      state = state.copyWith(
        isInitialLoading: false,
        initialError: () => NetworkFailure(e.toString(), cause: e),
      );
    }
  }

  Future<void> refresh() async {
    if (state.isRefreshing) return;
    state = state.copyWith(
      isRefreshing: true,
      initialError: () => null,
      paginationError: () => null,
    );

    try {
      // Flush any eligible offline mutations before refreshing page 1.
      await ref.read(flushSyncQueueUseCaseProvider).call();
      final result = await ref
          .read(fetchContactsPageUseCaseProvider)
          .call(limit: pageSize, skip: 0);
      state = state.copyWith(
        isRefreshing: false,
        remoteSkip: result.fetchedCount,
        hasMore: result.hasMore,
        initialError: () => null,
      );
    } on AppFailure catch (failure) {
      state = state.copyWith(
        isRefreshing: false,
        initialError: () => failure,
      );
    } catch (e) {
      state = state.copyWith(
        isRefreshing: false,
        initialError: () => NetworkFailure(e.toString(), cause: e),
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isInitialLoading ||
        state.isRefreshing ||
        state.isLoadingMore ||
        !state.hasMore ||
        state.searchQuery.isNotEmpty) {
      return;
    }

    state = state.copyWith(
      isLoadingMore: true,
      paginationError: () => null,
    );

    try {
      final result = await ref
          .read(fetchContactsPageUseCaseProvider)
          .call(limit: pageSize, skip: state.remoteSkip);
      state = state.copyWith(
        isLoadingMore: false,
        remoteSkip: state.remoteSkip + result.fetchedCount,
        hasMore: result.hasMore,
        paginationError: () => null,
      );
    } on AppFailure catch (failure) {
      state = state.copyWith(
        isLoadingMore: false,
        paginationError: () => failure,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingMore: false,
        paginationError: () => NetworkFailure(e.toString(), cause: e),
      );
    }
  }

  void onSearchChanged(String rawQuery) {
    _searchDebounce?.cancel();
    _activeSearchCancelToken?.cancel('Superseded by newer search query');
    _searchGeneration++;

    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        searchQuery: '',
        isSearchingRemote: false,
      );
      return;
    }

    final currentGen = _searchGeneration;
    _searchDebounce = Timer(searchDebounceDuration, () {
      _executeSearch(trimmed, currentGen);
    });
  }

  Future<void> _executeSearch(String query, int generation) async {
    if (generation != _searchGeneration) return;

    final cancelToken = CancelToken();
    _activeSearchCancelToken = cancelToken;

    state = state.copyWith(
      searchQuery: query,
      isSearchingRemote: true,
    );

    try {
      await ref.read(syncSearchContactsUseCaseProvider).call(
            query: query,
            limit: pageSize,
            skip: 0,
            cancelToken: cancelToken,
          );
      if (generation == _searchGeneration) {
        state = state.copyWith(isSearchingRemote: false);
      }
    } on CancelledFailure {
      // Expected when superseded by newer typing.
    } on AppFailure {
      // Offline/network search failures gracefully fall back to local DB stream.
      if (generation == _searchGeneration) {
        state = state.copyWith(isSearchingRemote: false);
      }
    } catch (_) {
      if (generation == _searchGeneration) {
        state = state.copyWith(isSearchingRemote: false);
      }
    }
  }

  void clearSearch() {
    onSearchChanged('');
  }

  void setSortOption(ContactSortOption option) {
    if (state.sortOption == option) return;
    state = state.copyWith(sortOption: option);
  }
}

final contactsListControllerProvider =
    NotifierProvider<ContactsListController, ContactsListState>(
  ContactsListController.new,
);

/// Watches filtered/sorted contacts directly from the local SQLite store.
final contactsStreamProvider = StreamProvider<List<Contact>>((ref) {
  final listState = ref.watch(
    contactsListControllerProvider.select(
      (s) => (query: s.searchQuery, sort: s.sortOption),
    ),
  );
  return ref.watch(watchContactsUseCaseProvider).call(
        query: listState.query,
        sort: listState.sort,
      );
});
