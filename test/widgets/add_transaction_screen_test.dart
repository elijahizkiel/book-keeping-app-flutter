import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/features/transactions/add_transaction_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class _FailingSaveTransactionsRepository
    extends InMemoryTransactionsRepository {
  @override
  Future<Transaction> addTransaction(Transaction transaction) async {
    throw Exception('Disk write failure');
  }
}

void main() {
  testWidgets(
    'AddTransactionView validates inline, disables Save until valid, and submits new transaction',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(initial: []);
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: AddTransactionView()),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('New Transaction'), findsOneWidget);
      expect(find.text('Owed to me (+)'), findsOneWidget);
      expect(find.text('I owe (-)'), findsOneWidget);

      // Save is disabled initially while form is invalid
      final initialSaveButton = tester.widget<AppButton>(
        find.byKey(const Key('tx_save_button')),
      );
      expect(initialSaveButton.onPressed, isNull);

      // Inline validation triggers on user interaction
      await tester.enterText(find.byKey(const Key('tx_amount_field')), '0');
      await tester.pumpAndSettle();
      expect(find.text('Amount must be greater than zero'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('tx_description_field')),
        'A',
      );
      await tester.enterText(find.byKey(const Key('tx_description_field')), '');
      await tester.pumpAndSettle();
      expect(find.text('Description is required'), findsOneWidget);

      // Select 'I owe (-)' and quick-select Bob Smith chip
      await tester.tap(find.text('I owe (-)'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Bob Smith'));
      await tester.pumpAndSettle();

      // Fill valid data
      await tester.enterText(find.byKey(const Key('tx_amount_field')), '45.00');
      await tester.enterText(
        find.byKey(const Key('tx_description_field')),
        'Concert ticket',
      );
      await tester.enterText(
        find.byKey(const Key('tx_notes_field')),
        'Front row seats',
      );
      await tester.pumpAndSettle();

      final enabledSaveButton = tester.widget<AppButton>(
        find.byKey(const Key('tx_save_button')),
      );
      expect(enabledSaveButton.onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('tx_save_button')));
      await tester.pumpAndSettle();

      final txs = await txRepo.getTransactions();
      expect(txs.length, equals(1));
      expect(txs.first.friendId, equals('f2'));
      expect(txs.first.direction, equals(TransactionDirection.owes));
      expect(txs.first.amountMinor, equals(4500));
      expect(txs.first.description, equals('Concert ticket'));
      expect(txs.first.notes, equals('Front row seats'));
    },
  );

  testWidgets(
    'B4/B5 regression: uses currency symbol from preferences, guards missing initialFriendId, and shows empty-friends CTA',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final emptyFriendsRepo = InMemoryFriendsRepository(initial: []);
      final txRepo = InMemoryTransactionsRepository(initial: []);
      final eurPrefs = FakePreferencesRepository(
        const UserPreferences(currencyCode: 'EUR', currencySymbol: '€'),
      );

      var navigatedToAddFriend = false;
      final router = GoRouter(
        initialLocation: '/transactions/new',
        routes: [
          GoRoute(
            path: '/transactions/new',
            builder: (_, _) =>
                const AddTransactionView(initialFriendId: 'missing-id'),
          ),
          GoRoute(
            path: '/friends/new',
            builder: (_, _) {
              navigatedToAddFriend = true;
              return const Scaffold(body: Text('Add Friend Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(emptyFriendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(eurPrefs),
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

      // B4: Currency label uses € instead of $
      expect(find.text('Amount (€)'), findsOneWidget);
      expect(find.text('Amount (\$)'), findsNothing);

      // B5: Empty-friends card + Add Friend CTA works and no AssertionError
      expect(find.byKey(const Key('tx_empty_friends_card')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tx_add_friend_cta')));
      await tester.pumpAndSettle();
      expect(navigatedToAddFriend, isTrue);
    },
  );

  testWidgets(
    'B5 regression: missing initialFriendId with existing friends avoids Dropdown AssertionError and handles save failure',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final failingRepo = _FailingSaveTransactionsRepository();
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(failingRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(
            home: AddTransactionView(initialFriendId: 'deleted-friend-id'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // No AssertionError from DropdownButtonFormField
      expect(tester.takeException(), isNull);

      // Save stays disabled until user selects a valid friend
      await tester.enterText(find.byKey(const Key('tx_amount_field')), '12.50');
      await tester.enterText(
        find.byKey(const Key('tx_description_field')),
        'Lunch',
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('tx_save_button')))
            .onPressed,
        isNull,
      );

      // Select Alice chip -> Save becomes enabled
      await tester.tap(find.widgetWithText(ChoiceChip, 'Alice Johnson'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tx_save_button')));
      await tester.pumpAndSettle();

      // Displays storage error gracefully without losing input
      expect(find.textContaining('Failed to save transaction'), findsWidgets);
      expect(find.text('12.50'), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
    },
  );

  testWidgets(
    'AddTransactionView supports inline distinct friend creation, transaction-specific currency symbol, and dynamic category icon',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(initial: []);
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: AddTransactionView()),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to New Friend mode
      await tester.tap(find.byKey(const Key('tx_friend_mode_new')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tx_new_friend_name_field')), findsOneWidget);

      // Duplicate name is rejected (distinct name required)
      await tester.enterText(
        find.byKey(const Key('tx_new_friend_name_field')),
        'alice johnson',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A friend with this name already exists'),
        findsOneWidget,
      );

      // Distinct name passes
      await tester.enterText(
        find.byKey(const Key('tx_new_friend_name_field')),
        'Charlie New',
      );
      await tester.pumpAndSettle();

      // Change transaction-specific currency to ETB (Br) -> Amount label & symbol update
      await tester.tap(find.byKey(const Key('tx_currency_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ETB (Br)').last);
      await tester.pumpAndSettle();
      expect(find.text('Amount (Br)'), findsOneWidget);
      expect(find.text('Br'), findsWidgets);

      // Change category to Travel -> prefix icon updates to Icons.directions_car_outlined
      expect(find.byIcon(Icons.restaurant_outlined), findsOneWidget);
      await tester.tap(find.byKey(const Key('tx_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Travel').last);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.directions_car_outlined), findsOneWidget);

      // Fill amount and description and save
      await tester.enterText(
        find.byKey(const Key('tx_amount_field')),
        '120.50',
      );
      await tester.enterText(
        find.byKey(const Key('tx_description_field')),
        'Intercity Bus',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tx_save_button')));
      await tester.pumpAndSettle();

      final friends = await friendsRepo.getFriends();
      expect(friends.any((f) => f.name == 'Charlie New'), isTrue);
      final newFriend = friends.firstWhere((f) => f.name == 'Charlie New');

      final txs = await txRepo.getTransactions();
      expect(txs, hasLength(1));
      expect(txs.first.friendId, equals(newFriend.id));
      expect(txs.first.currencyCode, equals('ETB'));
      expect(txs.first.currencySymbol, equals('Br'));
      expect(txs.first.category, equals('Travel'));
      expect(txs.first.amountMinor, equals(12050));
    },
  );
}
