import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/data/services/data_export_service.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';
import 'package:bookkeeping_app/features/settings/profile_settings_view.dart';
import 'package:bookkeeping_app/features/settings/settings_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class _FakeExportWriter implements ExportWriter {
  final bool shouldFail;
  final List<String> exportedFiles = [];
  final List<String> exportedContents = [];
  String? lastContent;
  String? lastMimeType;

  _FakeExportWriter({this.shouldFail = false});

  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    if (shouldFail) {
      throw const StorageFailure('Disk full');
    }
    exportedFiles.add(fileName);
    exportedContents.add(content);
    lastContent = content;
    lastMimeType = mimeType;
    return ExportResult(
      success: true,
      filePath: '/tmp/$fileName',
      message: 'Exported',
    );
  }
}

class _FakeImportReader implements ImportReader {
  final List<ImportedFilePayload> savedFiles;
  final Map<String, ImportedFilePayload> pathFiles;

  _FakeImportReader({this.savedFiles = const [], this.pathFiles = const {}});

  @override
  Future<List<ImportedFilePayload>> listSavedExportFiles({
    required List<String> allowedExtensions,
  }) async {
    final normalized = allowedExtensions
        .map((e) => e.trim().toLowerCase().replaceFirst('.', ''))
        .toSet();
    return savedFiles.where((f) {
      final dot = f.fileName.lastIndexOf('.');
      if (dot < 0) return false;
      return normalized.contains(f.fileName.substring(dot + 1).toLowerCase());
    }).toList();
  }

  @override
  Future<List<ImportedFilePayload>?> pickImportFiles({
    required List<String> allowedExtensions,
    bool allowMultiple = true,
  }) async {
    final list = await listSavedExportFiles(
      allowedExtensions: allowedExtensions,
    );
    if (list.isEmpty) return null;
    return allowMultiple ? list : [list.first];
  }

  @override
  Future<List<ImportedFilePayload>> readFilesFromPaths(
    List<String> paths,
  ) async {
    final results = <ImportedFilePayload>[];
    for (final p in paths) {
      final match = pathFiles[p];
      if (match == null) {
        throw ValidationFailure('File not found: $p');
      }
      results.add(match);
    }
    return results;
  }
}

