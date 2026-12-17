# Bug Fixes (B1–B10) & Design Alignment Mapping

This document records every critical defect (**B1–B10**) resolved during the MVP completion and maps each implemented Flutter screen to the design references under `/mnt/a1238a7f-709d-4b31-8b68-105791e5c634/Personal projects/book-keeping-app/designs`.

---

## 1. Resolved Defects (B1–B10)

### B1 — Filtered-Balance Corruption & Dashboard/Transactions Filter Coupling
- **Root Cause**: `balanceSummaryProvider` and `friendBalanceProvider` previously watched `transactionsListProvider` (which applies `transactionFilterProvider`), and `DashboardView` read `transactionsListProvider` and mutated `transactionFilterProvider`. Searching or filtering in Transactions corrupted dashboard and friend totals.
- **Fix**:
  - `lib/app/providers.dart`: Added `allTransactionsProvider` (`AllTransactionsNotifier`) returning unfiltered `getTransactions(null)`. Rewired `balanceSummaryProvider` and `friendBalanceProvider` to watch `allTransactionsProvider`.
  - `lib/app/providers.dart`: `TransactionsListNotifier` now derives filtered and sorted results from `allTransactionsProvider`, `transactionFilterProvider`, and `friendsListProvider`, and invalidates `allTransactionsProvider` on every mutation.
  - `lib/features/dashboard/dashboard_view.dart`: Watches `allTransactionsProvider` and `balanceSummaryProvider` with local `_dateRangeFilter` state; never reads or mutates `transactionFilterProvider`.
- **Verification**: `test/providers/state_providers_test.dart`, `test/widgets/dashboard_screen_test.dart`, `test/widgets/friends_screen_test.dart`, `test/widgets/friend_detail_screen_test.dart`, and `integration_test/app_test.dart` (Journey 3).

### B2 — `FilterCriteria` Search, Date Bounds, Sort & Clear Flags
- **Root Cause**: `FilterCriteria.matches` ignored `tx.notes`, lacked sort options, used `isAfter(now)` for `last30Days` (risking same-day exclusions), could not clear nullable `friendId`/`category`/`customStartDate`/`customEndDate` in `copyWith`, and `PersistentTransactionsRepository.getTransactions` omitted `friendNames`.
- **Fix**:
  - `lib/domain/entities/filter_criteria.dart`: Added `TransactionSortOption { newest, oldest, highestAmount, lowestAmount }`, `applySort(...)`, `tx.notes` matching, end-of-day clamping (`23:59:59.999`) for `last30Days` and `customEndDate`, and `clearFriendId` / `clearCategory` / `clearCustomDates` flags on `copyWith`.
  - `lib/data/repositories/in_memory_transactions_repository.dart` & `persistent_transactions_repository.dart`: Added optional `Map<String, String>? friendNames` parameter to `getTransactions` and `watchTransactions`.
- **Verification**: `test/unit/filter_criteria_test.dart` and `test/repositories/transactions_repository_test.dart`.

### B3 — Preferences Async Readiness Race & Router Onboarding Guard
- **Root Cause**: `PreferencesNotifier.build()` returned synchronous defaults while loading asynchronously without readiness tracking. `SplashView` relied on a fixed delay, and `GoRouter` had no `redirect` guard for shell deep-links or `resetAll()`.
- **Fix**:
  - `lib/app/providers.dart`: Added `PreferencesReadyNotifier` (`preferencesReadyProvider`), `RouterRefreshNotifier` (`routerRefreshProvider`), and `PreferencesNotifier.ensureLoaded()` with `_mutationEpoch` protection so stale async loads never overwrite newer mutations.
  - `lib/features/splash/splash_view.dart`: Awaits `ensureLoaded()` alongside a `300ms` minimum display timer, honors `MediaQuery.disableAnimationsOf(context)`, and stops `_controller` before routing.
  - `lib/app/router.dart`: Configured `refreshListenable: refreshNotifier` and `redirect` guarding `/dashboard`, `/transactions`, `/friends`, and `/settings` to `/onboarding` when `prefsReady && !prefs.hasCompletedOnboarding` (while keeping `/friends/new` accessible from the onboarding CTA).
