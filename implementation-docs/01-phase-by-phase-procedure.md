# Phase-by-Phase Implementation Procedure

This guide records the exact sequence of steps executed to complete the BookKeeping Flutter App MVP from a clean baseline through Phase 6 release preparation.

---

## Step 0: Baseline Inspection & Repository Hygiene

Before creating Phase 1 branches off `development`:

1. **Workspace & Design Audit**: Inspected the existing Flutter codebase under `lib/`, `test/`, `android/`, and `.github/workflows/`, alongside the UI/flow references in `/mnt/a1238a7f-709d-4b31-8b68-105791e5c634/Personal projects/book-keeping-app/designs` and the read-only Expo reference (`../book-keeping-app/`).
2. **Local Tooling Exclusions (`.git/info/exclude`)**: Added local agent/editor paths to `.git/info/exclude` so repository status stayed clean without polluting `.gitignore`:
   - `.claude/`, `.gemini/`, `.github/copilot-instructions.md`, `.github/skills/`, `.opencode/`, `.pi/`, `.vscode/`, `CLAUDE.md`, `GEMINI.md`, `opencode.json`, `.gortex/`
3. **Clean `development` Baseline**: Unstaged/discarded previously staged broken edits (`git restore --staged . && git checkout -- .`) so every phase branched from a clean `development` state (`b121fc3`), deferring the clean fixes for `android/app/build.gradle.kts` and `.github/workflows/release-apk.yml` into Phase 1.

---

## Phase 1: Foundation, Bug Fixes & Data Layer (`phase-1/foundation-data-fixes`)

- **Squash Commit**: `9e3e145` (`feat(phase-1): complete foundation bug fixes, data layer hardening, and export service`)
- **Diff Summary**: `32 files changed, 2692 insertions(+), 181 deletions(-)`

### Execution Steps
1. **Android & CI Build Fixes (B10)**:
   - Updated `android/app/build.gradle.kts` `namespace` and `applicationId` to `"com.bookkeeping.app.bookkeeping_app"` (removing the illegal hyphen and aligning with `MainActivity.kt`).
   - Updated `.github/workflows/release-apk.yml` to enforce `dart format --output=none --set-exit-if-changed lib test`, run `flutter analyze` and `flutter test`, and verify/upload the real Flutter output `build/app/outputs/flutter-apk/app-release.apk` instead of an undefined `$VERSION` filename.
2. **Domain & Entity Upgrades (`lib/domain/`)**:
   - Added nullable `updatedAt` to `Transaction` (`lib/domain/entities/transaction.dart`) and `TransactionModel` (`lib/data/models/transaction_model.dart`).
   - Added `normalizedName`, `normalizedEmail`, and `normalizedPhone` getters to `Friend` (`lib/domain/entities/friend.dart`).
   - Extended `UserPreferences` (`lib/domain/entities/user_preferences.dart`) with `AppDateFormatPreference` (`medium`, `ddmmyyyy`, `iso`), `localeCode` (default `'en'`), and `localStoragePermissionAcknowledged`.
   - Upgraded `FilterCriteria` (`lib/domain/entities/filter_criteria.dart`) with `TransactionSortOption` (`newest`, `oldest`, `highestAmount`, `lowestAmount`), `applySort(...)`, `notes` search matching, end-of-day clamping (`23:59:59.999`) for `last30Days` and `customEndDate`, and explicit `clearFriendId` / `clearCategory` / `clearCustomDates` flags in `copyWith(...)`.
