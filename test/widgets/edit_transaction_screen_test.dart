import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/features/transactions/add_transaction_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

void main() {
  testWidgets(
    'AddTransactionView supports editing existing transaction and preserves createdAt & settled status (B5)',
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
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();

      final container = ProviderContainer(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          preferencesRepositoryProvider.overrideWithValue(fakePrefs),
        ],
      );
      addTearDown(container.dispose);

      // Even when transactionFilterProvider filters out settled tx3, editing tx3 works!
      container
          .read(transactionFilterProvider.notifier)
          .setDirectionFilter(DirectionFilter.owes);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AddTransactionView(transactionId: 'tx3'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Edit Transaction'), findsOneWidget);
      expect(find.text('Update Transaction'), findsOneWidget);
      expect(find.text('Coffee at Starbucks'), findsOneWidget);
      expect(find.text('7.50'), findsOneWidget);

      // Edit description and amount
      await tester.enterText(find.byKey(const Key('tx_amount_field')), '12.25');
      await tester.enterText(
        find.byKey(const Key('tx_description_field')),
        'Coffee & Pastry',
      );
      await tester.pumpAndSettle();

      // Trigger an unrelated provider invalidation / rebuild: user edits must NOT be overwritten
      container.invalidate(friendsListProvider);
      await tester.pumpAndSettle();
      expect(find.text('Coffee & Pastry'), findsOneWidget);
      expect(find.text('12.25'), findsOneWidget);

      await tester.tap(find.byKey(const Key('tx_save_button')));
      await tester.pumpAndSettle();

      final updatedTx = await txRepo.getTransactionById('tx3');
      expect(updatedTx, isNotNull);
      expect(updatedTx!.amountMinor, equals(1225));
      expect(updatedTx.description, equals('Coffee & Pastry'));
      // B5 invariant: original createdAt and settled status are preserved!
      expect(updatedTx.createdAt, equals(SampleData.tx3Settled.createdAt));
      expect(updatedTx.status, equals(SettlementStatus.settled));
      expect(updatedTx.updatedAt, isNotNull);
    },
  );

  testWidgets(
    'AddTransactionView edit mode guards missing friendId and shows Not Found for unknown ID',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final orphanTx = Transaction(
        id: 'orphan-1',
        friendId: 'deleted-friend',
        description: 'Orphan Expense',
        amountMinor: 1999,
        direction: TransactionDirection.owes,
        date: DateTime(2026, 2, 1),
        createdAt: DateTime(2026, 2, 1),
      );

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(initial: [orphanTx]);
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(
            home: AddTransactionView(transactionId: 'orphan-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Orphan Expense'), findsOneWidget);

      // Unknown transaction ID displays Not Found with Go Back
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(
            home: AddTransactionView(transactionId: 'non-existent-id'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Transaction not found'), findsOneWidget);
      expect(find.text('Go Back'), findsOneWidget);
    },
  );
}