- **Verification**: `test/providers/state_providers_test.dart` (GoRouter Redirect Contract Tests), `test/widgets/splash_screen_test.dart`, and `integration_test/app_test.dart` (Journeys 1 & 7).

### B4 — Hardcoded USD Currency & Missing Explicit Direction Labels in `BalancePill` / Form
- **Root Cause**: `BalancePill` hardcoded `$` / `USD` and used `'Owed '` instead of `'Owed to you '`, and `AddTransactionView` hardcoded `Amount ($)` and `Icons.attach_money`.
- **Fix**:
  - `lib/core/widgets/balance_pill.dart`: Added optional `currencyCode` and `currencySymbol` constructor args, reads `preferencesStateProvider` when mounted inside a `ProviderScope` (falling back to `'USD'`/`'$'` standalone), and displays `AppStrings.owedToYou` (`'Owed to you'`) / `AppStrings.youOwe` (`'You owe'`) with directional arrows.
  - `lib/features/transactions/add_transaction_view.dart`: Uses `'Amount (${prefs.currencySymbol})'`, `prefixText: '${prefs.currencySymbol} '`, and `Icons.payments_outlined`.
- **Verification**: `test/widgets/design_system_widgets_test.dart`, `test/widgets/add_transaction_screen_test.dart`, and `integration_test/app_test.dart` (Journey 7).

### B5 — Transaction Edit Mode State Corruption & Dropdown/Validation Bugs
- **Root Cause**: Edit mode in `AddTransactionView` overwrote `createdAt` with `DateTime.now()`, reset `status` to `pending`, triggered loading inside `build()`, read from filtered `transactionsListProvider`, risked a `DropdownButtonFormField` assertion if `_selectedFriendId` was absent, and lacked empty-friends guidance and disabled-save protection.
- **Fix**:
  - `lib/features/transactions/add_transaction_view.dart`: Loads target transaction once via `_loadExistingTransactionOnce()` from `allTransactionsProvider` (or repository fallback); preserves `existing.createdAt` and `existing.status` while setting `updatedAt: DateTime.now()`; guards `DropdownButtonFormField` `value` via `validSelectedFriendId`; shows `tx_empty_friends_card` with `Add Friend` CTA when `friends.isEmpty`; validates inline (`AutovalidateMode.onUserInteraction`) and disables Save (`canSubmit`) when invalid or `_isLoading`.
- **Verification**: `test/widgets/edit_transaction_screen_test.dart`, `test/widgets/add_transaction_screen_test.dart`, and `integration_test/app_test.dart` (Journey 4).

### B6 — Transaction Detail Delete Safety, Unsettle & Navigation
- **Root Cause**: `TransactionDetailView` deleted without confirmation, had no way to revert a settled transaction to pending, read from filtered `transactionsListProvider`, had a non-tappable friend row, and lacked timestamp/category icon details.
- **Fix**:
  - `lib/features/transactions/transaction_detail_view.dart`: Reads from `allTransactionsProvider`; gates deletion behind `showConfirmDialog(..., isDestructive: true)`; adds `"Mark as Active"` (`unsettleTransaction`) for settled transactions; makes `tx_detail_friend_row` tap through to `/friends/detail/${resolvedTx.friendId}`; renders `DateFormatter.formatDateTime` and `TransactionCategoryUtils.iconFor(resolvedTx.category)`.
- **Verification**: `test/widgets/transaction_detail_screen_test.dart` and `integration_test/app_test.dart` (Journeys 4 & 5).

