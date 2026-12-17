import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/features/help/help_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

void main() {
  testWidgets(
    'HelpView displays categorized FAQs, expands answers, filters by search and category',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.lightTheme, home: const HelpView()),
      );

      expect(find.text('Help & FAQs'), findsOneWidget);
      expect(find.text('Getting Started'), findsWidgets);
      expect(
        find.text('How does debt & credit balance tracking work?'),
        findsOneWidget,
      );
      expect(
        find.text('How do I settle a balance with a friend?'),
        findsOneWidget,
      );
      expect(find.text('Is my financial data stored online?'), findsOneWidget);

      // Tap to expand first FAQ
      await tester.tap(
        find.text('How does debt & credit balance tracking work?'),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'When you pay for a friend, select "Owed to me (+)" (Credit). When a friend pays for you, select "I owe (-)" (Debt). The net balance shows whether you are owed money overall or owe money.',
        ),
        findsOneWidget,
      );

      // Filter by category chip
      final privacyChip = find.widgetWithText(
        ChoiceChip,
        'Privacy & Offline Storage',
      );
      await tester.ensureVisible(privacyChip);
      await tester.pumpAndSettle();
      await tester.tap(privacyChip);
      await tester.pumpAndSettle();
      expect(find.text('Is my financial data stored online?'), findsOneWidget);
      expect(
        find.text('How does debt & credit balance tracking work?'),
        findsNothing,
      );

      // Reset to All category and search
      final allChip = find.widgetWithText(ChoiceChip, 'All');
      await tester.ensureVisible(allChip);
      await tester.pumpAndSettle();
      await tester.tap(allChip);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('help_search_field')),
        'currency',
      );
      await tester.pumpAndSettle();
      expect(find.text('How do I change currency symbol?'), findsOneWidget);
      expect(find.text('Is my financial data stored online?'), findsNothing);

      // No matches -> EmptyStateView + Reset Filters
      await tester.enterText(
        find.byKey(const Key('help_search_field')),
        'nonexistent topic',
      );
      await tester.pumpAndSettle();
      expect(find.text('No Matching Help Articles'), findsOneWidget);

      await tester.tap(find.text('Reset Filters'));
      await tester.pumpAndSettle();
      expect(find.text('Is my financial data stored online?'), findsOneWidget);
    },
  );

  testWidgets(
    'HelpView uses theme-aware colors in dark mode (B8) and supports offline actions at 320dp width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      String? copiedClipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedClipboardText =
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
      final fakePrefs = FakePreferencesRepository();

      var navigatedToOnboarding = false;
      final router = GoRouter(
        initialLocation: '/help',
        routes: [
          GoRoute(path: '/help', builder: (_, _) => const HelpView()),
          GoRoute(
            path: '/onboarding',
            builder: (_, _) {
              navigatedToOnboarding = true;
              return const Scaffold(body: Text('Onboarding Route'));
            },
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
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Expand FAQ and verify dark-mode readable text color (B8 fix)
      final listScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      final offlineFaqFinder = find.text('Is my financial data stored online?');
      await tester.scrollUntilVisible(
        offlineFaqFinder,
        200,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(offlineFaqFinder);
      await tester.pumpAndSettle();
      await tester.tap(offlineFaqFinder);
      await tester.pumpAndSettle();
      final answerText = tester.widget<Text>(
        find.textContaining('BookKeeping is strictly offline-first'),
      );
      expect(answerText.style?.color, equals(AppColors.darkTextSecondary));

      // Privacy & Offline Storage Summary dialog
      final privacyTile = find.byKey(const Key('help_privacy_summary_tile'));
      await tester.scrollUntilVisible(
        privacyTile,
        200,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(privacyTile);
      await tester.pumpAndSettle();
      await tester.tap(privacyTile);
      await tester.pumpAndSettle();
      expect(find.text('Privacy & Offline Storage'), findsWidgets);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Copy App & Diagnostics Summary
      final copyTile = find.byKey(const Key('help_copy_diagnostics_tile'));
      await tester.scrollUntilVisible(
        copyTile,
        200,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(copyTile);
      await tester.pumpAndSettle();
      await tester.tap(copyTile);
      await tester.pumpAndSettle();
      expect(copiedClipboardText, contains('BookKeeping v1.0.0'));
      expect(copiedClipboardText, contains('Friends: 3'));
      expect(copiedClipboardText, contains('Transactions: 4'));
      expect(find.text('App summary copied to clipboard'), findsOneWidget);

      // Replay Onboarding Guide
      final replayTile = find.byKey(const Key('help_replay_onboarding_tile'));
      await tester.scrollUntilVisible(
        replayTile,
        200,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(replayTile);
      await tester.pumpAndSettle();
      await tester.tap(replayTile);
      await tester.pumpAndSettle();
      expect(navigatedToOnboarding, isTrue);
    },
  );
}
