# BookKeeping Flutter App — MVP Implementation Documentation

This directory documents the complete, end-to-end procedure used to take the **BookKeeping Flutter App** from its initial baseline to a production-ready, offline-first MVP aligned with the reference designs in `/mnt/a1238a7f-709d-4b31-8b68-105791e5c634/Personal projects/book-keeping-app/designs`.

---

## 1. Initiative Overview

The MVP completion effort focused on four goals:

1. **Offline-First Reliability & Money Safety**: Guarantee durable local storage via `SharedPreferences`, integer minor-unit arithmetic (`int amountMinor`), and strict unfiltered balance derivation.
2. **Design & Behavioral Alignment**: Translate all reference flows and visual hierarchies into idiomatic Flutter Material 3 screens with complete Light, Dark, and System theme support and zero placeholder or "coming soon" actions.
3. **Defect Elimination (B1–B10)**: Resolve critical state-coupling, filtering, navigation readiness, edit-mode, cascade-deletion, dark-mode, and Android/CI build defects.
4. **Comprehensive Verification & Phased Git Delivery**: Validate every unit, repository, provider, screen, responsive/accessibility rule, and E2E journey, organized on phase branches squash-merged into `development` and delivered to `master`.

---

## 2. Architectural & Money-Safety Invariants

The codebase enforces the following non-negotiable invariants across `lib/`:

| Invariant | Implementation Details |
|---|---|
| **Integer Minor-Unit Money** | All monetary values are stored and aggregated as integer minor units (`int amountMinor`, cents) in `Transaction` (`lib/domain/entities/transaction.dart`) and `Money` (`lib/core/utils/money.dart`), formatted via `MoneyFormatter` (`lib/core/formatting/money_formatter.dart`). No `double` arithmetic is used for balances. |
| **Directional Semantics** | `TransactionDirection.owes` means the user owes the friend (debt). `TransactionDirection.owedToUser` means the friend owes the user (credit). Debt and credit are always paired with explicit text (`You owe` / `Owed to you`) and directional icons—never color alone. |
| **Non-Negative Summary & Pending-Only Aggregation** | `BalanceSummary` (`lib/domain/entities/balance_summary.dart`) enforces `owedToUserMinor >= 0`, `owedByUserMinor >= 0`, and `netBalanceMinor = owedToUserMinor - owedByUserMinor`. `BalanceSummary.fromTransactions(...)` skips `tx.isSettled` transactions. |
| **Unfiltered Balance Source of Truth (B1)** | `allTransactionsProvider` (`AllTransactionsNotifier` in `lib/app/providers.dart`) fetches unfiltered transactions (`getTransactions(null)`). `balanceSummaryProvider`, `friendBalanceProvider`, `DashboardView`, `FriendDetailView`, and `TransactionDetailView` watch `allTransactionsProvider`, ensuring UI filters/search on `transactionsListProvider` never corrupt balances. |
| **Offline-First Persistence & Rollback** | `PersistentFriendsRepository`, `PersistentTransactionsRepository`, and `LocalPreferencesRepository` persist JSON/key-value state to `SharedPreferences` under `bookkeeping_friends_store_v1`, `bookkeeping_transactions_store_v1`, and `pref_*` keys with `bookkeeping_schema_version = 1`. Writes snapshot `_cache` and roll back via `_persistWithRollback` on `StorageFailure`; `_load()` parses per item so one corrupt record cannot discard valid data. |
| **Multi-Currency Separation & Visibility Privacy** | `Transaction` supports optional per-transaction `currencyCode`/`currencySymbol` (defaulting to Settings currency in `AddTransactionView`). `MultiCurrencyBalanceSummary` groups pending balances **separately per currency** without summing incompatible currencies. Dashboard balance cards (`Total Net Balance`, `Owed to you`, `You owe`) each have independent persisted hide/show eye toggles (`hideDebtBalance` defaults to `true`). |
| **Friend & Profile Bank Accounts** | `BankAccount` (`bankName`, `accountNumber`) supports zero or multiple entries on `Friend` and `UserPreferences` (`ProfileSettingsView`), surfaced with one-tap Copy actions wherever the user settles owed balances (`FriendDetailView`, `TransactionDetailView`, `DashboardView` Settle Up sheet). |
| **Cascade & Duplicate Integrity** | `FriendsListNotifier.deleteFriend(id)` deletes associated transactions via `TransactionsRepository.deleteTransactionsByFriend(id)` before removing the friend. `Friend` exposes `normalizedName`, `normalizedEmail`, and `normalizedPhone` to prevent duplicate contacts. |
| **Platform-Safe Export Seam** | `DataExportService` (`lib/data/services/data_export_service.dart`) delegates file output to `ExportWriter` (`lib/domain/services/export_writer.dart`), selected conditionally by `export_writer_factory.dart` (`IoExportWriter` on `dart.library.io`, `WebExportWriter` on `dart.library.js_interop`, stub fallback), enabling test injection via `exportWriterProvider` and clean web/VM builds. |
| **Accessibility & Responsiveness** | Light (`#F6F7F6` bg / `#FFFFFF` surface) and Dark (`#121212` bg / `#1E1E1E` surface / `#2A2A2A` elevated) themes with `#4CAE4F` primary; `>= 48 dp` tap targets; tooltips/semantic labels on icon controls; `MediaQuery.disableAnimationsOf(context)` reduced-motion support; `MediaQuery.viewInsetsOf(context)` keyboard-safe forms; tested across `320`, `390`, and `430 dp` widths and `1.0x`, `1.3x`, `1.6x` text scales. |

---

## 3. Implemented Screens & Routes

All routes are configured in `lib/app/router.dart` using `GoRouter` with `RouterRefreshNotifier` and an onboarding redirect guard (`GoRouter.redirect`):

- **Pre-Shell Routes**: `/` & `/splash` (`SplashView`), `/onboarding` (`OnboardingView`)
- **Bottom Navigation Shell (`StatefulShellRoute.indexedStack`)**:
  - `/dashboard` (`DashboardView` — Home)
  - `/transactions` (`TransactionsView` — Transactions)
  - `/friends` (`FriendsView` — Friends)
  - `/settings` (`SettingsView` — Settings)
- **Full-Screen Sub-Routes**:
  - `/transactions/new` (`?friendId=...` -> `AddTransactionView`)
  - `/transactions/edit/:id` (`AddTransactionView`)
  - `/transactions/detail/:id` & `/transactions/:id` (`TransactionDetailView`)
  - `/friends/new` (`AddFriendView`)
  - `/friends/edit/:id` (`AddFriendView`)
  - `/friends/detail/:id` (`FriendDetailView`)
  - `/settings/profile` (`ProfileSettingsView`)
  - `/help` (`HelpView`)

---

## 4. Document Index

| Document | Contents |
|---|---|
| [**01-phase-by-phase-procedure.md**](01-phase-by-phase-procedure.md) | Step-by-step execution procedure across Baseline Prep and Phases 1 through 6, with exact commit hashes, modified modules, and architectural notes. |
| [**02-bug-fixes-and-design-alignment.md**](02-bug-fixes-and-design-alignment.md) | Detailed root-cause and resolution record for defects **B1–B10**, regression test mapping, and screen-by-screen mapping against the reference `designs/` folders. |
| [**03-git-workflow-and-verification.md**](03-git-workflow-and-verification.md) | Feature/phase branching, squash-merge workflow, canonical verification commands & observed test results, release smoke build, and CI/CD Android APK pipeline. |
| [**Project Docs Index**](../docs/index.md) | Existing technical architecture, feature, design token, and CI/CD documentation under `docs/`. |