### B7 — Friend Detail Dark Mode, Confirmations, CRUD & Filter Isolation
- **Root Cause**: `FriendDetailView` used light-only `Colors.grey.shade100` / `AppColors.debtLight`, ran `Settle All` without confirmation, lacked Edit/Delete Friend actions, read history from filtered `transactionsListProvider`, and omitted phone display and date grouping.
- **Fix**:
  - `lib/features/friends/friend_detail_view.dart`: Uses `AppColors.neutralSurface`, `debtSurface`, `creditSurface`, `debtForeground`, and `creditForeground`; gates `Settle All` with `showConfirmDialog`; adds app bar `PopupMenuButton` with `Edit Friend` (`/friends/edit/:id`) and `Delete Friend` (confirmation + cascade deletion); reads history from `allTransactionsProvider` and balance from `friendBalanceProvider`; displays email, phone, and date-grouped history headers (`Today`, `Yesterday`, `MMMM yyyy`).
- **Verification**: `test/widgets/friend_detail_screen_test.dart` and `integration_test/app_test.dart` (Journey 5).

### B8 — Help View Dark-Mode Contrast, Search, Categories & Offline Actions
- **Root Cause**: `HelpView` used `Colors.grey.shade700` (poor contrast in dark mode) and lacked search, category filters, and offline support actions.
- **Fix**:
  - `lib/features/help/help_view.dart`: Uses `Theme.of(context).colorScheme.onSurfaceVariant` and `AppColors` tokens; adds `help_search_field`, category `ChoiceChip` filters, grouped `ExpansionTile` FAQ cards from `AppStrings.faqs`, and the `"Need More Help?"` card (`Replay Onboarding Guide`, `Copy App & Diagnostics Summary`, `View Privacy & Offline Storage Summary`).
- **Verification**: `test/widgets/help_screen_test.dart` and `integration_test/app_test.dart` (Journey 8).

### B9 — Cascade Deletion, Duplicate Contact Checks, Atomic Rollback & Uniform `clearAll()`
- **Root Cause**: Deleting a friend left orphan transactions; duplicate checks only examined `name`; `Persistent*Repository` mutated `_cache` before `_persist()` succeeded and wiped all entries if one JSON item failed to parse; `InMemory*Repository` lacked `clearAll()`.
- **Fix**:
  - `lib/app/providers.dart`: `FriendsListNotifier.deleteFriend` calls `transactionsRepositoryProvider.deleteTransactionsByFriend(id)` before deleting the friend and invalidates `allTransactionsProvider`.
  - `lib/domain/entities/friend.dart`, `lib/data/repositories/*friends_repository.dart`: Enforced normalized `name`, `email`, and `phone` duplicate checks (`DuplicateFailure`).
  - `lib/data/repositories/persistent_friends_repository.dart` & `persistent_transactions_repository.dart`: Added `_persistWithRollback(snapshot)` and per-item defensive `try/catch` in `_load()`.
  - `lib/domain/repositories/friends_repository.dart` & `transactions_repository.dart` (+ `InMemory*` and `Persistent*` implementations): Added `clearAll()`.
- **Verification**: `test/repositories/friends_repository_test.dart`, `test/repositories/transactions_repository_test.dart`, `test/repositories/persistent_persistence_test.dart`, and `test/providers/state_providers_test.dart`.

### B10 — Android `applicationId` / `namespace` & CI Release APK Workflow
- **Root Cause**: `android/app/build.gradle.kts` contained an illegal hyphen (`com.book-keeping.app.flutter_book_keeping_app`) mismatching `MainActivity.kt`, and `.github/workflows/release-apk.yml` referenced an undefined `$VERSION` APK filename instead of Flutter's `app-release.apk`.
- **Fix**:
  - `android/app/build.gradle.kts`: Set `namespace` and `applicationId` to `"com.bookkeeping.app.bookkeeping_app"`.
  - `.github/workflows/release-apk.yml`: Pointed APK verification and GitHub Release upload to `build/app/outputs/flutter-apk/app-release.apk` and added formatting, static analysis, unit/widget tests, and integration tests.
- **Verification**: Direct inspection of `android/app/build.gradle.kts` and `.github/workflows/release-apk.yml`.

---

## 2. Gate 2 Hardening Edge-Case Fixes (`01e88ba`)

Four additional edge-case defects uncovered during Gate 2 adversarial review were resolved on `development` (`01e88ba`) with permanent regression tests:

### H1 — `Money.parse` Integer Multiplication Overflow (VM & `dart2js` Web Safe)
- **Root Cause**: `Money.parse` computed `(whole * 100) + fraction` without checking `whole` against an upper bound, allowing extremely large numeric strings to wrap/overflow silently; additionally, `dart2js` flagged `0x7FFFFFFFFFFFFFFF` from the initial guard (`01e88ba`) as incompatible with JavaScript 53-bit integers during Gate 1 web release verification.
- **Fix**: `lib/core/utils/money.dart` (`01e88ba`, refined in `428ee57`) — Defined `static const int _maxSafeMinorUnits = 0x1FFFFFFFFFFFFF` (`9007199254740991`, JS-safe 53-bit max) and added `if (whole > (_maxSafeMinorUnits - fraction) ~/ 100)` throwing `const ValidationFailure('Amount is too large')`.
- **Verification**: `test/unit/money_test.dart` (`rejects 64-bit integer multiplication overflow with ValidationFailure("Amount is too large")`, covering `'184467440737095517'`, `'92233720368547759'`, and `'90071992547410'`).

### H2 — `TransactionsView` `Dismissible` Tree Desync on Delete Failure
- **Root Cause**: `TransactionsView` awaited `deleteTransaction` inside `onDismissed` after `confirmDismiss` returned `true`. If `deleteTransaction` threw a `StorageFailure`, the row had already been dismissed from the `Dismissible` tree, causing UI/state mismatch or rebuild assertions.
- **Fix**: `lib/features/transactions/transactions_view.dart` — Awaits `deleteTransaction(tx.id)` inside `confirmDismiss` after user confirmation, returning `true` only on success and catching errors to display `'Failed to delete transaction: $error'` while returning `false` so the row remains intact (`onDismissed` is a no-op).
- **Verification**: `test/widgets/transactions_screen_test.dart` (`TransactionsView swipe-to-delete failure shows error snackbar and keeps Dismissible tree healthy on rebuild`).

### H3 — Partial Null-Clearing of Custom Date Bounds
- **Root Cause**: `FilterCriteria.copyWith` only had a combined `clearCustomDates` boolean, so `TransactionFilterNotifier.setCustomDateRange(start, end)` could not clear a single bound (`customStartDate` or `customEndDate`) when `null` was passed for only one side.
- **Fix**: `lib/domain/entities/filter_criteria.dart` & `lib/app/providers.dart` — Added `clearCustomStartDate` and `clearCustomEndDate` flags to `FilterCriteria.copyWith` and passed `clearCustomStartDate: start == null` and `clearCustomEndDate: end == null` in `TransactionFilterNotifier.setCustomDateRange`.
- **Verification**: `test/providers/state_providers_test.dart` (`TransactionFilterNotifier.setCustomDateRange clears nullable bounds when null is passed`).

### H4 — `Persistent*Repository.clearAll()` Unchecked `SharedPreferences.remove()` Result
- **Root Cause**: `PersistentFriendsRepository.clearAll()` and `PersistentTransactionsRepository.clearAll()` did not inspect the `bool` returned by `_prefs.remove(...)`, clearing `_cache` even if the underlying platform store failed to remove the key.
- **Fix**: `lib/data/repositories/persistent_friends_repository.dart` & `persistent_transactions_repository.dart` — Checks `final ok = await _prefs.remove(...)`; when `!ok`, throws `StorageFailure` and preserves `_cache`.
- **Verification**: `test/repositories/persistent_persistence_test.dart` (`PersistentFriendsRepository and PersistentTransactionsRepository clearAll throw StorageFailure and preserve cache when SharedPreferences.remove returns false`).

---

## 3. Design-to-Flutter Screen Alignment Mapping

Reference root: `/mnt/a1238a7f-709d-4b31-8b68-105791e5c634/Personal projects/book-keeping-app/designs`

