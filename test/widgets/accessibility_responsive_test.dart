import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/data_transfer_dialogs.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';
import 'package:bookkeeping_app/features/dashboard/dashboard_view.dart';
import 'package:bookkeeping_app/features/friends/add_friend_view.dart';
import 'package:bookkeeping_app/features/friends/friend_detail_view.dart';
import 'package:bookkeeping_app/features/friends/friends_view.dart';
import 'package:bookkeeping_app/features/help/help_view.dart';
import 'package:bookkeeping_app/features/onboarding/onboarding_view.dart';
import 'package:bookkeeping_app/features/settings/profile_settings_view.dart';
import 'package:bookkeeping_app/features/settings/settings_view.dart';
import 'package:bookkeeping_app/features/splash/splash_view.dart';
import 'package:bookkeeping_app/features/transactions/add_transaction_view.dart';
import 'package:bookkeeping_app/features/transactions/transaction_detail_view.dart';
import 'package:bookkeeping_app/features/transactions/transactions_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class _ViewportSpec {
  final String name;
  final Size size;

  const _ViewportSpec(this.name, this.size);
}

class _ScreenCase {
  final String name;
  final Widget Function() builder;
  final bool isSplash;
  final bool emptyData;

  const _ScreenCase({
    required this.name,
    required this.builder,
    this.isSplash = false,
    this.emptyData = false,
  });
}