3. **Repository Contracts & Persistence Hardening (`lib/domain/repositories/`, `lib/data/repositories/`)**:
   - Added `clearAll()` to `FriendsRepository` and `TransactionsRepository`; added `unsettleTransaction(String id)` and `deleteTransactionsByFriend(String friendId)` to `TransactionsRepository`.
   - Added `setUserName`, `setDateFormat`, `setLocaleCode`, and `setStoragePermissionAcknowledged` to `PreferencesRepository`, `LocalPreferencesRepository`, and `test/helpers/fake_preferences_repository.dart`.
   - Hardened `PersistentFriendsRepository` and `PersistentTransactionsRepository` with `_persistWithRollback(...)` (restoring `_cache` on `StorageFailure`) and defensive per-item JSON parsing in `_load()` so one malformed record never wipes valid stored records.
   - Added schema version tracking (`bookkeeping_schema_version = 1`) in `LocalPreferencesRepository`.
4. **Formatting, Constants & Export Service (`lib/core/`, `lib/domain/services/`, `lib/data/services/`)**:
   - Updated `DateFormatter` (`lib/core/formatting/date_formatter.dart`) to honor `AppDateFormatPreference` and added `formatTime` / `formatDateTime`.
   - Centralized labels, currency metadata (`USD`, `EUR`, `GBP`, `ETB`), language map, and categorized FAQs in `AppStrings` (`lib/core/constants/app_strings.dart`).
   - Created `ExportWriter` / `ExportResult` (`lib/domain/services/export_writer.dart`), conditional factory (`export_writer_factory.dart` -> `export_writer_io.dart`, `export_writer_web.dart`, `export_writer_stub.dart`), and `DataExportService` (`lib/data/services/data_export_service.dart`) for RFC 4180 CSV and JSON full-backup generation.
5. **Providers & Router Guard (`lib/app/providers.dart`, `lib/app/router.dart`)**:
   - Introduced `allTransactionsProvider` (`AllTransactionsNotifier`) and rewired `balanceSummaryProvider` and `friendBalanceProvider` to watch `allTransactionsProvider` instead of filtered `transactionsListProvider` (fixing B1).
   - Added `PreferencesReadyNotifier` (`preferencesReadyProvider`), `RouterRefreshNotifier` (`routerRefreshProvider`), `PreferencesNotifier.ensureLoaded()` with `_mutationEpoch` race protection, and `GoRouter.redirect` guarding `/dashboard`, `/transactions`, `/friends`, `/settings` when `!hasCompletedOnboarding` (fixing B3).
   - Wired cascade deletion (`deleteTransactionsByFriend`) in `FriendsListNotifier.deleteFriend` and full multi-repo cleanup in `PreferencesNotifier.resetAll()` (fixing B9).
6. **Phase 1 Tests**: Added/updated unit, repository, and provider tests in `test/unit/data_export_service_test.dart`, `test/unit/date_formatter_test.dart`, `test/unit/filter_criteria_test.dart`, `test/repositories/friends_repository_test.dart`, `test/repositories/transactions_repository_test.dart`, `test/repositories/persistent_persistence_test.dart`, and `test/providers/state_providers_test.dart`.

---

## Phase 2: Design System, Splash & Onboarding (`phase-2/design-system-onboarding`)

- **Squash Commit**: `7ec94a6` (`feat(phase-2): implement design system tokens, shared widgets, adaptive splash, and 3-step onboarding`)
- **Diff Summary**: `18 files changed, 2770 insertions(+), 341 deletions(-)`

### Execution Steps
1. **Design Tokens & Theme (`lib/app/theme/`, `lib/app/app.dart`)**:
   - Expanded `AppColors` (`lib/app/theme/app_colors.dart`) with dark/light semantic tokens (`debtDarkSurface`, `creditDarkSurface`, `debtOnLight`, `debtOnDark`, `creditOnLight`, `creditOnDark`, `darkSurfaceElevated`, `neutralSurfaceLight/Dark`) and context-aware helpers (`textPrimary`, `textSecondary`, `cardSurface`, `cardBorder`, `debtSurface`, `creditSurface`, `debtForeground`, `creditForeground`).
   - Built `AppTheme.lightTheme` and `AppTheme.darkTheme` (`lib/app/theme/app_theme.dart`) with consistent `cardRadius = 16`, `pillRadius = 24`, `buttonRadius = 12`, `minTouchTarget = 48`, `NavigationBarThemeData`, `ChipThemeData`, `DialogThemeData`, `BottomSheetThemeData`, and `InputDecorationTheme`.
   - Wired `themeMode` and `locale` in `BookkeepingApp` (`lib/app/app.dart`).