| Screen / Flow | Design Reference Folders | Implemented Flutter File | Key Aligned Elements |
|---|---|---|---|
| **Splash** | `splash_screen_1`, `splash_screen_2` | `lib/features/splash/splash_view.dart` | Light/dark adaptive gradient, concentric wallet badge, `BookKeeping` title & tagline, `LinearProgressIndicator`, reduced-motion awareness, async `ensureLoaded()` gate |
| **Onboarding** | `onboarding_feature_highlights_dark_theme_1..2`, `onboarding_permissions_request_dark_theme_1..2`, `onboarding_initial_setup_light_theme_1..2` | `lib/features/onboarding/onboarding_view.dart` | 3-step `PageView` with `Step X of 3` & `Skip`: (1) `Track Debts & Credits Easily`, (2) `Your Privacy Comes First` with optional `Acknowledge & Continue` / `Maybe Later`, (3) `Let's Get Started!` with optional Display Name, `Add Your First Friend`, and `Skip for now` |
| **Dashboard** | `home_dashboard_1`, `home_dashboard_2` | `lib/features/dashboard/dashboard_view.dart` | Centered `Financial Overview` AppBar with wallet icon, search & help buttons; `BalanceCard.hero`; `Owed to you` & `You owe` metric cards; scrollable Quick Actions (`Add Expense`, `Add Friend`, `Settle Up` bottom sheet, `View Friends`); `Recent Activity` with local date filter & `ActivityTile`; FAB `+` |
| **Transactions List** | `transactions_list_view_all_1`..`16` | `lib/features/transactions/transactions_view.dart` | Inline search bar; direction filter chips (`All`, `Owed to me`, `I owe`, `Settled`); Sort & Date Range pills (`All Time`, `This Month`, `Last 30 Days`, `Custom`); `List` / `Grid` / `Table` view mode switcher; date/month headers; `Dismissible` swipe edit & delete; `_TotalsFooterBar`; CSV export |
| **Add / Edit Transaction** | `add_edit_transaction_1`, `add_edit_transaction_2` | `lib/features/transactions/add_transaction_view.dart` | `Owed to me (+)` / `I owe (-)` `SegmentedButton`; friend dropdown + `_recentFriends` chips (or empty-friends CTA); currency-aware amount field; description, category with icon, date picker, optional notes; inline validation & disabled-save guard |
| **Transaction Details** | `transaction_details_1`, `transaction_details_2` | `lib/features/transactions/transaction_detail_view.dart` | Hero card with avatar, formatted amount, status pill; tappable Friend row, description, category icon, date & time, notes; `Mark as Settled` / `Mark as Active`, `Edit Transaction`, `Delete Transaction` with `ConfirmDialog` |
| **Friends List** | `friend_list_1`..`4` | `lib/features/friends/friends_view.dart` | Search by name/email/phone; alphabetical sorting with `A–Z` (`#`) headers; `AvatarBadge`, secondary contact, `BalancePill`, chevron; AppBar add icon & FAB |
| **Add / Edit Friend** | `add_friend_1`, `add_friend_2` | `lib/features/friends/add_friend_view.dart` | Live initials avatar preview; Full Name `*`, Email, Phone fields with inline normalized duplicate validation; AppBar `Save` and bottom `Save Friend` / `Update Friend` button |
| **Friend Details** | `friend_details_transactions_1`, `friend_details_transactions_2` | `lib/features/friends/friend_detail_view.dart` | Avatar, name, email, phone; theme-aware per-friend Net Balance card; `Add Expense` & `Settle All` (with confirmation); `PopupMenuButton` (`Edit Friend`, `Delete Friend` with cascade); date-grouped history |
| **Settings & Export** | `transactions_list_view_all_17`, `transactions_list_view_all_18` | `lib/features/settings/settings_view.dart` | Profile Display Name dialog; Dark Mode toggle & Appearance Theme selector; Currency, Date Format, Language selectors; CSV & JSON exports with `ConfirmDialog`; Reset All Data; Help, Replay Onboarding, About dialog |
| **Help & FAQs** | `help_screen_1`..`4`, `getting_started_faqs_light_theme`, `getting_started_faqs_dark_theme` | `lib/features/help/help_view.dart` | FAQ search field, category filter `ChoiceChip`s, grouped `ExpansionTile` articles, and `"Need More Help?"` offline support card |
