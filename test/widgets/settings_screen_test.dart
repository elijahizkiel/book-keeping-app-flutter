import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/features/settings/profile_settings_view.dart';
import 'package:bookkeeping_app/features/settings/settings_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class _FakeExportWriter implements ExportWriter {
  final bool shouldFail;
  final List<String> exportedFiles = [];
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
    lastContent = content;
    lastMimeType = mimeType;
    return ExportResult(
      success: true,
      filePath: '/tmp/$fileName',
      message: 'Exported',
    );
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
}