2. **Shared Design System Widgets (`lib/core/widgets/`)**:
   - Updated `AppButton`, `AppCard`, `AvatarBadge`, `BalancePill`, and `EmptyStateView` in place for dark mode, `48 dp` minimum tap targets, semantics, and currency awareness (`BalancePill` reads `preferencesStateProvider` inside `ProviderScope` or accepts explicit `currencyCode`/`currencySymbol`, using `'Owed to you '` / `'You owe '` labels).
   - Added `BalanceCard` (`.hero` & `.metric`), `ActivityTile`, `ConfirmDialog` (`showConfirmDialog`), `ErrorState`, and `LoadingState`.
3. **Adaptive Splash & 3-Step Onboarding (`lib/features/splash/`, `lib/features/onboarding/`)**:
   - Upgraded `SplashView` with light/dark adaptive gradients, logo halo, progress indicator, `MediaQuery.disableAnimationsOf(context)` reduced-motion support, `ensureLoaded()` await + `300ms` delay, and `_controller.stop()` before routing.
   - Upgraded `OnboardingView` into a 3-step `PageView` (`Track Debts & Credits Easily`, `Your Privacy Comes First` with optional `Acknowledge & Continue` / `Maybe Later`, and `Let's Get Started!` with optional display name, `Add Your First Friend` -> `/friends/new`, and `Skip for now`), preserving existing `userName` when replayed.
4. **Phase 2 Tests**: Added `test/widgets/design_system_widgets_test.dart` and updated `test/widgets/splash_screen_test.dart` and `test/widgets/onboarding_screen_test.dart`.

---

## Phase 3: Dashboard & Transactions Feature (`phase-3/dashboard-transactions`)

- **Squash Commit**: `5edf2df` (`feat(phase-3): align dashboard and transactions screens with designs and fix B1/B4/B5/B6`)
- **Diff Summary**: `10 files changed, 3544 insertions(+), 785 deletions(-)`

### Execution Steps
1. **Dashboard (`lib/features/dashboard/dashboard_view.dart`)**:
   - Switched `DashboardView` to watch `allTransactionsProvider` and `balanceSummaryProvider` with local `_dateRangeFilter` state—eliminating B1 coupling to `transactionFilterProvider`.
   - Aligned layout to `home_dashboard_1`/`2`: wallet icon + `Financial Overview` + search & help icon actions, personalized greeting, `BalanceCard.hero`, `Owed to you` / `You owe` metric cards, horizontally scrollable Quick Actions (`Add Expense`, `Add Friend`, `Settle Up` bottom sheet with `ConfirmDialog`, `View Friends`), `Recent Activity` list (`ActivityTile`), pull-to-refresh, and `FloatingActionButton`.
2. **Transactions List (`lib/features/transactions/transactions_view.dart`)**:
   - Added `TransactionsViewMode` (`list`, `grid`, `table`) switcher, `TransactionSortOption` menu (`Newest`, `Oldest`, `Highest`, `Lowest`), `DateRangeFilter` menu (`All Time`, `This Month`, `Last 30 Days`, `Custom` with `showDateRangePicker`), and date/month grouping headers in List mode.
   - Added `Dismissible` swipe-to-edit / swipe-to-delete (gated by `showConfirmDialog`), bottom `_TotalsFooterBar` (`Total You Owe` / `Total Owed to You`), CSV export button with confirmation dialog + `DataExportService`, and pull-to-refresh.
