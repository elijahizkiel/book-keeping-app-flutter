import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/widgets/activity_tile.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/balance_card.dart';
import 'package:bookkeeping_app/core/widgets/balance_pill.dart';
import 'package:bookkeeping_app/core/widgets/confirm_dialog.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

import '../helpers/fake_preferences_repository.dart';

void main() {
  group('BalancePill', () {
    testWidgets(
      'renders standalone without ProviderScope for debt, credit, and settled states',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  BalancePill(amountMinor: 1250, isDebt: true),
                  BalancePill(amountMinor: 2500, isDebt: false),
                  BalancePill(amountMinor: 0, isDebt: false, isSettled: true),
                ],
              ),
            ),
          ),
        );

        expect(find.text('You owe \$12.50'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
        expect(find.text('Owed to you \$25.00'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
        expect(find.text('Settled'), findsOneWidget);
      },
    );

    testWidgets(
      'uses non-USD currency from ProviderScope preferences for debt and credit',
      (tester) async {
        final fakePrefs = FakePreferencesRepository(
          const UserPreferences(currencyCode: 'EUR', currencySymbol: '€'),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            ],
            child: const MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    BalancePill(amountMinor: 1250, isDebt: true),
                    BalancePill(amountMinor: 2500, isDebt: false),
                    BalancePill(amountMinor: 0, isDebt: false, isSettled: true),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('You owe €12.50'), findsOneWidget);
        expect(find.text('Owed to you €25.00'), findsOneWidget);
        expect(find.text('Settled'), findsOneWidget);
      },
    );
  });

  group('BalanceCard', () {
    testWidgets(
      'renders hero positive, negative, and settled variants and triggers onTap',
      (tester) async {
        var tapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    BalanceCard.hero(
                      amountMinor: 5000,
                      onTap: () => tapped = true,
                    ),
                    const BalanceCard.hero(amountMinor: -3000),
                    const BalanceCard.hero(amountMinor: 0),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('You Are Owed Net'), findsOneWidget);
        expect(find.text('+\$50.00'), findsOneWidget);
        expect(find.text('You Owe Net'), findsOneWidget);
        expect(find.text('-\$30.00'), findsOneWidget);
        expect(find.text('Settled Up'), findsOneWidget);
        expect(find.text('\$0.00'), findsOneWidget);

        await tester.tap(find.text('+\$50.00'));
        expect(tapped, isTrue);
      },
    );

    testWidgets(
      'renders metric variant for debt and credit in light and dark themes',
      (tester) async {
        var metricTapped = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: Scaffold(
              body: Column(
                children: [
                  BalanceCard.metric(
                    amountMinor: 3000,
                    isDebt: true,
                    title: 'You owe',
                    subtitle: '2 pending',
                    onTap: () => metricTapped = true,
                  ),
                  const BalanceCard.metric(
                    amountMinor: 5000,
                    isDebt: false,
                    title: 'Owed to you',
                    currencyCode: 'EUR',
                    currencySymbol: '€',
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('You owe'), findsOneWidget);
        expect(find.text('\$30.00'), findsOneWidget);
        expect(find.text('2 pending'), findsOneWidget);
        expect(find.text('Owed to you'), findsOneWidget);
        expect(find.text('€50.00'), findsOneWidget);

        await tester.tap(find.text('You owe'));
        expect(metricTapped, isTrue);
      },
    );
  });

  group('ActivityTile', () {
    testWidgets(
      'renders pill, compact amount, settled states, metadata, and onTap',
      (tester) async {
        var tapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  ActivityTile(
                    title: 'Alice owes you',
                    subtitle: 'Dinner split',
                    initials: 'AL',
                    amountMinor: 1500,
                    isDebt: false,
                    categoryIcon: Icons.restaurant,
                    dateLabel: 'Today',
                    onTap: () => tapped = true,
                  ),
                  const ActivityTile(
                    title: 'You owe Bob',
                    subtitle: 'Coffee',
                    initials: 'BO',
                    amountMinor: 450,
                    isDebt: true,
                    useCompactPill: false,
                  ),
                  const ActivityTile(
                    title: 'Charlie',
                    subtitle: 'Movie tickets',
                    initials: 'CH',
                    amountMinor: 2000,
                    isDebt: false,
                    isSettled: true,
                    useCompactPill: false,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Alice owes you'), findsOneWidget);
        expect(find.text('Dinner split'), findsOneWidget);
        expect(find.text('AL'), findsOneWidget);
        expect(find.byIcon(Icons.restaurant), findsOneWidget);
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Owed to you \$15.00'), findsOneWidget);

        expect(find.text('-\$4.50'), findsOneWidget);
        expect(find.text('Settled'), findsOneWidget);

        await tester.tap(find.text('Alice owes you'));
        expect(tapped, isTrue);
      },
    );
  });

  group('ConfirmDialog', () {
    testWidgets(
      'showConfirmDialog returns false on cancel and true on confirm',
      (tester) async {
        bool? lastResult;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    lastResult = await showConfirmDialog(
                      context,
                      title: 'Delete Transaction?',
                      message: 'This action cannot be undone.',
                      confirmLabel: 'Delete',
                      cancelLabel: 'Cancel',
                      isDestructive: true,
                      icon: Icons.delete_outline,
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        // Cancel flow
        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Transaction?'), findsOneWidget);
        expect(find.byIcon(Icons.delete_outline), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(lastResult, isFalse);

        // Confirm flow
        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(lastResult, isTrue);
      },
    );
  });

  group('ErrorState & LoadingState', () {
    testWidgets(
      'ErrorState invokes onRetry callback when Try Again is tapped',
      (tester) async {
        var retried = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ErrorState(
                title: 'Failed to load',
                message: 'Please check local storage.',
                onRetry: () => retried = true,
              ),
            ),
          ),
        );

        expect(find.text('Failed to load'), findsOneWidget);
        expect(find.text('Please check local storage.'), findsOneWidget);

        await tester.tap(find.text('Try Again'));
        expect(retried, isTrue);
      },
    );

    testWidgets('LoadingState displays indicator, message, and semantics', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LoadingState(message: 'Loading ledger...')),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading ledger...'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Loading ledger\\.\\.\\.')),
        findsOneWidget,
      );
    });
  });

  group('AppButton', () {
    testWidgets(
      'secondary variant renders in dark theme and respects enabled/loading states',
      (tester) async {
        var pressed = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: Scaffold(
              body: Column(
                children: [
                  AppButton(
                    label: 'Secondary Action',
                    variant: AppButtonVariant.secondary,
                    icon: Icons.tune,
                    onPressed: () => pressed = true,
                  ),
                  const AppButton(
                    label: 'Loading Action',
                    variant: AppButtonVariant.secondary,
                    isLoading: true,
                    onPressed: null,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Secondary Action'), findsOneWidget);
        expect(find.byIcon(Icons.tune), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.tap(find.text('Secondary Action'));
        expect(pressed, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Responsive & Text Scale', () {
    testWidgets(
      'design system widgets render cleanly at 320 dp width with 1.6x text scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            builder: (context, child) {
              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.6)),
                child: child!,
              );
            },
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  const BalanceCard.hero(amountMinor: 123456),
                  const SizedBox(height: 8),
                  const Row(
                    children: [
                      Expanded(
                        child: BalanceCard.metric(
                          amountMinor: 4500,
                          isDebt: true,
                          title: 'You owe',
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: BalanceCard.metric(
                          amountMinor: 8900,
                          isDebt: false,
                          title: 'Owed to you',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      BalancePill(amountMinor: 9999, isDebt: true),
                      BalancePill(amountMinor: 8888, isDebt: false),
                      BalancePill(
                        amountMinor: 0,
                        isDebt: false,
                        isSettled: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const ActivityTile(
                    title: 'Very Long Friend Name For Overflow Check',
                    subtitle: 'Shared dinner and groceries split equally',
                    initials: 'VL',
                    amountMinor: 4250,
                    isDebt: true,
                    categoryIcon: Icons.receipt_long,
                    dateLabel: 'Yesterday',
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: 'Secondary Button At Large Text Scale',
                    variant: AppButtonVariant.secondary,
                    onPressed: () {},
                  ),
                  ErrorState(
                    message: 'Unable to sync local ledger data.',
                    onRetry: () {},
                  ),
                  const LoadingState(message: 'Refreshing...'),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
      },
    );
  });
}
