import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/widgets/balance_card.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/features/dashboard/dashboard_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class _FailingTransactionsRepository extends InMemoryTransactionsRepository {
  @override
  Future<List<Transaction>> getTransactions([
    FilterCriteria? filter,
    Map<String, String>? friendNames,
  ]) async {
    throw Exception('Database unavailable');
  }
}

void main() {
  testWidgets(
    'DashboardView displays net balance, summary cards, independent eye toggles, and quick actions',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: DashboardView()),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header and Hero net balance
      expect(find.text('Financial Overview'), findsOneWidget);
      expect(find.text('Total Net Balance'), findsOneWidget);
      expect(find.text('+\$15.00'), findsOneWidget);

      // Verify Summary Cards: Credit visible, You owe masked by default until toggled
      expect(find.text('Owed to you'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(find.text('You owe'), findsOneWidget);
      expect(find.text('\$35.00'), findsNothing);
      expect(find.text(BalanceCard.hiddenMask), findsOneWidget);

      // Toggle You owe visibility on -> $35.00 appears
      await tester.tap(
        find.byKey(const Key('dashboard_toggle_debt_visibility')),
      );
      await tester.pumpAndSettle();
      expect(find.text('\$35.00'), findsOneWidget);
      expect((await fakePrefs.getPreferences()).hideDebtBalance, isFalse);

      // Toggle Credit & Net Balance off independently
      await tester.tap(
        find.byKey(const Key('dashboard_toggle_credit_visibility')),
      );
      await tester.pumpAndSettle();
      expect(find.text('\$50.00'), findsNothing);
      expect(find.text('+\$15.00'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('dashboard_toggle_net_visibility')),
      );
      await tester.pumpAndSettle();
      expect(find.text('+\$15.00'), findsNothing);
      expect(find.text(BalanceCard.hiddenMask), findsNWidgets(2));
      expect((await fakePrefs.getPreferences()).hideNetBalance, isTrue);
      expect((await fakePrefs.getPreferences()).hideCreditBalance, isTrue);

      // Verify Quick Actions
      expect(find.text('Add Expense'), findsOneWidget);
      expect(find.text('Add Friend'), findsOneWidget);
      expect(find.text('Settle Up'), findsOneWidget);
      expect(find.text('View Friends'), findsOneWidget);

      // Verify Recent Activities
      expect(find.text('Recent Activity'), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
      expect(find.text('Uber ride share'), findsOneWidget);
      expect(find.byKey(const Key('dashboard_add_fab')), findsOneWidget);
    },
  );

  testWidgets(
    'B1 regression: DashboardView balances and activity are isolated from transactionFilterProvider',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hideDebtBalance: false),
      );

      final container = ProviderContainer(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          preferencesRepositoryProvider.overrideWithValue(fakePrefs),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DashboardView()),
        ),
      );
      await tester.pumpAndSettle();

      // Mutate global transactions filter aggressively
      container
          .read(transactionFilterProvider.notifier)
          .setSearchQuery('no-match-xyz');
      container
          .read(transactionFilterProvider.notifier)
          .setDirectionFilter(DirectionFilter.settled);
      await tester.pumpAndSettle();

      // Dashboard totals and activity remain strictly unfiltered
      expect(find.text('+\$15.00'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(find.text('\$35.00'), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
      expect(find.text('Uber ride share'), findsOneWidget);

      // Changing Dashboard local date dropdown does NOT mutate transactionFilterProvider
      await tester.tap(find.byKey(const Key('dashboard_date_filter_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This Month').last);
      await tester.pumpAndSettle();

      expect(
        container.read(transactionFilterProvider).dateRangeFilter,
        equals(DateRangeFilter.allTime),
      );
      expect(find.text('+\$15.00'), findsOneWidget);
    },
  );

  testWidgets(
    'DashboardView Settle Up bottom sheet settles friend balances with confirmation',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: DashboardView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard_settle_up_action')));
      await tester.pumpAndSettle();

      expect(find.text('Alice Johnson'), findsOneWidget);
      expect(find.text('Bob Smith'), findsOneWidget);
      // Charlie Brown has 0 balance so is not in unsettled list
      expect(find.text('Charlie Brown'), findsNothing);

      // Settle Alice (net +$35.00 -> remaining net -$20.00 owed to Bob)
      await tester.tap(find.text('Settle').first);
      await tester.pumpAndSettle();

      expect(find.text('Settle All Balances?'), findsOneWidget);
      await tester.tap(find.text('Settle All'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(BalanceCard).first,
          matching: find.text('-\$20.00'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'DashboardView displays multiple currencies separately and handles empty/error/320dp',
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
      final multiTxRepo = InMemoryTransactionsRepository(
        initial: [
          ...SampleData.transactions,
          Transaction(
            id: 'eur1',
            friendId: 'f1',
            description: 'Euro Train',
            amountMinor: 2500,
            direction: TransactionDirection.owedToUser,
            currencyCode: 'EUR',
            currencySymbol: '€',
            date: DateTime.now(),
            createdAt: DateTime.now(),
          ),
        ],
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(
          userName: 'Sam',
          currencyCode: 'USD',
          currencySymbol: '\$',
          themePreference: AppThemePreference.dark,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(multiTxRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: const DashboardView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Hello, Sam'), findsOneWidget);
      expect(find.text('EUR: +€25.00'), findsOneWidget);
      expect(find.text('EUR: €25.00'), findsOneWidget);

      // Empty state
      final emptyTxRepo = InMemoryTransactionsRepository(initial: []);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(emptyTxRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const DashboardView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('\$0.00'), findsWidgets);
      expect(find.text('No Transactions Yet'), findsOneWidget);

      // Error state
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(
              _FailingTransactionsRepository(),
            ),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const DashboardView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Try Again'), findsOneWidget);
    },
  );

  testWidgets('DashboardView renders cleanly at 320x640 with 1.6x text scale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final friendsRepo = InMemoryFriendsRepository(initial: SampleData.friends);
    final txRepo = InMemoryTransactionsRepository(
      initial: SampleData.transactions,
    );
    final fakePrefs = FakePreferencesRepository();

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
          themeMode: ThemeMode.dark,
          builder: (context, child) {
            final base = MediaQuery.of(context);
            return MediaQuery(
              data: base.copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            );
          },
          home: const DashboardView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