3. **Add/Edit Transaction (`lib/features/transactions/add_transaction_view.dart`)**:
   - Fixed B4/B5: uses `prefs.currencySymbol`, loads existing transaction once via `_loadExistingTransactionOnce()` from `allTransactionsProvider` (or repository fallback), preserves `createdAt` and `status` on edit, guards `DropdownButtonFormField` `value` against missing IDs, renders an empty-friends guidance card (`tx_empty_friends_card`) with `Add Friend` CTA, provides `_recentFriends` quick chips, validates with `AutovalidateMode.onUserInteraction`, disables Save when invalid or `_isLoading`, and pads for `MediaQuery.viewInsetsOf(context).bottom`.
4. **Transaction Detail (`lib/features/transactions/transaction_detail_view.dart`) & Category Icons (`transaction_category_utils.dart`)**:
   - Fixed B6: watches `allTransactionsProvider`, confirms delete with `showConfirmDialog`, adds `Mark as Active` (`unsettleTransaction`) for settled items, links Friend row to `/friends/detail/${resolvedTx.friendId}`, and shows `DateFormatter.formatDateTime` + `TransactionCategoryUtils.iconFor(...)`.
5. **Phase 3 Tests**: Updated/expanded `dashboard_screen_test.dart`, `transactions_screen_test.dart`, `add_transaction_screen_test.dart`, `edit_transaction_screen_test.dart`, and `transaction_detail_screen_test.dart`.

---

## Phase 4: Friends, Settings, Help & Router Wiring (`phase-4/friends-settings-help`)

- **Squash Commit**: `e6a14f9` (`feat(phase-4): upgrade friends, settings, and help screens with B7/B8 fixes and router wiring`)
- **Diff Summary**: `11 files changed, 3786 insertions(+), 744 deletions(-)`

### Execution Steps
1. **Friends List (`lib/features/friends/friends_view.dart`)**:
   - Implemented alphabetical sorting with `A-Z` (and `#`) sticky-style section headers, search across name, email, and normalized phone digits, theme-aware `AppCard` + `BalancePill`, pull-to-refresh, and empty/error/loading states.
2. **Add / Edit Friend (`lib/features/friends/add_friend_view.dart`) & Router (`lib/app/router.dart`)**:
   - Wired `/friends/edit/:id` in `lib/app/router.dart` to pass `friendId` into `AddFriendView(friendId: id)`.
   - Implemented edit-mode loading (`_loadExistingFriendOnce`), live initials avatar preview, normalized duplicate checks (`_validateNameWithDuplicate`, `_validateEmailWithDuplicate`, `_validatePhoneWithDuplicate`), disabled Save (`friend_appbar_save_button` & `friend_save_button`) while invalid/submitting, and recoverable not-found state.
3. **Friend Detail (`lib/features/friends/friend_detail_view.dart`)**:
   - Fixed B7: replaced light-only colors with `AppColors` theme-aware surfaces/foregrounds, displayed email & phone, added `PopupMenuButton` with `Edit Friend` and `Delete Friend` (confirmation + cascade deletion), gated `Settle All` with `showConfirmDialog`, switched history to `allTransactionsProvider`, and added date-grouped history headers.
4. **Settings (`lib/features/settings/settings_view.dart`)**:
   - Implemented Display Name editor dialog (`_EditDisplayNameDialog`), Dark Mode quick switch + Appearance Theme dropdown, guarded Currency dropdown (`USD`, `EUR`, `GBP`, `ETB`), Date Format dropdown (`MMM dd, yyyy`, `dd/MM/yyyy`, `yyyy-MM-dd`), Language dropdown, CSV & JSON backup exports via `DataExportService` + confirmation dialogs, Replay Onboarding, About dialog, and Reset All Data (`ConfirmDialog` -> `resetAll()` -> automatic router redirect to `/onboarding`).
5. **Help (`lib/features/help/help_view.dart`)**:
   - Fixed B8: replaced `Colors.grey.shade700` with `Theme.of(context).colorScheme.onSurfaceVariant` and `AppColors`, added FAQ search bar + category `ChoiceChip` filters + grouped `ExpansionTile` cards, and implemented the `"Need More Help?"` card (`Replay Onboarding Guide`, `Copy App & Diagnostics Summary`, `View Privacy & Offline Storage Summary`).