void main() {
  const viewports = [
    _ViewportSpec('compact_320', Size(320, 640)),
    _ViewportSpec('standard_390', Size(390, 844)),
    _ViewportSpec('large_430', Size(430, 932)),
  ];

  const textScales = [1.0, 1.3, 1.6];

  final screenCases = [
    _ScreenCase(
      name: 'SplashView',
      builder: () => const SplashView(),
      isSplash: true,
    ),
    _ScreenCase(name: 'OnboardingView', builder: () => const OnboardingView()),
    _ScreenCase(name: 'DashboardView', builder: () => const DashboardView()),
    _ScreenCase(
      name: 'TransactionsView',
      builder: () => const TransactionsView(),
    ),
    _ScreenCase(
      name: 'AddTransactionView',
      builder: () => const AddTransactionView(),
    ),
    _ScreenCase(
      name: 'AddTransactionView_emptyFriends',
      builder: () => const AddTransactionView(),
      emptyData: true,
    ),
    _ScreenCase(
      name: 'TransactionDetailView',
      builder: () => const TransactionDetailView(transactionId: 'tx1'),
    ),
    _ScreenCase(name: 'FriendsView', builder: () => const FriendsView()),
    _ScreenCase(name: 'AddFriendView', builder: () => const AddFriendView()),
    _ScreenCase(
      name: 'FriendDetailView',
      builder: () => const FriendDetailView(friendId: 'f1'),
    ),
    _ScreenCase(name: 'SettingsView', builder: () => const SettingsView()),
    _ScreenCase(
      name: 'ProfileSettingsView',
      builder: () => const ProfileSettingsView(),
    ),
    _ScreenCase(name: 'HelpView', builder: () => const HelpView()),
  ];

  Future<void> pumpScreen(
    WidgetTester tester, {
    required _ScreenCase screenCase,
    required Size size,
    required double textScale,
    required ThemeMode themeMode,
    bool disableAnimations = false,
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final friendsRepo = InMemoryFriendsRepository(
      initial: screenCase.emptyData ? const <Friend>[] : SampleData.friends,
    );
    final txRepo = InMemoryTransactionsRepository(
      initial: screenCase.emptyData
          ? const <Transaction>[]
          : SampleData.transactions,
    );
    final fakePrefs = FakePreferencesRepository(
      const UserPreferences(
        hasCompletedOnboarding: true,
        userName: 'Alex Morgan',
        currencyCode: 'USD',
        currencySymbol: '\$',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          preferencesRepositoryProvider.overrideWithValue(fakePrefs),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          builder: (context, child) {
            final base = MediaQuery.of(context);
            return MediaQuery(
              data: base.copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: disableAnimations,
                viewInsets: viewInsets,
              ),
              child: child!,
            );
          },
          home: screenCase.builder(),
        ),
      ),
    );

    if (screenCase.isSplash) {
      // Allow SplashView's 300ms redirect timer and animation to settle cleanly.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    } else {
      await tester.pumpAndSettle();
    }
  }

  void assertNoExceptionsAndTapTargets(
    WidgetTester tester,
    String contextLabel,
  ) {
    final exception = tester.takeException();
    expect(
      exception,
      isNull,
      reason: 'Unexpected exception/overflow in $contextLabel: $exception',
    );

    // Every IconButton must have a non-empty tooltip or semantic label.
    for (final element in find.byType(IconButton).evaluate()) {
      final widget = element.widget as IconButton;
      final hasTooltip =
          widget.tooltip != null && widget.tooltip!.trim().isNotEmpty;
      final hasSemantic =
          element
              .findAncestorWidgetOfExactType<Semantics>()
              ?.properties
              .label !=
          null;
      expect(
        hasTooltip || hasSemantic,
        isTrue,
        reason: 'IconButton in $contextLabel missing tooltip/semantics',
      );
      final size = tester.getSize(find.byWidget(widget));
      expect(
        size.width >= 48 && size.height >= 48,
        isTrue,
        reason: 'IconButton in $contextLabel smaller than 48dp: $size',
      );
    }

    // Every FloatingActionButton must have a tooltip and >= 48dp size.
    for (final element in find.byType(FloatingActionButton).evaluate()) {
      final widget = element.widget as FloatingActionButton;
      expect(
        widget.tooltip != null && widget.tooltip!.trim().isNotEmpty,
        isTrue,
        reason: 'FloatingActionButton in $contextLabel missing tooltip',
      );
      final size = tester.getSize(find.byWidget(widget));
      expect(
        size.width >= 48 && size.height >= 48,
        isTrue,
        reason: 'FAB in $contextLabel smaller than 48dp: $size',
      );
    }

    // Primary AppButton controls must meet 48dp minimum height.
    for (final element in find.byType(AppButton).evaluate()) {
      final size = tester.getSize(find.byWidget(element.widget));
      expect(
        size.height >= 48,
        isTrue,
        reason: 'AppButton in $contextLabel shorter than 48dp: $size',
      );
    }

    // Tappable AppCard items must meet 48dp minimum height.
    for (final element in find.byType(AppCard).evaluate()) {
      final widget = element.widget as AppCard;
      if (widget.onTap != null) {
        final size = tester.getSize(find.byWidget(widget));
        expect(
          size.height >= 48,
          isTrue,
          reason: 'Tappable AppCard in $contextLabel shorter than 48dp: $size',
        );
      }
    }
  }

  group('Responsive Viewports (320 / 390 / 430 dp) & Light/Dark Themes', () {
    for (final screenCase in screenCases) {
      for (final viewport in viewports) {
        for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
          testWidgets(
            '${screenCase.name} renders cleanly at ${viewport.name} in ${themeMode.name}',
            (tester) async {
              await pumpScreen(
                tester,
                screenCase: screenCase,
                size: viewport.size,
                textScale: 1.0,
                themeMode: themeMode,
              );
              assertNoExceptionsAndTapTargets(
                tester,
                '${screenCase.name} @ ${viewport.name} (${themeMode.name})',
              );
            },
          );
        }
      }
    }
  });

  group('Text Scale Factors (1.0 / 1.3 / 1.6) & Compact Width', () {
    for (final screenCase in screenCases) {
      for (final scale in textScales) {
        testWidgets(
          '${screenCase.name} renders cleanly at textScale=$scale on 320x640',
          (tester) async {
            await pumpScreen(
              tester,
              screenCase: screenCase,
              size: const Size(320, 640),
              textScale: scale,
              themeMode: ThemeMode.dark,
            );
            assertNoExceptionsAndTapTargets(
              tester,
              '${screenCase.name} @ textScale=$scale',
            );
          },
        );
      }
    }
  });

  group('Reduced Motion, Keyboard Insets & Multi-Step/Mode Views', () {
    for (final screenCase in screenCases) {
      testWidgets(
        '${screenCase.name} respects disableAnimations=true without errors',
        (tester) async {
          await pumpScreen(
            tester,
            screenCase: screenCase,
            size: const Size(390, 844),
            textScale: 1.0,
            themeMode: ThemeMode.light,
            disableAnimations: true,
          );
          assertNoExceptionsAndTapTargets(
            tester,
            '${screenCase.name} (reduced motion)',
          );
        },
      );
    }

    testWidgets(
      'OnboardingView steps 1-3 render cleanly at 320x640, 1.6x text scale, reduced motion',
      (tester) async {
        await pumpScreen(
          tester,
          screenCase: screenCases[1],
          size: const Size(320, 640),
          textScale: 1.6,
          themeMode: ThemeMode.dark,
          disableAnimations: true,
        );
        expect(find.text('Track Debts & Credits Easily'), findsOneWidget);
        expect(find.text(AppStrings.owedToYou), findsOneWidget);
        expect(find.text(AppStrings.youOwe), findsOneWidget);
        assertNoExceptionsAndTapTargets(tester, 'Onboarding step 1');

        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Your Privacy Comes First'), findsOneWidget);
        assertNoExceptionsAndTapTargets(tester, 'Onboarding step 2');

        await tester.tap(find.text('Acknowledge & Continue'));
        await tester.pumpAndSettle();
        expect(find.text("Let's Get Started!"), findsOneWidget);
        assertNoExceptionsAndTapTargets(tester, 'Onboarding step 3');
      },
    );

    testWidgets(
      'TransactionsView List, Grid, and Table modes render cleanly at 320x640 with 1.6x text scale',
      (tester) async {
        await pumpScreen(
          tester,
          screenCase: screenCases[3],
          size: const Size(320, 640),
          textScale: 1.6,
          themeMode: ThemeMode.dark,
        );
        assertNoExceptionsAndTapTargets(tester, 'TransactionsView List');

        await tester.tap(find.byKey(const Key('tx_view_mode_grid')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tx_grid_view')), findsOneWidget);
        assertNoExceptionsAndTapTargets(tester, 'TransactionsView Grid');

        await tester.tap(find.byKey(const Key('tx_view_mode_table')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tx_table_view')), findsOneWidget);
        assertNoExceptionsAndTapTargets(tester, 'TransactionsView Table');
      },
    );

    testWidgets(
      'Form views handle keyboard viewInsets at 320x640 without overflow',
      (tester) async {
        await pumpScreen(
          tester,
          screenCase: _ScreenCase(
            name: 'AddTransactionView',
            builder: () => const AddTransactionView(),
          ),
          size: const Size(320, 640),
          textScale: 1.3,
          themeMode: ThemeMode.light,
          viewInsets: const EdgeInsets.only(bottom: 240),
        );
        assertNoExceptionsAndTapTargets(
          tester,
          'AddTransactionView with keyboard insets',
        );

        await pumpScreen(
          tester,
          screenCase: _ScreenCase(
            name: 'AddFriendView',
            builder: () => const AddFriendView(),
          ),
          size: const Size(320, 640),
          textScale: 1.3,
          themeMode: ThemeMode.dark,
          viewInsets: const EdgeInsets.only(bottom: 240),
        );
        assertNoExceptionsAndTapTargets(
          tester,
          'AddFriendView with keyboard insets',
        );
      },
    );
  });

  group('Accessibility Semantics & Non-Color-Only Debt/Credit Labels', () {
    testWidgets(
      'DashboardView exposes explicit debt/credit text labels and semantics',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          await pumpScreen(
            tester,
            screenCase: _ScreenCase(
              name: 'DashboardView',
              builder: () => const DashboardView(),
            ),
            size: const Size(390, 844),
            textScale: 1.0,
            themeMode: ThemeMode.light,
          );

          expect(find.text(AppStrings.owedToYou), findsOneWidget);
          expect(find.text(AppStrings.youOwe), findsOneWidget);
          expect(find.text('You Are Owed Net'), findsOneWidget);

          final searchSemantics = tester.getSemantics(
            find.byKey(const Key('dashboard_search_button')),
          );
          expect(searchSemantics.tooltip, contains('Search Transactions'));
          final helpSemantics = tester.getSemantics(
            find.byKey(const Key('dashboard_help_button')),
          );
          expect(helpSemantics.tooltip, contains('Help & FAQs'));
          final fabSemantics = tester.getSemantics(
            find.byKey(const Key('dashboard_add_fab')),
          );
          expect(
            fabSemantics.tooltip.isNotEmpty || fabSemantics.label.isNotEmpty,
            isTrue,
          );
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'FriendsView, FriendDetailView, and TransactionDetailView expose explicit debt/credit text labels',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          await pumpScreen(
            tester,
            screenCase: _ScreenCase(
              name: 'FriendsView',
              builder: () => const FriendsView(),
            ),
            size: const Size(390, 844),
            textScale: 1.0,
            themeMode: ThemeMode.light,
          );
          expect(find.textContaining(AppStrings.owedToYou), findsWidgets);
          expect(find.textContaining(AppStrings.youOwe), findsWidgets);
          expect(find.text('Settled'), findsOneWidget);

          await pumpScreen(
            tester,
            screenCase: _ScreenCase(
              name: 'FriendDetailView',
              builder: () => const FriendDetailView(friendId: 'f1'),
            ),
            size: const Size(390, 844),
            textScale: 1.0,
            themeMode: ThemeMode.dark,
          );
          expect(find.text('Alice Johnson owes you'), findsOneWidget);
          expect(find.textContaining(AppStrings.owedToYou), findsWidgets);
          expect(find.textContaining(AppStrings.youOwe), findsWidgets);

          await pumpScreen(
            tester,
            screenCase: _ScreenCase(
              name: 'TransactionDetailView',
              builder: () => const TransactionDetailView(transactionId: 'tx1'),
            ),
            size: const Size(390, 844),
            textScale: 1.0,
            themeMode: ThemeMode.light,
          );
          expect(find.text('Alice Johnson owes you'), findsOneWidget);
          expect(
            tester
                .getSemantics(find.byKey(const Key('tx_detail_edit_icon')))
                .tooltip,
            contains('Edit Transaction'),
          );
          expect(
            find.bySemanticsLabel(RegExp('Edit Transaction')),
            findsWidgets,
          );
        } finally {
          semantics.dispose();
        }
      },
    );
  });

  group('Data Transfer Dialogs & Sheets (Responsive, Themes, 1.6x Text Scale, Keyboard Insets)', () {
    Future<void> pumpTransferHost(
      WidgetTester tester, {
      required Widget child,
      required Size size,
      required double textScale,
      required ThemeMode themeMode,
      EdgeInsets viewInsets = EdgeInsets.zero,
    }) async {
      tester.view.physicalSize = size;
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
        const UserPreferences(hasCompletedOnboarding: true),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            importReaderProvider.overrideWithValue(_FakeA11yImportReader()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            builder: (context, innerChild) {
              final base = MediaQuery.of(context);
              return MediaQuery(
                data: base.copyWith(
                  textScaler: TextScaler.linear(textScale),
                  viewInsets: viewInsets,
                ),
                child: innerChild!,
              );
            },
            home: Scaffold(body: child),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final viewport in viewports) {
      for (final themeMode in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'ExportPreviewDialog renders cleanly at ${viewport.name} (${themeMode.name})',
          (tester) async {
            await pumpTransferHost(
              tester,
              size: viewport.size,
              textScale: 1.0,
              themeMode: themeMode,
              child: ExportPreviewDialog(
                title: AppStrings.exportMarkdownTitle,
                subtitle: 'Tabulated Markdown tables',
                content: '| ID | Name |\n| --- | --- |\n| f1 | Alice Johnson |',
                saveButtonLabel: 'Save File (.md)',
                onSaveFile: () async => const ExportResult(
                  success: true,
                  filePath: '/tmp/ledger.md',
                  message: 'Exported',
                ),
              ),
            );
            assertNoExceptionsAndTapTargets(
              tester,
              'ExportPreviewDialog @ ${viewport.name} (${themeMode.name})',
            );
          },
        );

        testWidgets(
          'FriendExportSheet renders cleanly at ${viewport.name} (${themeMode.name})',
          (tester) async {
            await pumpTransferHost(
              tester,
              size: viewport.size,
              textScale: 1.0,
              themeMode: themeMode,
              child: FriendExportSheet(friend: SampleData.friendAlice),
            );
            assertNoExceptionsAndTapTargets(
              tester,
              'FriendExportSheet @ ${viewport.name} (${themeMode.name})',
            );
          },
        );

        testWidgets(
          'ImportDataDialog renders cleanly at ${viewport.name} (${themeMode.name})',
          (tester) async {
            await pumpTransferHost(
              tester,
              size: viewport.size,
              textScale: 1.0,
              themeMode: themeMode,
              child: const ImportDataDialog(),
            );
            assertNoExceptionsAndTapTargets(
              tester,
              'ImportDataDialog @ ${viewport.name} (${themeMode.name})',
            );
          },
        );
      }
    }

    testWidgets(
      'ExportPreviewDialog, FriendExportSheet, and ImportDataDialog handle 320x640, 1.6x text scale, 48dp targets, and keyboard viewInsets',
      (tester) async {
        // ExportPreviewDialog at 320x640, 1.6x text scale
        await pumpTransferHost(
          tester,
          size: const Size(320, 640),
          textScale: 1.6,
          themeMode: ThemeMode.dark,
          child: ExportPreviewDialog(
            title: AppStrings.exportMarkdownTitle,
            subtitle: 'Tabulated Markdown tables',
            content: '| ID | Name |\n| --- | --- |\n| f1 | Alice Johnson |',
            saveButtonLabel: 'Save File (.md)',
            onSaveFile: () async => const ExportResult(
              success: true,
              filePath: '/tmp/ledger.md',
              message: 'Exported',
            ),
          ),
        );
        assertNoExceptionsAndTapTargets(
          tester,
          'ExportPreviewDialog @ 320x640 1.6x',
        );

        // FriendExportSheet at 320x640, 1.6x text scale
        await pumpTransferHost(
          tester,
          size: const Size(320, 640),
          textScale: 1.6,
          themeMode: ThemeMode.light,
          child: FriendExportSheet(friend: SampleData.friendAlice),
        );
        assertNoExceptionsAndTapTargets(
          tester,
          'FriendExportSheet @ 320x640 1.6x',
        );
        for (final element in find.byType(ChoiceChip).evaluate()) {
          final size = tester.getSize(find.byWidget(element.widget));
          expect(size.height, greaterThanOrEqualTo(48));
        }

        // ImportDataDialog at 320x640, 1.6x text scale, with keyboard viewInsets open
        await pumpTransferHost(
          tester,
          size: const Size(320, 640),
          textScale: 1.6,
          themeMode: ThemeMode.dark,
          viewInsets: const EdgeInsets.only(bottom: 240),
          child: ImportDataDialog(targetFriend: SampleData.friendAlice),
        );
        assertNoExceptionsAndTapTargets(
          tester,
          'ImportDataDialog @ 320x640 1.6x with keyboard insets',
        );
        for (final element in find.byType(ChoiceChip).evaluate()) {
          final size = tester.getSize(find.byWidget(element.widget));
          expect(size.height, greaterThanOrEqualTo(48));
        }

        // Switch to Load Files mode at 320x640, 1.6x text scale
        await tester.ensureVisible(
          find.byKey(const Key('import_mode_files_button')),
        );
        await tester.tap(find.byKey(const Key('import_mode_files_button')));
        await tester.pumpAndSettle();
        assertNoExceptionsAndTapTargets(
          tester,
          'ImportDataDialog Load Files @ 320x640 1.6x',
        );
      },
    );
  });
}

class _FakeA11yImportReader implements ImportReader {
  @override
  Future<List<ImportedFilePayload>> listSavedExportFiles({
    required List<String> allowedExtensions,
  }) async {
    return const [
      ImportedFilePayload(
        fileName: 'bookkeeping_friend_alice_f1.csv',
        content: 'RecordType,ID,Date\nFRIEND,f1,2026-01-01\n',
      ),
    ];
  }

  @override
  Future<List<ImportedFilePayload>?> pickImportFiles({
    required List<String> allowedExtensions,
    bool allowMultiple = true,
  }) async {
    return null;
  }

  @override
  Future<List<ImportedFilePayload>> readFilesFromPaths(
    List<String> paths,
  ) async {
    return const [];
  }
}
