import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/router.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/data/repositories/local_preferences_repository.dart';
import 'package:bookkeeping_app/data/repositories/persistent_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/persistent_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class DelayedPreferencesRepository extends FakePreferencesRepository {
  final Completer<UserPreferences> _loadCompleter =
      Completer<UserPreferences>();

  void completeLoad(UserPreferences prefs) {
    if (!_loadCompleter.isCompleted) {
      _loadCompleter.complete(prefs);
    }
  }

  @override
  Future<UserPreferences> getPreferences() => _loadCompleter.future;
}

void main() {
  late ProviderContainer container;
  late InMemoryFriendsRepository friendsRepo;
  late InMemoryTransactionsRepository txRepo;
  late FakePreferencesRepository prefRepo;

  setUp(() {
    friendsRepo = InMemoryFriendsRepository(initial: SampleData.friends);
    txRepo = InMemoryTransactionsRepository(initial: SampleData.transactions);
    prefRepo = FakePreferencesRepository();

    container = ProviderContainer(
      overrides: [
        friendsRepositoryProvider.overrideWithValue(friendsRepo),
        transactionsRepositoryProvider.overrideWithValue(txRepo),
        preferencesRepositoryProvider.overrideWithValue(prefRepo),
      ],
    );
  });

  tearDown(() {
    container.dispose();
  });

  group('Riverpod State Notifiers and Providers Tests', () {
    test(
      'balanceSummaryProvider aggregates dynamically from transactions',
      () async {
        await container.read(transactionsListProvider.future);

        final balance = container.read(balanceSummaryProvider);
        expect(balance.owedToUserMinor, equals(5000));
        expect(balance.owedByUserMinor, equals(3500));
        expect(balance.netBalanceMinor, equals(1500));

        final newTx = Transaction(
          id: 'tx_p1',
          friendId: 'f3',
          description: 'Book lending',
          amountMinor: 2500,
          direction: TransactionDirection.owedToUser,
          date: DateTime.now(),
          createdAt: DateTime.now(),
        );

        await container
            .read(transactionsListProvider.notifier)
            .addTransaction(newTx);
        await container.read(transactionsListProvider.future);

        final updatedBalance = container.read(balanceSummaryProvider);
        expect(updatedBalance.owedToUserMinor, equals(7500));
        expect(updatedBalance.netBalanceMinor, equals(4000));
      },
    );

    test('friendBalanceProvider aggregates per-friend balances', () async {
      await container.read(transactionsListProvider.future);

      final aliceBalance = container.read(friendBalanceProvider('f1'));
      expect(aliceBalance.netBalanceMinor, equals(3500)); // +$35.00

      final bobBalance = container.read(friendBalanceProvider('f2'));
      expect(
        bobBalance.netBalanceMinor,
        equals(-2000),
      ); // -$20.00 (user owes Bob)
    });

    test('B1 regression: balanceSummaryProvider and friendBalanceProvider stay invariant under transactionFilterProvider mutations', () async {
      await container.read(friendsListProvider.future);
      await container.read(allTransactionsProvider.future);
      await container.read(transactionsListProvider.future);

      final baselineSummary = container.read(balanceSummaryProvider);
      final baselineAlice = container.read(friendBalanceProvider('f1'));
      final baselineBob = container.read(friendBalanceProvider('f2'));

      expect(baselineSummary.owedToUserMinor, equals(5000));
      expect(baselineSummary.owedByUserMinor, equals(3500));
      expect(baselineSummary.netBalanceMinor, equals(1500));

      final filterNotifier = container.read(transactionFilterProvider.notifier);

      // Search query that matches only Bob
      filterNotifier.setSearchQuery('Bob');
      final bobFiltered = await container.read(transactionsListProvider.future);
      expect(bobFiltered.map((t) => t.id), equals(['tx2']));
      expect(container.read(balanceSummaryProvider), equals(baselineSummary));
      expect(
        container.read(friendBalanceProvider('f1')),
        equals(baselineAlice),
      );
      expect(container.read(friendBalanceProvider('f2')), equals(baselineBob));

      // Search query matching zero transactions
      filterNotifier.setSearchQuery('nonexistent-query-xyz');
      expect(await container.read(transactionsListProvider.future), isEmpty);
      expect(container.read(balanceSummaryProvider), equals(baselineSummary));
      expect(
        container.read(friendBalanceProvider('f1')),
        equals(baselineAlice),
      );

      // Direction filters: owes, owedToUser, settled
      filterNotifier.clearFilters();
      for (final dir in [
        DirectionFilter.owes,
        DirectionFilter.owedToUser,
        DirectionFilter.settled,
      ]) {
        filterNotifier.setDirectionFilter(dir);
        await container.read(transactionsListProvider.future);
        expect(container.read(balanceSummaryProvider), equals(baselineSummary));
        expect(
          container.read(friendBalanceProvider('f1')),
          equals(baselineAlice),
        );
        expect(
          container.read(friendBalanceProvider('f2')),
          equals(baselineBob),
        );
      }

      // Date range filter excluding all SampleData dates (Feb 2026)
      filterNotifier.clearFilters();
      filterNotifier.setCustomDateRange(
        DateTime(2025, 1, 1),
        DateTime(2025, 1, 31),
      );
      expect(await container.read(transactionsListProvider.future), isEmpty);
      expect(container.read(balanceSummaryProvider), equals(baselineSummary));
      expect(
        container.read(friendBalanceProvider('f1')),
        equals(baselineAlice),
      );

      filterNotifier.setDateRangeFilter(DateRangeFilter.last30Days);
      await container.read(transactionsListProvider.future);
      expect(container.read(balanceSummaryProvider), equals(baselineSummary));
    });

    test('TransactionFilterNotifier.setCustomDateRange clears nullable bounds when null is passed', () {
      final filterNotifier = container.read(transactionFilterProvider.notifier);

      filterNotifier.setCustomDateRange(
        DateTime(2026, 1, 1),
        DateTime(2026, 1, 31),
      );
      expect(
        container.read(transactionFilterProvider).customStartDate,
        equals(DateTime(2026, 1, 1)),
      );
      expect(
        container.read(transactionFilterProvider).customEndDate,
        equals(DateTime(2026, 1, 31)),
      );

      // Passing null for end clears previous customEndDate
      filterNotifier.setCustomDateRange(DateTime(2026, 2, 1), null);
      expect(
        container.read(transactionFilterProvider).customStartDate,
        equals(DateTime(2026, 2, 1)),
      );
      expect(container.read(transactionFilterProvider).customEndDate, isNull);

      // Reset both, then passing null for start clears previous customStartDate
      filterNotifier.setCustomDateRange(
        DateTime(2026, 1, 1),
        DateTime(2026, 1, 31),
      );
      filterNotifier.setCustomDateRange(null, DateTime(2026, 2, 28));
      expect(container.read(transactionFilterProvider).customStartDate, isNull);
      expect(
        container.read(transactionFilterProvider).customEndDate,
        equals(DateTime(2026, 2, 28)),
      );
    });

    test('transactionsListProvider filters by friend name and sorts via TransactionSortOption', () async {
      await container.read(friendsListProvider.future);
      await container.read(allTransactionsProvider.future);

      final filterNotifier = container.read(transactionFilterProvider.notifier);

      filterNotifier.setSearchQuery('alice');
      final aliceTxs = await container.read(transactionsListProvider.future);
      expect(aliceTxs.map((t) => t.id), equals(['tx4', 'tx1', 'tx3']));

      filterNotifier.setSortOption(TransactionSortOption.highestAmount);
      final highestFirst = await container.read(
        transactionsListProvider.future,
      );
      expect(highestFirst.map((t) => t.id), equals(['tx1', 'tx4', 'tx3']));

      filterNotifier.setSortOption(TransactionSortOption.lowestAmount);
      final lowestFirst = await container.read(transactionsListProvider.future);
      expect(lowestFirst.map((t) => t.id), equals(['tx3', 'tx4', 'tx1']));

      filterNotifier.setSortOption(TransactionSortOption.oldest);
      final oldestFirst = await container.read(transactionsListProvider.future);
      expect(oldestFirst.map((t) => t.id), equals(['tx3', 'tx1', 'tx4']));
    });

    test('transactionsListProvider settle and unsettle mutations invalidate allTransactionsProvider and recompute balances', () async {
      await container.read(allTransactionsProvider.future);
      final txNotifier = container.read(transactionsListProvider.notifier);

      await txNotifier.settleTransaction('tx1');
      await container.read(allTransactionsProvider.future);
      expect(container.read(balanceSummaryProvider).owedToUserMinor, equals(0));
      expect(
        container.read(balanceSummaryProvider).netBalanceMinor,
        equals(-3500),
      );

      await txNotifier.unsettleTransaction('tx1');
      await container.read(allTransactionsProvider.future);
      expect(
        container.read(balanceSummaryProvider).owedToUserMinor,
        equals(5000),
      );
      expect(
        container.read(balanceSummaryProvider).netBalanceMinor,
        equals(1500),
      );
    });

    test('FriendsListNotifier.deleteFriend cascades to allTransactionsProvider and updates balanceSummaryProvider', () async {
      await container.read(friendsListProvider.future);
      await container.read(allTransactionsProvider.future);
      await container.read(transactionsListProvider.future);

      // Delete Alice (f1): removes tx1 (+5000), tx3 (settled 750), tx4 (-1500)
      // Only Bob's tx2 (-2000) remains.
      await container.read(friendsListProvider.notifier).deleteFriend('f1');

      final friends = await container.read(friendsListProvider.future);
      expect(friends.any((f) => f.id == 'f1'), isFalse);

      final allTxs = await container.read(allTransactionsProvider.future);
      expect(allTxs.map((t) => t.id), equals(['tx2']));

      final filteredTxs = await container.read(transactionsListProvider.future);
      expect(filteredTxs.map((t) => t.id), equals(['tx2']));

      final summary = container.read(balanceSummaryProvider);
      expect(summary.owedToUserMinor, equals(0));
      expect(summary.owedByUserMinor, equals(2000));
      expect(summary.netBalanceMinor, equals(-2000));
      expect(
        container.read(friendBalanceProvider('f1')).netBalanceMinor,
        equals(0),
      );
    });

    test('PreferencesNotifier.ensureLoaded tracks readiness and completeOnboarding preserves existing userName', () async {
      final delayedRepo = DelayedPreferencesRepository();
      final delayedContainer = ProviderContainer(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          preferencesRepositoryProvider.overrideWithValue(delayedRepo),
        ],
      );
      addTearDown(delayedContainer.dispose);

      expect(delayedContainer.read(preferencesReadyProvider), isFalse);
      final loadFuture = delayedContainer
          .read(preferencesStateProvider.notifier)
          .ensureLoaded();
      expect(delayedContainer.read(preferencesReadyProvider), isFalse);

      delayedRepo.completeLoad(
        const UserPreferences(
          hasCompletedOnboarding: false,
          userName: 'Alice',
          currencyCode: 'EUR',
          currencySymbol: '€',
        ),
      );
      await loadFuture;

      expect(delayedContainer.read(preferencesReadyProvider), isTrue);
      expect(
        delayedContainer.read(preferencesStateProvider).userName,
        equals('Alice'),
      );

      // Replaying/completing onboarding without passing userName preserves 'Alice'
      await delayedContainer
          .read(preferencesStateProvider.notifier)
          .completeOnboarding();
      expect(
        delayedContainer.read(preferencesStateProvider).hasCompletedOnboarding,
        isTrue,
      );
      expect(
        delayedContainer.read(preferencesStateProvider).userName,
        equals('Alice'),
      );

      // Passing blank userName also preserves existing userName
      await delayedContainer
          .read(preferencesStateProvider.notifier)
          .completeOnboarding(userName: '   ');
      expect(
        delayedContainer.read(preferencesStateProvider).userName,
        equals('Alice'),
      );

      // Passing non-empty userName trims and updates it
      await delayedContainer
          .read(preferencesStateProvider.notifier)
          .completeOnboarding(userName: '  Bob  ');
      expect(
        delayedContainer.read(preferencesStateProvider).userName,
        equals('Bob'),
      );
    });

    test('PreferencesNotifier.resetAll clears InMemory repos, filters, and preferences', () async {
      await container.read(friendsListProvider.future);
      await container.read(allTransactionsProvider.future);

      await container
          .read(preferencesStateProvider.notifier)
          .completeOnboarding(userName: 'Taylor');
      await container
          .read(preferencesStateProvider.notifier)
          .setDateFormat(AppDateFormatPreference.iso);
      container
          .read(transactionFilterProvider.notifier)
          .setSearchQuery('Dinner');

      await container.read(preferencesStateProvider.notifier).resetAll();

      expect(await friendsRepo.getFriends(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        container.read(transactionFilterProvider),
        equals(const FilterCriteria()),
      );
      expect(
        container.read(preferencesStateProvider),
        equals(const UserPreferences()),
      );
      expect(await container.read(friendsListProvider.future), isEmpty);
      expect(await container.read(allTransactionsProvider.future), isEmpty);
      expect(container.read(preferencesReadyProvider), isTrue);
    });

    test('PreferencesNotifier.resetAll clears Persistent repos and SharedPreferences store', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final persistentFriends = PersistentFriendsRepository(sp);
      final persistentTxs = PersistentTransactionsRepository(sp);
      final persistentPrefs = LocalPreferencesRepository(sp);

      await persistentFriends.addFriend(SampleData.friendAlice);
      await persistentTxs.addTransaction(SampleData.tx1Credit);
      await persistentPrefs.savePreferences(
        const UserPreferences(
          hasCompletedOnboarding: true,
          userName: 'Alex',
          currencyCode: 'GBP',
          currencySymbol: '£',
          dateFormatPreference: AppDateFormatPreference.ddmmyyyy,
          localStoragePermissionAcknowledged: true,
        ),
      );

      final persistentContainer = ProviderContainer(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(persistentFriends),
          transactionsRepositoryProvider.overrideWithValue(persistentTxs),
          preferencesRepositoryProvider.overrideWithValue(persistentPrefs),
        ],
      );
      addTearDown(persistentContainer.dispose);

      await persistentContainer
          .read(preferencesStateProvider.notifier)
          .ensureLoaded();
      persistentContainer
          .read(transactionFilterProvider.notifier)
          .setDirectionFilter(DirectionFilter.owedToUser);

      await persistentContainer
          .read(preferencesStateProvider.notifier)
          .resetAll();

      expect(await persistentFriends.getFriends(), isEmpty);
      expect(await persistentTxs.getTransactions(), isEmpty);
      expect(
        await persistentPrefs.getPreferences(),
        equals(const UserPreferences()),
      );
      expect(
        persistentContainer.read(transactionFilterProvider),
        equals(const FilterCriteria()),
      );

      // Fresh instances after restart also observe empty state
      expect(await PersistentFriendsRepository(sp).getFriends(), isEmpty);
      expect(
        await PersistentTransactionsRepository(sp).getTransactions(),
        isEmpty,
      );
    });
  });

  group('GoRouter Redirect Contract Tests', () {
    testWidgets(
      'redirects shell routes to /onboarding when prefsReady && !hasCompletedOnboarding, allows /onboarding, /help, /friends/new, and redirects on resetAll',
      (tester) async {
        final localFriendsRepo = InMemoryFriendsRepository(
          initial: SampleData.friends,
        );
        final localTxRepo = InMemoryTransactionsRepository(
          initial: SampleData.transactions,
        );
        final localPrefRepo = FakePreferencesRepository(
          const UserPreferences(hasCompletedOnboarding: false),
        );

        late ProviderContainer widgetContainer;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              friendsRepositoryProvider.overrideWithValue(localFriendsRepo),
              transactionsRepositoryProvider.overrideWithValue(localTxRepo),
              preferencesRepositoryProvider.overrideWithValue(localPrefRepo),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                widgetContainer = ProviderScope.containerOf(context);
                final router = ref.watch(routerProvider);
                return MaterialApp.router(routerConfig: router);
              },
            ),
          ),
        );

        // Allow SplashView's 300ms redirect and microtask preference loading to settle.
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        final router = widgetContainer.read(routerProvider);
        expect(widgetContainer.read(preferencesReadyProvider), isTrue);
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          equals('/onboarding'),
        );

        // Guarded shell routes redirect to /onboarding while onboarding is incomplete.
        for (final guarded in [
          '/dashboard',
          '/transactions',
          '/friends',
          '/settings',
        ]) {
          router.go(guarded);
          await tester.pumpAndSettle();
          expect(
            router.routerDelegate.currentConfiguration.uri.path,
            equals('/onboarding'),
            reason: 'Expected $guarded to redirect to /onboarding',
          );
        }

        // Allowed routes during incomplete onboarding.
        for (final allowed in ['/onboarding', '/help', '/friends/new']) {
          router.go(allowed);
          await tester.pumpAndSettle();
          expect(
            router.routerDelegate.currentConfiguration.uri.path,
            equals(allowed),
            reason: 'Expected $allowed to remain accessible',
          );
        }

        // Once onboarding is completed, guarded routes are accessible.
        await widgetContainer
            .read(preferencesStateProvider.notifier)
            .completeOnboarding();
        await tester.pumpAndSettle();

        for (final route in [
          '/dashboard',
          '/transactions',
          '/friends',
          '/settings',
        ]) {
          router.go(route);
          await tester.pumpAndSettle();
          expect(
            router.routerDelegate.currentConfiguration.uri.path,
            equals(route),
          );
        }

        // Calling resetAll() while on a guarded route redirects back to /onboarding.
        router.go('/dashboard');
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          equals('/dashboard'),
        );

        await widgetContainer
            .read(preferencesStateProvider.notifier)
            .resetAll();
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          equals('/onboarding'),
        );
      },
    );
  });
}