6. **Phase 4 Tests**: Updated/expanded `friends_screen_test.dart`, `add_friend_screen_test.dart`, `friend_detail_screen_test.dart`, `settings_screen_test.dart`, and `help_screen_test.dart`.

---

## Phase 5: Responsive, Accessibility & E2E Integration Verification (`phase-5/e2e-a11y-verification`)

- **Squash Commit**: `99ace7f` (`test(phase-5): add E2E integration tests, responsive/a11y suite, and CI integration_test check`)
- **Diff Summary**: `6 files changed, 1816 insertions(+), 1 deletion(-)`

### Execution Steps
1. **E2E Harness & Dependencies (`pubspec.yaml`, `integration_test/helpers/test_harness.dart`)**:
   - Added `integration_test: sdk: flutter` to `dev_dependencies` in `pubspec.yaml`.
   - Built `E2eHarness` and `E2eAppSession` using real `LocalPreferencesRepository`, `PersistentFriendsRepository`, and `PersistentTransactionsRepository` over `SharedPreferences`, plus `FakeExportWriter` and `E2eHarness.restartApp(...)` to simulate cold restarts.
2. **9 E2E User Journeys (`integration_test/app_test.dart`)**:
   - Covered fresh launch & onboarding deep-link guard + skip path, friend CRUD & duplicate rejection, debt/credit balance & B1 filter isolation, transaction edit/delete confirmation, settle/unsettle/settle-all/cascade delete, view modes/sort/date-range/CSV export, settings/theme/currency/date-format/replay/reset, help search/diagnostics/privacy, and full cold-restart offline persistence.
3. **Responsive & Accessibility Matrix (`test/widgets/accessibility_responsive_test.dart`)**:
   - Verified 12 screen configurations across `320x640`, `390x844`, and `430x932` viewports in Light & Dark modes, `1.0x`/`1.3x`/`1.6x` text scales on `320x640`, `disableAnimations: true`, keyboard `viewInsets: EdgeInsets.only(bottom: 240)` on form screens, `>= 48 dp` tap targets on `IconButton`/`FloatingActionButton`/`AppButton`/tappable `AppCard`, tooltips/semantics, and explicit non-color-only debt/credit labels.
4. **CI Workflow Update (`.github/workflows/release-apk.yml`)**:
   - Extended `dart format --output=none --set-exit-if-changed` to cover `lib test integration_test` and added the `flutter test -d flutter-tester integration_test` step.

---

## Gate 2 Hardening: Edge-Case Fixes & Regression Tests (`development`)

- **Commit**: `01e88ba` (`fix(hardening): resolve Gate 2 edge-case bugs with permanent regression tests`)
- **Diff Summary**: `10 files changed, 196 insertions(+), 9 deletions(-)`

### Execution Steps
1. **`Money.parse` Overflow Guard (`lib/core/utils/money.dart`, `test/unit/money_test.dart`)**:
   - Added overflow check in `01e88ba`, later refined in `428ee57` (`fix(money): use JS-safe 53-bit max minor units bound for web build`) to use `static const int _maxSafeMinorUnits = 0x1FFFFFFFFFFFFF` (`9007199254740991`, JS-safe 53-bit max) in `if (whole > (_maxSafeMinorUnits - fraction) ~/ 100)` before `(whole * 100) + fraction`, throwing `ValidationFailure('Amount is too large')` cleanly on both VM and `dart2js` web builds.
   - Added permanent regression test in `test/unit/money_test.dart` (including `'90071992547410'`).
