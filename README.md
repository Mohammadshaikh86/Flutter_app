# Contacts Manager (Offline-First Flutter App)

An offline-first **Contacts Manager** Flutter application built around a local SQLite database as the single source of truth, backed by the [DummyJSON Users API](https://dummyjson.com/docs/users).

---

## Environment & Setup

- **Flutter version:** `Flutter 3.47.1` (channel `stable`)
- **Dart version:** `Dart 3.13.1`

### Run Locally

```bash
flutter pub get
flutter run
```

### Static Analysis & Tests

```bash
flutter analyze
flutter test --coverage
```

### Building the Android APK (via GitHub Actions)

This repository includes [`.github/workflows/ci_and_apk.yml`](.github/workflows/ci_and_apk.yml), which automatically runs `flutter analyze`, `flutter test --coverage`, and builds both `app-debug.apk` and `app-release.apk` on every push to `main` (and via manual **Run workflow** dispatch):

1. Push this repository to GitHub.
2. Open the **Actions** tab on GitHub → select **CI & Build Android APK** → download **`contacts-manager-apks`** from the workflow run artifacts (or push a `v*` tag to auto-create a GitHub Release with attached APKs).

---

## Architecture

The codebase follows a clean three-layer architecture with strict dependency boundaries (`presentation → domain ← data`) and no networking or database code inside widgets:

```mermaid
flowchart LR
  UI["Presentation Layer\n(Screens, Widgets, Riverpod Controllers)"] --> Domain["Domain Layer\n(Entities, Use-Cases, ContactsRepository Interface)"]
  Data["Data Layer\n(ContactsRepositoryImpl, DTOs)"] --> Domain
  Data --> Local["Local Data Source\n(SQLite: contacts + sync_queue)"]
  Data --> Remote["Remote Data Source\n(Dio + DummyJSON API)"]
  Data --> Conn["ConnectivityService\n(connectivity_plus)"]
```

- **`lib/domain/`**: Immutable `Equatable` entities (`Contact`, `SyncOperation`, `SyncSummary`), `ContactsRepository` interface, and use-cases.
- **`lib/data/`**: `AppDatabase` & `ContactsLocalDataSourceImpl` (SQLite + reactive broadcast stream notifications), `DummyJsonRemoteDataSource` (Dio with timeouts and `CancelToken`), `ContactsRepositoryImpl` (single-source-of-truth orchestration + exponential backoff sync engine), and Riverpod DI wiring (`data_providers.dart`).
- **`lib/presentation/`**: Declarative `GoRouter` navigation, Riverpod controllers (`ContactsListController`, `ContactFormController`, `SyncAutoFlushController`), and overflow-safe Material 3 screens (`ContactsListScreen`, `ContactDetailScreen`, `ContactFormScreen`, `SyncQueueSheet`).

### Technology Choices

- **State Management & DI (`flutter_riverpod` 3.x):** Chosen because `StreamProvider` + `NotifierProvider` cleanly bridge SQLite reactive streams into widgets, isolate dependencies via `ProviderScope` overrides in tests, and avoid global singletons.
- **Local Database (`sqflite`):** Chosen for reliable relational SQLite queries (offline `LIKE` search across name/email/phone, sorting, transactional contact + sync-queue writes, and fast in-memory testing via `sqflite_common_ffi` without code-generation friction).
- **Routing (`go_router`):** Declarative typed route paths (`/`, `/contacts/new`, `/contacts/:localId`, `/contacts/:localId/edit`).

---

## Offline-First Sync Queue & Conflict Handling

1. **Single Source of Truth:** All UI lists, search views, and detail views observe streams emitted by SQLite (`ContactsLocalDataSource`). Remote responses write into SQLite first and never bypass it.
2. **Per-Row Sync Status:** Every contact tracks `syncStatus` (`synced`, `pending`, `failed`) plus `lastSyncError`, surfaced via row badges, a status banner, and the **Sync Queue** bottom sheet.
3. **Exponential Backoff:** Failed sync operations record `retry_count`, `last_error`, and `next_retry_at = now + min(300s, 2s * 2^retryCount)`. When connectivity drops mid-sync, the loop aborts immediately instead of burning retries for remaining items. Connectivity restoration automatically flushes eligible items, and the user can manually tap **Retry All Now** to bypass backoff.

### Conflict & Ordering Cases Handled

- **Create offline → Edit offline (before synced):** Because the contact has `remoteId == null`, editing updates the local row and **coalesces** the new payload into the existing pending `create` operation in `sync_queue` rather than queuing an impossible `update` without a server ID.
- **Create offline → Delete offline (before synced):** Cancels and deletes the pending `create` operation from `sync_queue` and hard-deletes the local row immediately with zero unnecessary network requests.
- **Synced contact → Edit offline → Delete offline:** Soft-deletes the contact locally (`is_deleted = 1`) for instant optimistic removal, removes any pending `update` operation, and enqueues a single `delete` operation.
- **Pull-to-refresh / Pagination vs. Dirty Local Rows:** When upserting remote pages from DummyJSON, any local row with `syncStatus != synced` or `isDeleted == true` is **protected from overwrite** so stale server snapshots cannot clobber unsynced local changes.
- **DummyJSON Simulated ID `209` Collision:** DummyJSON's `POST /users/add` always returns `id: 209` without persisting server-side. Creating multiple contacts offline and syncing them guards against SQLite `UNIQUE(remote_id)` constraint collisions when `209` is already assigned locally.

---

## Testing & Coverage

Run all unit and widget tests with coverage using a single command:

```bash
flutter test --coverage
```

Observed results (`27` tests passing, `0` analyzer issues):

| Layer | Covered / Total Lines | Coverage |
| --- | --- | --- |
| `lib/data` | 489 / 632 | **77.4%** |
| `lib/domain` | 73 / 140 | **52.1%** |
| `lib/presentation` | 576 / 872 | **66.1%** |
| `lib/core` | 65 / 129 | **50.4%** |
| **Total** | **1203 / 1773** | **67.9%** |

### Key Scenarios Covered

- First-run offline launch with empty cache shows actionable offline state (no infinite spinner).
- Offline create → reconnect auto-sync, exponential backoff retry, manual retry, and mid-sync connection drop.
- Queue coalescing (create+edit, create+delete, edit+delete, and pull-to-refresh dirty-row protection).
- Rapid search keystrokes debounced (350ms) with `CancelToken` + generation guard ignoring stale responses.
- Form validation, double-tap Save submission lock, delete confirmation dialog, and narrow-screen (`320px`) + `1.8x` text-scale overflow checks.

---

## Completed Features, Assumptions & Known Notes

### Completed
- **Must-haves:** Paginated list with loading/retry footer, pull-to-refresh, debounced online + offline search, detail view, validated create/edit form, optimistic delete with confirmation, offline-first SQLite store, persistent pending/failed sync queue with exponential backoff, all §4 edge cases, unit + widget tests, and clean git history.
- **Bonuses:** Persisted light/dark theme toggle (`SharedPreferences`), sort options (`Default`, `Name A–Z`, `City A–Z`), and GitHub Actions CI + Android APK build workflow.

### Assumptions & Known Notes
- **DummyJSON Simulated Mutations:** Because `dummyjson.com/users` does not persist `POST`/`PUT`/`DELETE` server-side and returns `404` for subsequent `PUT`/`DELETE` on simulated ID `209`, editing or deleting an already-synced locally created contact will intentionally surface as a failed sync item demonstrating retry/backoff and error surfacing.
- **Local Android SDK:** An Android SDK is not installed on the authoring macOS environment, so Android APK compilation is configured and executed via the GitHub Actions workflow (`ci_and_apk.yml`).
