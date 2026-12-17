import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/features/friends/friends_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class _FailingFriendsRepository extends InMemoryFriendsRepository {
  @override
  Future<List<Friend>> getFriends() async {
    throw Exception('Failed to read local store');
  }
}

void main() {
  testWidgets(
    'FriendsView sorts alphabetically with A-Z headers and searches by name, email, and phone',
    (tester) async {
      final unsortedFriends = [
        SampleData.friendCharlie,
        SampleData.friendAlice,
        SampleData.friendBob,
      ];
      final friendsRepo = InMemoryFriendsRepository(initial: unsortedFriends);
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(currencyCode: 'EUR', currencySymbol: '€'),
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
            home: const FriendsView(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Title & A-Z section headers
      expect(find.text('Friends'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('C'), findsOneWidget);

      // Verify alphabetical ordering on screen
      final aliceY = tester.getTopLeft(find.text('Alice Johnson')).dy;
      final bobY = tester.getTopLeft(find.text('Bob Smith')).dy;
      final charlieY = tester.getTopLeft(find.text('Charlie Brown')).dy;
      expect(aliceY, lessThan(bobY));
      expect(bobY, lessThan(charlieY));

      // Verify currency-aware BalancePill text (never color-only)
      expect(find.textContaining('Owed to you €35.00'), findsOneWidget);
      expect(find.textContaining('You owe €20.00'), findsOneWidget);
      expect(find.text('Settled'), findsOneWidget);

      // Search by email
      await tester.enterText(
        find.byKey(const Key('friends_search_field')),
        'bob@example',
      );
      await tester.pumpAndSettle();
      expect(find.text('Bob Smith'), findsOneWidget);
      expect(find.text('Alice Johnson'), findsNothing);

      // Search by normalized phone digits
      await tester.enterText(
        find.byKey(const Key('friends_search_field')),
        '5550101',
      );
      await tester.pumpAndSettle();
      expect(find.text('Alice Johnson'), findsOneWidget);
      expect(find.text('Bob Smith'), findsNothing);

      // No matches -> Empty search state + Clear Search CTA
      await tester.enterText(
        find.byKey(const Key('friends_search_field')),
        'zzzzz',
      );
      await tester.pumpAndSettle();
      expect(find.text('No Friends Found'), findsOneWidget);
      await tester.tap(find.text('Clear Search'));
      await tester.pumpAndSettle();
      expect(find.text('Alice Johnson'), findsOneWidget);
      expect(find.text('Bob Smith'), findsOneWidget);
    },
  );

  testWidgets(
    'FriendsView balances stay invariant under transactionFilterProvider mutations (B1)',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const MaterialApp(home: FriendsView());
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mutate transaction filter so Alice's transactions wouldn't match
      container.read(transactionFilterProvider.notifier).setSearchQuery('Uber');
      await tester.pumpAndSettle();

      // Alice's balance pill remains unaffected ($35.00 owed to user)
      expect(find.textContaining('Owed to you \$35.00'), findsOneWidget);
    },
  );

  testWidgets(
    'FriendsView handles empty state, error state, FAB heroTag, dark theme, and 320dp width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final emptyFriendsRepo = InMemoryFriendsRepository(initial: []);
      final txRepo = InMemoryTransactionsRepository(initial: []);
      final fakePrefs = FakePreferencesRepository();

      var navigatedToAdd = false;
      final router = GoRouter(
        initialLocation: '/friends',
        routes: [
          GoRoute(path: '/friends', builder: (_, _) => const FriendsView()),
          GoRoute(
            path: '/friends/new',
            builder: (_, _) {
              navigatedToAdd = true;
              return const Scaffold(body: Text('New Friend Route'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(emptyFriendsRepo),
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
      expect(find.text('No Friends Added'), findsOneWidget);

      final fab = tester.widget<FloatingActionButton>(
        find.byKey(const Key('friends_add_fab')),
      );
      expect(fab.heroTag, equals('friends_add_fab'));

      await tester.tap(find.byKey(const Key('friends_add_fab')));
      await tester.pumpAndSettle();
      expect(navigatedToAdd, isTrue);

      // Error state test
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(
              _FailingFriendsRepository(),
            ),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const FriendsView(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
    },
  );
}