2. **`TransactionsView` `Dismissible` Delete Error Handling (`lib/features/transactions/transactions_view.dart`, `test/widgets/transactions_screen_test.dart`)**:
   - Moved `deleteTransaction` execution into `Dismissible.confirmDismiss` (returning `true` only on success, `false` on cancel or failure with an error `SnackBar`), leaving `onDismissed` as a no-op so failed deletes never leave the dismissed widget removed from the tree.
   - Added permanent regression test using `_FailingDeleteTransactionsRepository` in `test/widgets/transactions_screen_test.dart`.
3. **Partial Null-Clearing in `FilterCriteria` & `TransactionFilterNotifier` (`lib/domain/entities/filter_criteria.dart`, `lib/app/providers.dart`, `test/providers/state_providers_test.dart`)**:
   - Added `clearCustomStartDate` and `clearCustomEndDate` flags to `FilterCriteria.copyWith(...)` and wired `TransactionFilterNotifier.setCustomDateRange(start, end)` to pass `clearCustomStartDate: start == null` and `clearCustomEndDate: end == null`.
   - Added permanent regression test in `test/providers/state_providers_test.dart`.
4. **Storage `remove()` Failure Guard in `Persistent*Repository.clearAll()` (`lib/data/repositories/persistent_friends_repository.dart`, `lib/data/repositories/persistent_transactions_repository.dart`, `test/repositories/persistent_persistence_test.dart`)**:
   - Checked the boolean return value of `_prefs.remove(...)` in both `PersistentFriendsRepository.clearAll()` and `PersistentTransactionsRepository.clearAll()`, throwing `StorageFailure` and preserving `_cache` when `remove()` returns `false`.
   - Added permanent regression test in `test/repositories/persistent_persistence_test.dart`.

---

## Phase 6: Implementation Documentation, Final Verification & Release (`phase-6/implementation-docs-release`)

- **Squash Commit**: `055ea40` (`docs(phase-6): add implementation-docs and JS-safe Money.parse bound`)

1. **Documentation Suite**: Authored `implementation-docs/` (`README.md`, `01-phase-by-phase-procedure.md`, `02-bug-fixes-and-design-alignment.md`, `03-git-workflow-and-verification.md`) and cross-linked from `docs/index.md`.
2. **Final Verification Gates**: Re-run `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test`, `flutter test -d flutter-tester integration_test`, and `flutter build web --release`.
3. **Git Squash & GitHub Delivery**: Squash-merge `phase-6/implementation-docs-release` onto `development`, merge `development` into `master`, push `development` and `master` to `origin`, and confirm a clean working tree.

---

## Phase 7: MVP Feature Enhancements (`phase-7/mvp-enhancements`)

1. **Independent Balance Visibility Toggles (`BalanceCard`, `DashboardView`, `UserPreferences`, `LocalPreferencesRepository`)**:
   - Added independent hide/show eye `IconButton` toggles (`>= 48 dp` targets, masked `••••••` text and privacy-safe semantics) on **Total Net Balance**, **Owed to you (Credit)**, and **You owe (Debt)**, persisted in `UserPreferences` (`hideDebtBalance` defaults to `true` until toggled to show).