void main() {
  testWidgets(
    'SettingsView updates profile name, theme, currency, date format, language, and guards unknown currency',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(
          hasCompletedOnboarding: true,
          userName: 'Alex',
          currencyCode: 'JPY', // Not in supportedCurrencies -> guarded!
          currencySymbol: '¥',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            home: const SettingsView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Guarded currency dropdown does not throw AssertionError
      expect(tester.takeException(), isNull);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Alex'), findsOneWidget);

      // Update Display Name
      await tester.tap(find.byKey(const Key('settings_user_name_tile')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('settings_user_name_input')),
        'Jordan',
      );
      await tester.tap(find.byKey(const Key('settings_user_name_save_button')));
      await tester.pumpAndSettle();
      expect((await fakePrefs.getPreferences()).userName, equals('Jordan'));
      expect(find.text('Display name updated'), findsOneWidget);

      // Toggle Dark Mode switch
      await tester.tap(find.byKey(const Key('settings_dark_mode_switch')));
      await tester.pumpAndSettle();
      expect(
        (await fakePrefs.getPreferences()).themePreference,
        equals(AppThemePreference.dark),
      );

      // Change Appearance Theme via dropdown
      await tester.tap(find.byKey(const Key('settings_theme_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Light').last);
      await tester.pumpAndSettle();
      expect(
        (await fakePrefs.getPreferences()).themePreference,
        equals(AppThemePreference.light),
      );

      // Change Currency
      await tester.tap(find.byKey(const Key('settings_currency_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('EUR (€)').last);
      await tester.pumpAndSettle();
      final afterCurrency = await fakePrefs.getPreferences();
      expect(afterCurrency.currencyCode, equals('EUR'));
      expect(afterCurrency.currencySymbol, equals('€'));

      // Change Date Format
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_date_format_dropdown')),
        200,
      );
      await tester.tap(find.byKey(const Key('settings_date_format_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('yyyy-MM-dd').last);
      await tester.pumpAndSettle();
      expect(
        (await fakePrefs.getPreferences()).dateFormatPreference,
        equals(AppDateFormatPreference.iso),
      );

      // Language dropdown displays English
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_language_dropdown')),
        200,
      );
      expect(find.text('English'), findsOneWidget);
    },
  );

  testWidgets(
    'SettingsView exports CSV and JSON with confirmation and handles export failure',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true),
      );
      final writer = _FakeExportWriter();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(writer),
          ],
          child: const MaterialApp(home: SettingsView()),
        ),
      );
      await tester.pumpAndSettle();

      // Export CSV
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_export_csv_tile')),
        200,
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_export_csv_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_export_csv_tile')));
      await tester.pumpAndSettle();
      expect(find.text('Export Transactions (CSV)?'), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Export'));
      await tester.pumpAndSettle();
      expect(writer.exportedFiles, hasLength(1));
      expect(writer.lastMimeType, equals('text/csv'));
      expect(writer.lastContent, contains('Dinner at Italian Bistro'));
      expect(find.text(AppStrings.exportSuccess), findsOneWidget);

      // Export JSON
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_export_json_tile')),
        200,
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_export_json_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_export_json_tile')));
      await tester.pumpAndSettle();
      expect(find.text('Export Full Backup (JSON)?'), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Export'));
      await tester.pumpAndSettle();
      expect(writer.exportedFiles, hasLength(2));
      expect(writer.lastMimeType, equals('application/json'));
      expect(writer.lastContent, contains('"schemaVersion": 1'));
      expect(writer.lastContent, contains('Alice Johnson'));
    },
  );

  testWidgets('SettingsView shows failure snackbar when export fails', (
    tester,
  ) async {
    final friendsRepo = InMemoryFriendsRepository(initial: SampleData.friends);
    final txRepo = InMemoryTransactionsRepository(
      initial: SampleData.transactions,
    );
    final fakePrefs = FakePreferencesRepository(
      const UserPreferences(hasCompletedOnboarding: true),
    );
    final failingWriter = _FakeExportWriter(shouldFail: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          exportWriterProvider.overrideWithValue(failingWriter),
        ],
        child: const MaterialApp(home: SettingsView()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_export_csv_tile')),
      200,
    );
    await tester.ensureVisible(
      find.byKey(const Key('settings_export_csv_tile')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_export_csv_tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Export'));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.exportFailure), findsOneWidget);
  });

  testWidgets(
    'SettingsView supports About, Help, Replay Onboarding, Reset All Data redirect, and 320dp dark layout',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true, userName: 'Taylor'),
      );

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, _) => const SettingsView()),
          GoRoute(
            path: '/help',
            builder: (_, _) => const Scaffold(body: Text('Help Destination')),
          ),
          GoRoute(
            path: '/onboarding',
            builder: (_, _) =>
                const Scaffold(body: Text('Onboarding Destination')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              // Listen to onboarding reset to navigate like routerProvider
              ref.listen(preferencesStateProvider, (prev, next) {
                if ((prev?.hasCompletedOnboarding ?? false) &&
                    !next.hasCompletedOnboarding) {
                  router.go('/onboarding');
                }
              });
              return MaterialApp.router(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: ThemeMode.dark,
                routerConfig: router,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // About dialog
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_about_tile')),
        200,
      );
      await tester.tap(find.byKey(const Key('settings_about_tile')));
      await tester.pumpAndSettle();
      expect(find.text('Version ${AppStrings.appVersion}'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Help navigation
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_help_tile')),
        200,
      );
      await tester.tap(find.byKey(const Key('settings_help_tile')));
      await tester.pumpAndSettle();
      expect(find.text('Help Destination'), findsOneWidget);

      router.go('/settings');
      await tester.pumpAndSettle();

      // Replay Onboarding navigation
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_replay_onboarding_tile')),
        200,
      );
      await tester.tap(
        find.byKey(const Key('settings_replay_onboarding_tile')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Onboarding Destination'), findsOneWidget);

      router.go('/settings');
      await tester.pumpAndSettle();

      // Reset All Data -> confirm clears data and navigates to /onboarding
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_reset_all_tile')),
        200,
      );
      await tester.tap(find.byKey(const Key('settings_reset_all_tile')));
      await tester.pumpAndSettle();
      expect(find.text('Reset All Data?'), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Reset Everything'));
      await tester.pumpAndSettle();

      expect(await friendsRepo.getFriends(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        (await fakePrefs.getPreferences()).hasCompletedOnboarding,
        isFalse,
      );
      expect(find.text('Onboarding Destination'), findsOneWidget);
    },
  );

  testWidgets(
    'SettingsView opens User Profile screen and saves email, phone, and multiple bank accounts',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true, userName: 'Alex'),
      );

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, _) => const SettingsView()),
          GoRoute(
            path: '/settings/profile',
            builder: (_, _) => const ProfileSettingsView(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settings_profile_tile')));
      await tester.pumpAndSettle();
      expect(find.text('User Profile'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('profile_name_field')),
        'Alex Mercer',
      );
      await tester.enterText(
        find.byKey(const Key('profile_email_field')),
        'alex.mercer@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('profile_phone_field')),
        '+1 555-2200',
      );

      await tester.ensureVisible(
        find.byKey(const Key('add_bank_account_button')),
      );
      await tester.tap(find.byKey(const Key('add_bank_account_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('bank_name_field_0')),
        'Chase',
      );
      await tester.enterText(
        find.byKey(const Key('account_number_field_0')),
        '987654321',
      );

      await tester.ensureVisible(find.byKey(const Key('profile_save_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile_save_button')));
      await tester.pumpAndSettle();

      final saved = await fakePrefs.getPreferences();
      expect(saved.userName, equals('Alex Mercer'));
      expect(saved.userEmail, equals('alex.mercer@example.com'));
      expect(saved.userPhone, equals('+1 555-2200'));
      expect(saved.userBankAccounts, hasLength(1));
      expect(saved.userBankAccounts.first.bankName, equals('Chase'));
      expect(saved.userBankAccounts.first.accountNumber, equals('987654321'));
    },
  );

  testWidgets(
    'SettingsView exports separate per-individual CSVs with confirmation and previews/copies/saves tabulated Markdown',
    (tester) async {
      String? copiedClipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedClipboard =
                  (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true),
      );
      final writer = _FakeExportWriter();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(writer),
          ],
          child: const MaterialApp(home: SettingsView()),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Export Per-Individual CSVs
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_export_individual_csv_tile')),
        200,
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_export_individual_csv_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('settings_export_individual_csv_tile')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Export Per-Individual CSVs?'), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Export'));
      await tester.pumpAndSettle();
      expect(writer.exportedFiles, hasLength(3));
      expect(writer.lastMimeType, equals('text/csv'));
      expect(writer.exportedContents[0], contains('FRIEND,f1,'));
      expect(writer.exportedContents[1], contains('FRIEND,f2,'));
      expect(writer.exportedContents[2], contains('FRIEND,f3,'));
      expect(find.text('Exported 3 individual CSV files!'), findsOneWidget);

      // Dismiss SnackBar before testing Markdown preview
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 2. Export Ledger (Markdown) -> ExportPreviewDialog -> Copy Text + Save File
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_export_markdown_tile')),
        200,
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_export_markdown_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_export_markdown_tile')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('export_preview_text')), findsOneWidget);
      final previewText = tester.widget<SelectableText>(
        find.byKey(const Key('export_preview_text')),
      );
      expect(previewText.data, contains('# BookKeeping Export'));
      expect(previewText.data, contains('## Friends'));
      expect(previewText.data, contains('## Transactions'));
      expect(previewText.data, contains('Alice Johnson'));
      expect(previewText.data, contains('Dinner at Italian Bistro'));

      // Copy Text
      await tester.tap(find.byKey(const Key('export_preview_copy_button')));
      await tester.pumpAndSettle();
      expect(copiedClipboard, equals(previewText.data));
      expect(find.text('Copied to clipboard'), findsOneWidget);

      // Save File (.md)
      await tester.tap(find.byKey(const Key('export_preview_save_button')));
      await tester.pumpAndSettle();
      expect(writer.exportedFiles, hasLength(4));
      expect(writer.lastMimeType, equals('text/markdown'));
      expect(writer.exportedFiles.last, endsWith('.md'));
      expect(
        find.byKey(const Key('export_preview_status_banner')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('export_preview_close_button')));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'SettingsView Import Data dialog merges JSON, Markdown, multi-part CSV, and saved/path files without discarding pre-existing records and shows errors on invalid input',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: [SampleData.friendAlice],
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: [SampleData.tx1Credit],
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true),
      );
      final writer = _FakeExportWriter();
      final exportSvc = DataExportService(writer);

      final clara = Friend(
        id: 'f_clara',
        name: 'Clara Oswald',
        createdAt: DateTime.utc(2026, 2, 1),
      );
      final txClara = Transaction(
        id: 'tx_clara_1',
        friendId: 'f_clara',
        description: 'Tea',
        amountMinor: 850,
        direction: TransactionDirection.owedToUser,
        date: DateTime.utc(2026, 5, 1),
        createdAt: DateTime.utc(2026, 5, 1),
      );
      final dave = Friend(
        id: 'f_dave',
        name: 'Dave Lister',
        createdAt: DateTime.utc(2026, 2, 2),
      );
      final txDave = Transaction(
        id: 'tx_dave_1',
        friendId: 'f_dave',
        description: 'Curry',
        amountMinor: 1400,
        direction: TransactionDirection.owes,
        date: DateTime.utc(2026, 5, 2),
        createdAt: DateTime.utc(2026, 5, 2),
      );
      final eve = Friend(
        id: 'f_eve',
        name: 'Eve Polastri',
        createdAt: DateTime.utc(2026, 2, 3),
      );
      final txEve = Transaction(
        id: 'tx_eve_1',
        friendId: 'f_eve',
        description: 'Train',
        amountMinor: 3200,
        direction: TransactionDirection.owedToUser,
        date: DateTime.utc(2026, 5, 3),
        createdAt: DateTime.utc(2026, 5, 3),
      );
      final frank = Friend(
        id: 'f_frank',
        name: 'Frank Castle',
        createdAt: DateTime.utc(2026, 2, 4),
      );
      final txFrank = Transaction(
        id: 'tx_frank_1',
        friendId: 'f_frank',
        description: 'Coffee',
        amountMinor: 500,
        direction: TransactionDirection.owes,
        date: DateTime.utc(2026, 5, 4),
        createdAt: DateTime.utc(2026, 5, 4),
      );

      final jsonPayload = exportSvc.generateFriendBackupJson(
        friend: clara,
        transactions: [txClara],
      );
      final mdPayload = exportSvc.generateTabulatedMarkdown(
        friends: [dave],
        transactions: [txDave],
      );
      final multiCsv = exportSvc.generatePerIndividualCsvs(
        friends: [eve, frank],
        transactions: [txEve, txFrank],
      );

      final savedGrace = Friend(
        id: 'f_grace',
        name: 'Grace Hopper',
        createdAt: DateTime.utc(2026, 2, 5),
      );
      final savedGraceJson = exportSvc.generateFriendBackupJson(
        friend: savedGrace,
        transactions: const [],
      );
      final pathHenry = Friend(
        id: 'f_henry',
        name: 'Henry Jones',
        createdAt: DateTime.utc(2026, 2, 6),
      );
      final pathHenryMd = exportSvc.generateTabulatedMarkdown(
        friends: [pathHenry],
        transactions: const [],
      );

      final fakeReader = _FakeImportReader(
        savedFiles: [
          ImportedFilePayload(fileName: 'grace.json', content: savedGraceJson),
        ],
        pathFiles: {
          '/tmp/henry.md': ImportedFilePayload(
            fileName: 'henry.md',
            content: pathHenryMd,
          ),
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(writer),
            importReaderProvider.overrideWithValue(fakeReader),
          ],
          child: const MaterialApp(home: SettingsView()),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> openImportDialog() async {
        await tester.scrollUntilVisible(
          find.byKey(const Key('settings_import_data_tile')),
          200,
        );
        await tester.ensureVisible(
          find.byKey(const Key('settings_import_data_tile')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings_import_data_tile')));
        await tester.pumpAndSettle();
      }

      // 1. Submit button disabled when empty, malformed input shows inline error without mutating
      await openImportDialog();
      final submitBtnEmpty = tester.widget<ElevatedButton>(
        find.descendant(
          of: find.byKey(const Key('import_submit_button')),
          matching: find.byType(ElevatedButton),
        ),
      );
      expect(submitBtnEmpty.onPressed, isNull);

      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        '{malformed json',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import_error_banner')), findsOneWidget);
      expect(await friendsRepo.getFriends(), hasLength(1));
      expect(await txRepo.getTransactions(null), hasLength(1));

      // 2. Import JSON -> merges Clara while preserving Alice
      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        jsonPayload,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(find.text('Imported 1 friend and 1 transaction.'), findsOneWidget);
      expect(await friendsRepo.getFriends(), hasLength(2));
      expect(await txRepo.getTransactions(null), hasLength(2));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 3. Import Tabulated Markdown -> merges Dave
      await openImportDialog();
      await tester.tap(find.byKey(const Key('import_format_markdown')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        mdPayload,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(await friendsRepo.getFriends(), hasLength(3));
      expect(await txRepo.getTransactions(null), hasLength(3));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 4. Import Multi-Part CSV (stage part 1 + leave part 2 in active field) -> merges Eve & Frank
      await openImportDialog();
      await tester.tap(find.byKey(const Key('import_format_csv')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        multiCsv[0].content,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('import_add_csv_part_button')),
      );
      await tester.tap(find.byKey(const Key('import_add_csv_part_button')));
      await tester.pumpAndSettle();
      expect(find.text('Staged CSV Parts (1)'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        multiCsv[1].content,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Imported 2 friends and 2 transactions.'),
        findsOneWidget,
      );
      expect(await friendsRepo.getFriends(), hasLength(5));
      expect(await txRepo.getTransactions(null), hasLength(5));

      // 5. Load Files mode via overridden ImportReader (saved export + file path)
      await openImportDialog();
      await tester.tap(find.byKey(const Key('import_mode_files_button')));
      await tester.pumpAndSettle();
      expect(find.text('grace.json'), findsOneWidget);
      await tester.tap(find.byKey(const Key('import_saved_file_0')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(await friendsRepo.getFriendById('f_grace'), isNotNull);

      await openImportDialog();
      await tester.tap(find.byKey(const Key('import_mode_files_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('import_file_path_field')),
        '/tmp/henry.md',
      );
      await tester.ensureVisible(
        find.byKey(const Key('import_load_path_button')),
      );
      await tester.tap(find.byKey(const Key('import_load_path_button')));
      await tester.pumpAndSettle();
      expect(find.text('Loaded Files (1)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(await friendsRepo.getFriendById('f_henry'), isNotNull);
      expect(await friendsRepo.getFriendById('f1'), isNotNull);
      expect(await txRepo.getTransactionById('tx1'), isNotNull);
    },
  );

  testWidgets(
    'SettingsView export snackbar and preview banner expose Open and Show in Folder links and handle open failures',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();
      final fakeWriter = _FakeExportWriter();
      final fakeOpener = _FakeExportOpener();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(fakeWriter),
            exportOpenerProvider.overrideWithValue(fakeOpener),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: SettingsView(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Export CSV -> confirm -> notification shows Open & Show in Folder
      final csvTile = find.byKey(const Key('settings_export_csv_tile'));
      await tester.scrollUntilVisible(csvTile, 250);
      await tester.ensureVisible(csvTile);
      await tester.pumpAndSettle();
      await tester.tap(csvTile);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Export'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.exportSuccess), findsOneWidget);
      expect(find.byKey(const Key('export_notif_open_button')), findsOneWidget);
      expect(
        find.byKey(const Key('export_notif_show_folder_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('export_notif_open_button')));
      await tester.pumpAndSettle();
      expect(fakeOpener.openedPaths.last, contains('.csv'));
      expect(fakeOpener.openedMimeTypes.last, equals('text/csv'));

      await tester.tap(
        find.byKey(const Key('export_notif_show_folder_button')),
      );
      await tester.pumpAndSettle();
      expect(fakeOpener.shownFolderPaths.last, contains('.csv'));

      // 2. Per-individual CSV -> confirm -> Open First label & error snackbar when opener fails
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      fakeOpener.nextOpenResult = const OpenResult(
        success: false,
        message: 'No CSV viewer installed',
      );
      final perCsvTile = find.byKey(
        const Key('settings_export_individual_csv_tile'),
      );
      await tester.scrollUntilVisible(perCsvTile, 250);
      await tester.ensureVisible(perCsvTile);
      await tester.pumpAndSettle();
      await tester.tap(perCsvTile);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Export'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.openFirstFileAction), findsOneWidget);
      await tester.tap(find.byKey(const Key('export_notif_open_button')));
      await tester.pumpAndSettle();
      expect(find.text('No CSV viewer installed'), findsOneWidget);

      // 3. Markdown preview save -> inline _StatusBanner has Open & Show in Folder buttons
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      fakeOpener.nextOpenResult = const OpenResult(
        success: true,
        message: 'Opened file',
      );
      final mdTile = find.byKey(const Key('settings_export_markdown_tile'));
      await tester.scrollUntilVisible(mdTile, 250);
      await tester.ensureVisible(mdTile);
      await tester.pumpAndSettle();
      await tester.tap(mdTile);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('export_preview_save_button')),
      );
      await tester.tap(find.byKey(const Key('export_preview_save_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('export_banner_open_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('export_banner_show_folder_button')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('export_banner_open_button')),
      );
      await tester.tap(find.byKey(const Key('export_banner_open_button')));
      await tester.pumpAndSettle();
      expect(fakeOpener.openedPaths.last, contains('.md'));
      expect(fakeOpener.openedMimeTypes.last, equals('text/markdown'));

      await tester.ensureVisible(
        find.byKey(const Key('export_banner_show_folder_button')),
      );
      await tester.tap(
        find.byKey(const Key('export_banner_show_folder_button')),
      );
      await tester.pumpAndSettle();
      expect(fakeOpener.shownFolderPaths.last, contains('.md'));
      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeExportOpener implements ExportOpener {
  OpenResult nextOpenResult = const OpenResult(
    success: true,
    message: 'Opened',
  );
  final List<String> openedPaths = [];
  final List<String?> openedMimeTypes = [];
  final List<String> shownFolderPaths = [];

  @override
  bool get isSupported => true;

  @override
  Future<OpenResult> openDocument(String filePath, {String? mimeType}) async {
    openedPaths.add(filePath);
    openedMimeTypes.add(mimeType);
    return nextOpenResult;
  }

  @override
  Future<OpenResult> showInFolder(String filePath) async {
    shownFolderPaths.add(filePath);
    return const OpenResult(success: true, message: 'Opened folder');
  }
}
