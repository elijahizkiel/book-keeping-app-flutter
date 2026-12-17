# Git Workflow, Verification Matrix & Release Pipeline

This document details the feature/phase Git branching model, commit history, canonical verification commands with observed results, and the CI/CD Android APK release workflow.

---

## 1. Feature / Phase Git Branching & Squash Workflow

The MVP completion followed a strict branch-per-phase workflow off `development`:

1. **Baseline Hygiene (`.git/info/exclude`)**:
   - Local editor/agent files (`.claude/`, `.gemini/`, `.github/copilot-instructions.md`, `.github/skills/`, `.opencode/`, `.pi/`, `.vscode/`, `CLAUDE.md`, `GEMINI.md`, `opencode.json`, `.gortex/`) were excluded via `.git/info/exclude` without modifying `.gitignore`.
   - Broken pre-existing staged changes on `development` (`b121fc3`) were discarded prior to Phase 1 branching and cleanly re-implemented in Phase 1.
2. **Phase Branches & Per-Step Commits**:
   - Each phase branched cleanly from `development` (`phase-N/<slug>`), with incremental conventional commits (`fix(...)`, `feat(...)`, `test(...)`, `docs(...)`) for logical implementation steps.
3. **Phase Verification & Squash-Merge to `development`**:
   - After passing format, analysis, and test gates on `phase-N/<slug>`, each phase branch was squash-merged into `development`.
4. **Release Sync to `master` & GitHub Push**:
   - After Phase 6 documentation and final gates pass, `phase-6/implementation-docs-release` is squash-merged into `development`, `development` is merged cleanly into `master`, and both `development` and `master` are pushed to `origin` (`https://github.com/elijahizkiel/book-keeping-app-flutter.git`).

### Squash Commit History on `development`

| Phase | Branch | Squash Commit | Message | Scope Summary |
|---|---|---|---|---|
| **Baseline** | `development` | `b121fc3` | `feat(ci): update workflow to trigger on pull requests and add APK verification steps` | Clean starting point on `origin/development` |
| **Phase 1** | `phase-1/foundation-data-fixes` | `9e3e145` | `feat(phase-1): complete foundation bug fixes, data layer hardening, and export service` | 32 files (`+2692 / -181`): B1/B2/B3/B9/B10 fixes, `ExportWriter` & `DataExportService`, unit/repo/provider tests |
| **Phase 2** | `phase-2/design-system-onboarding` | `7ec94a6` | `feat(phase-2): implement design system tokens, shared widgets, adaptive splash, and 3-step onboarding` | 18 files (`+2770 / -341`): `AppColors`, `AppTheme`, shared widgets, `SplashView`, 3-step `OnboardingView`, widget tests |
| **Phase 3** | `phase-3/dashboard-transactions` | `5edf2df` | `feat(phase-3): align dashboard and transactions screens with designs and fix B1/B4/B5/B6` | 10 files (`+3544 / -785`): `DashboardView`, `TransactionsView`, `AddTransactionView`, `TransactionDetailView`, widget tests |
| **Phase 4** | `phase-4/friends-settings-help` | `e6a14f9` | `feat(phase-4): upgrade friends, settings, and help screens with B7/B8 fixes and router wiring` | 11 files (`+3786 / -744`): `FriendsView`, `AddFriendView`, `FriendDetailView`, `SettingsView`, `HelpView`, `router.dart`, widget tests |
| **Phase 5** | `phase-5/e2e-a11y-verification` | `99ace7f` | `test(phase-5): add E2E integration tests, responsive/a11y suite, and CI integration_test check` | 6 files (`+1816 / -1`): `integration_test/` 9 E2E journeys, 125 responsive/a11y tests, `pubspec.yaml`, `.github/workflows/release-apk.yml` |
| **Hardening** | `development` | `01e88ba` | `fix(hardening): resolve Gate 2 edge-case bugs with permanent regression tests` | 10 files (`+196 / -9`): `Money.parse` overflow guard, `Dismissible` delete failure handling, `FilterCriteria` partial date-bound clearing, `Persistent*Repository.clearAll` `remove()` guard + 4 regression tests |
| **Phase 6** | `phase-6/implementation-docs-release` | `055ea40` | `docs(phase-6): add implementation-docs and JS-safe Money.parse bound` | `implementation-docs/**`, `docs/index.md`, JS-safe 53-bit `Money.parse` bound |
| **Phase 7** | `phase-7/mvp-enhancements` | `dd70315` | `feat(phase-7): add balance toggles, inline friend, per-tx currency, dynamic category icons, bank accounts, and user profile` | Balance visibility toggles, inline distinct friend add, per-transaction currency & symbol, unified category icons, multi-bank accounts, `ProfileSettingsView`, unit/widget/a11y/E2E tests |
| **Phase 8** | `feat/export-import-bookkeep` | *(current squash on `development`)* | `feat(phase-8): add multi-format export/import, Book-keep folder, and open/show-in-folder links` | JSON/tabulated Markdown/per-individual CSV export & merge import, `Book-keep` export subfolder, native `ExportOpener`, snackbar/banner `Open` & `Show in Folder` links, unit/widget/E2E Journey 11 tests |

---

## 2. Canonical Verification Commands & Observed Results

Latest observed verification results (following Phase 8 changes):

| Gate | Canonical Command | Observed Result |
|---|---|---|
| **Formatting** | `dart format --output=none --set-exit-if-changed lib test integration_test` | Exited `0` — `Formatted 101 files (0 changed)` |
| **Static Analysis** | `flutter analyze` | Exited `0` — `No issues found!` |
| **Unit, Repo, Provider & Widget Suite** | `flutter test` | Exited `0` — `324` tests passed (`All tests passed!`), including `accessibility_responsive_test.dart`, `export_opener_test.dart`, `data_export_service_test.dart`, and `data_import_service_test.dart` |
| **Integration / E2E Suite** | `flutter test -d flutter-tester integration_test` | Exited `0` — `11` E2E journeys passed (`All tests passed!`), including simulated cold-restart persistence and multi-format export/import merge round-trip |
| **Release Smoke Build** | `flutter build web --release` | Exited `0` — `✓ Built build/web` (local environment has no Android SDK/Chrome; Android APK is built and signed in CI) |

---

## 3. CI/CD & Android Release Configuration

### Android Gradle Configuration (`android/app/build.gradle.kts`)
- `namespace = "com.bookkeeping.app.bookkeeping_app"`
- `applicationId = "com.bookkeeping.app.bookkeeping_app"`
- `compileOptions` / `kotlin`: Java 17 (`JavaVersion.VERSION_17`, `JvmTarget.JVM_17`)

### GitHub Actions Pipeline (`.github/workflows/release-apk.yml`)
Triggered on `push` to `master`, `pull_request` to `master`, and `workflow_dispatch`:

1. Sets up Java 17 (`temurin`) and Flutter (`stable`, cached).
2. Runs `flutter pub get`.
3. Enforces formatting: `dart format --output=none --set-exit-if-changed lib test integration_test`.
4. Runs `flutter analyze`.
5. Runs `flutter test`.
6. Runs `flutter test -d flutter-tester integration_test`.
7. Builds Android release APK: `flutter build apk --release`.
8. Verifies `build/app/outputs/flutter-apk/app-release.apk` (`test -f`, `unzip -t`, `apksigner verify --verbose`, `sha256sum`).
9. On non-PR events, tags `v1.0.${{ github.run_number }}` and publishes `build/app/outputs/flutter-apk/app-release.apk` to GitHub Releases via `softprops/action-gh-release@v2`.