2. **Multi-Currency Per-Transaction Tracking & Separate Aggregation (`Transaction`, `MultiCurrencyBalanceSummary`, `AddTransactionView`, `TransactionsView`, `DataExportService`)**:
   - Added transaction-specific `currencyCode` and `currencySymbol` to `Transaction` & `TransactionModel`, a currency selector on `AddTransactionView` (defaulting to Settings' default currency) that dynamically updates the Amount field label, prefix, and currency symbol badge, a `Currency` column in CSV export, and separate per-currency summary displays across Dashboard, Transactions footer, Friends, and Friend Detail.
3. **Inline Distinct Friend Creation (`AddTransactionView`)**:
   - Added `"Choose Friend"` / `"New Friend"` mode toggle (plus `"Enter Friend Name Directly"` option when no friends exist) enforcing strict distinct `normalizedName` checks and creating the new `Friend` atomically on save.
4. **Dynamic Category Icons (`TransactionCategoryUtils`, `AddTransactionView`, `DashboardView`, `FriendDetailView`, `TransactionsView`)**:
   - Assigned distinct `IconData` and color accents per category, displayed icons inside `AddTransactionView` category dropdown items and prefix, and unified Dashboard and Friend Detail to use `TransactionCategoryUtils.iconFor`.
5. **Multiple Bank Accounts & Settlement Copy (`BankAccount`, `BankAccountsEditor`, `BankAccountsCard`, `AddFriendView`, `FriendDetailView`, `TransactionDetailView`, `DashboardView`)**:
   - Added optional multi-entry `(Bank Name, Account Number)` support on `Friend` with Add/Remove controls in `AddFriendView` and one-tap Copy cards/chips in `FriendDetailView` (including `Settle All` dialog), owed `TransactionDetailView`, and `DashboardView` Settle Up sheet.
6. **User Profile Settings (`ProfileSettingsView`, `SettingsView`, `/settings/profile`)**:
   - Added `ProfileSettingsView` supporting Display Name, Email, Phone, and personal Bank Accounts (`BankAccountsEditor`), wired from `SettingsView` while retaining quick Display Name edit and Default Currency settings.

---

## Phase 8: Multi-Format Export/Import, `Book-keep` Folder & Notification Links (`feat/export-import-bookkeep`)

1. **Atomic Batch Persistence (`FriendsRepository.replaceAll`, `TransactionsRepository.replaceAll`)**:
   - Added full-snapshot replacement with duplicate validation and rollback on `StorageFailure` across both `InMemory*` and `Persistent*` repositories.
2. **Multi-Format Export & Merge-Safe Import (`DataExportService`, `DataImportService`, `ImportReader`)**:
   - Added full-ledger and single-friend JSON export, tabulated Markdown export (`## Friends`, `## Transactions` tables), and per-individual CSV batch export (`friend_<slug>_<shortId>.csv` when multiple individuals cannot fit in one file).
   - Added `DataImportService` supporting Auto/JSON/Markdown/CSV detection, multi-file CSV merging, duplicate protection, optional `targetFriendId` scope enforcement, and transactional rollback if persistence fails.
3. **`Book-keep` Export Subfolder (`IoExportWriter`, `IoImportReader`)**:
   - Routed local exports on Android/desktop into `<Documents>/Book-keep/<sanitized_filename>` (`AppStrings.exportFolderName = 'Book-keep'`), and updated `IoImportReader.listSavedExportFiles` to scan `Book-keep/` first with fallback to legacy root exports.
4. **Native Document Viewer & File Manager Integration (`ExportOpener`, `ExportOpenerIO`, `ExportOpenerWeb`, `MainActivity.kt`, `file_paths.xml`)**:
   - Implemented `ExportOpener` (`openDocument` / `showInFolder`) supporting Linux (`xdg-open`, `dbus-send` ShowItems with parent-directory fallback), macOS (`open`, `open -R`), Windows (`cmd /c start`, `explorer /select`), and Android (`MethodChannel('com.bookkeeping.app/document_opener')` backed by `FileProvider`).
5. **Interactive Dialogs & Notification Links (`data_transfer_dialogs.dart`, `SettingsView`, `TransactionsView`, `FriendDetailView`)**:
   - Added `ExportPreviewDialog`, `FriendExportSheet`, and `ImportDataDialog`, plus `showExportCompletionSnackBar` and inline `_StatusBanner` actions offering `Open` / `Open First` and `Show in Folder` buttons (`>= 48 dp` touch targets, `320dp`–`430dp` responsive `Wrap` layout, error surfacing).
6. **Comprehensive Verification**:
   - Added `test/unit/export_opener_test.dart`, `test/unit/data_import_service_test.dart`, `Book-keep` persistence/discovery tests, Settings/Transactions/Friend Detail widget tests, responsive/a11y tests for data transfer dialogs, and E2E Journey 11 (`integration_test/app_test.dart`).
