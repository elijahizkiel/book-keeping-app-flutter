import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/features/transactions/transaction_detail_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

void main() {
  testWidgets(
    'TransactionDetailView displays details, settles and unsettles transaction',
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
          child: const MaterialApp(
            home: TransactionDetailView(transactionId: 'tx1'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Transaction Details including date + time and category
      expect(find.text('Transaction Details'), findsOneWidget);
      expect(find.text('Alice Johnson'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(
        find.text(DateFormatter.formatDateTime(SampleData.tx1Credit.date)),
        findsOneWidget,
      );

      // Settle Action
      await tester.ensureVisible(
        find.byKey(const Key('tx_detail_settle_button')),
      );
      await tester.tap(find.byKey(const Key('tx_detail_settle_button')));
      await tester.pumpAndSettle();

      var tx = await txRepo.getTransactionById('tx1');
      expect(tx?.isSettled, isTrue);
      expect(find.text('Mark as Active'), findsOneWidget);

      // Dismiss snackbar and scroll button into view before tapping Unsettle
      await tester.pump(const Duration(seconds: 5));
      await tester.ensureVisible(
        find.byKey(const Key('tx_detail_unsettle_button')),
      );
      await tester.tap(find.byKey(const Key('tx_detail_unsettle_button')));
      await tester.pumpAndSettle();

      tx = await txRepo.getTransactionById('tx1');
      expect(tx?.isSettled, isFalse);
      expect(find.text('Mark as Settled'), findsOneWidget);
    },
  );

  testWidgets(
    'B6 regression: reads from allTransactionsProvider, navigates to friend detail, and confirms before deleting',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(currencyCode: 'EUR', currencySymbol: '€'),
      );

      final container = ProviderContainer(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          preferencesRepositoryProvider.overrideWithValue(fakePrefs),
        ],
      );
      addTearDown(container.dispose);

      // Filter transactions list so tx1 is excluded from filtered list
      container
          .read(transactionFilterProvider.notifier)
          .setSearchQuery('no-match');

      String? navigatedFriendRoute;
      final router = GoRouter(
        initialLocation: '/transactions/detail/tx1',
        routes: [
          GoRoute(
            path: '/transactions/detail/:id',
            builder: (_, state) => TransactionDetailView(
              transactionId: state.pathParameters['id']!,
            ),
          ),
          GoRoute(
            path: '/friends/detail/:id',
            builder: (_, state) {
              navigatedFriendRoute =
                  '/friends/detail/${state.pathParameters['id']}';
              return const Scaffold(body: Text('Friend Detail Screen'));
            },
          ),
          GoRoute(
            path: '/transactions',
            builder: (_, _) => const Scaffold(body: Text('Transactions List')),
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Still found despite filter, with EUR currency
      expect(find.text('€50.00'), findsOneWidget);

      // Delete requires confirmation
      final deleteBtn = find.byKey(const Key('tx_detail_delete_button'));
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('Delete Transaction'), findsWidgets);
      await tester.tap(find.text(AppStrings.cancel));
      await tester.pumpAndSettle();
      expect(await txRepo.getTransactionById('tx1'), isNotNull);

      // Tapping Friend row navigates to /friends/detail/f1
      await tester.ensureVisible(find.byKey(const Key('tx_detail_friend_row')));
      await tester.tap(find.byKey(const Key('tx_detail_friend_row')));
      await tester.pumpAndSettle();
      expect(navigatedFriendRoute, equals('/friends/detail/f1'));

      // Return and confirm delete
      router.pop();
      await tester.pumpAndSettle();
      final deleteBtnAfterPop = find.byKey(
        const Key('tx_detail_delete_button'),
      );
      await tester.ensureVisible(deleteBtnAfterPop);
      await tester.tap(deleteBtnAfterPop);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.delete),
        ),
      );
      await tester.pumpAndSettle();

      expect(await txRepo.getTransactionById('tx1'), isNull);
    },
  );

  testWidgets(
    'TransactionDetailView shows Not Found state for missing ID and renders cleanly at 320dp',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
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

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(
            home: TransactionDetailView(transactionId: 'does-not-exist'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Transaction not found'), findsOneWidget);
      expect(find.text('Go Back'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TransactionDetailView renders transaction-specific currency and friend bank accounts for owed debts',
    (tester) async {
      final bobWithBank = SampleData.friendBob.copyWith(
        bankAccounts: const [
          BankAccount(id: 'ba1', bankName: 'CBE', accountNumber: '1000998877'),
        ],
      );
      final friendsRepo = InMemoryFriendsRepository(initial: [bobWithBank]);
      final eurDebt = SampleData.tx2Debt.copyWith(
        currencyCode: 'EUR',
        currencySymbol: '€',
      );
      final txRepo = InMemoryTransactionsRepository(initial: [eurDebt]);
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp(
            home: TransactionDetailView(transactionId: eurDebt.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('€20.00'), findsOneWidget);
      expect(find.text('EUR (€)'), findsOneWidget);
      expect(find.text('Pay Bob Smith to Settle'), findsOneWidget);
      expect(find.text('CBE'), findsOneWidget);
      expect(find.text('1000998877'), findsOneWidget);
    },
  );
}
