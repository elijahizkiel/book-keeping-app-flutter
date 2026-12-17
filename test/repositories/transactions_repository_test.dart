import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/models/transaction_model.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';

import '../fixtures/sample_data.dart';

void main() {
  late InMemoryTransactionsRepository repository;

  setUp(() {
    repository = InMemoryTransactionsRepository(
      initial: SampleData.transactions,
    );
  });

  group('TransactionsRepository Tests', () {
    test('fetches all transactions sorted by date descending', () async {
      final txs = await repository.getTransactions();
      expect(txs.length, equals(4));
      // First transaction must have latest date
      expect(txs.first.id, equals('tx4')); // Feb 12
    });

    test('retrieves transactions by specific friend', () async {
      final aliceTxs = await repository.getTransactionsByFriend('f1');
      expect(aliceTxs.length, equals(3));
      expect(aliceTxs.every((t) => t.friendId == 'f1'), isTrue);
    });

    test('adds new transaction', () async {
      final newTx = Transaction(
        id: 'tx_new',
        friendId: 'f2',
        description: 'Concert Ticket',
        amountMinor: 8000,
        direction: TransactionDirection.owedToUser,
        date: DateTime.now(),
        createdAt: DateTime.now(),
      );
      await repository.addTransaction(newTx);

      final list = await repository.getTransactions();
      expect(list.length, equals(5));
      expect(await repository.getTransactionById('tx_new'), isNotNull);
    });

    test(
      'settles and unsettles an individual transaction with updatedAt',
      () async {
        expect(
          (await repository.getTransactionById('tx1'))?.status,
          equals(SettlementStatus.pending),
        );

        await repository.settleTransaction('tx1');
        final settled = await repository.getTransactionById('tx1');
        expect(settled?.status, equals(SettlementStatus.settled));
        expect(settled?.isSettled, isTrue);
        expect(settled?.updatedAt, isNotNull);

        await repository.unsettleTransaction('tx1');
        final unsettled = await repository.getTransactionById('tx1');
        expect(unsettled?.status, equals(SettlementStatus.pending));
        expect(unsettled?.isSettled, isFalse);
        expect(unsettled?.updatedAt, isNotNull);

        await expectLater(
          () => repository.unsettleTransaction('missing'),
          throwsA(isA<NotFoundFailure>()),
        );
        await expectLater(
          () => repository.settleTransaction('missing'),
          throwsA(isA<NotFoundFailure>()),
        );
      },
    );

    test('settles all transactions for a given friend', () async {
      // Alice ('f1') has pending transactions tx1 and tx4
      await repository.settleAllForFriend('f1');
      final aliceTxs = await repository.getTransactionsByFriend('f1');
      expect(aliceTxs.every((t) => t.isSettled), isTrue);
    });

    test('deletes a transaction', () async {
      await repository.deleteTransaction('tx2');
      final tx2 = await repository.getTransactionById('tx2');
      expect(tx2, isNull);

      final list = await repository.getTransactions();
      expect(list.length, equals(3));
    });

    test(
      'deleteTransactionsByFriend removes only that friend transactions',
      () async {
        await repository.deleteTransactionsByFriend('f1');
        final remaining = await repository.getTransactions();
        expect(remaining.length, equals(1));
        expect(remaining.first.id, equals('tx2'));
        expect(await repository.getTransactionsByFriend('f1'), isEmpty);
      },
    );

    test('clearAll empties repository and notifies stream', () async {
      final emitted = <List<Transaction>>[];
      final sub = repository.watchTransactions().listen(emitted.add);

      await repository.clearAll();
      await Future<void>.delayed(Duration.zero);

      expect(await repository.getTransactions(), isEmpty);
      expect(emitted.last, isEmpty);
      await sub.cancel();
    });

    test('getTransactions filters by friendNames and sorts via TransactionSortOption', () async {
      final filtered = await repository.getTransactions(
        const FilterCriteria(
          searchQuery: 'bob',
          sortOption: TransactionSortOption.highestAmount,
        ),
        const {'f1': 'Alice Johnson', 'f2': 'Bob Smith'},
      );
      expect(filtered.map((t) => t.id), equals(['tx2']));

      final byHighest = await repository.getTransactions(
        const FilterCriteria(sortOption: TransactionSortOption.highestAmount),
      );
      expect(byHighest.map((t) => t.id), equals(['tx1', 'tx2', 'tx4', 'tx3']));

      final byOldest = await repository.getTransactions(
        const FilterCriteria(sortOption: TransactionSortOption.oldest),
      );
      expect(byOldest.map((t) => t.id), equals(['tx3', 'tx1', 'tx2', 'tx4']));
    });

    test('TransactionModel serializes updatedAt and clamps out-of-range enum indexes', () {
      final updatedAt = DateTime.utc(2026, 2, 15, 10, 30);
      final tx = SampleData.tx1Credit.copyWith(updatedAt: updatedAt);
      final json = TransactionModel.toJson(tx);
      expect(json['updatedAt'], equals('2026-02-15T10:30:00.000Z'));

      final roundTripped = TransactionModel.fromJson(json);
      expect(roundTripped.updatedAt, equals(updatedAt));

      final corruptEnumsJson = Map<String, dynamic>.from(json)
        ..['direction'] = 99
        ..['status'] = -5
        ..['updatedAt'] = null;
      final clamped = TransactionModel.fromJson(corruptEnumsJson);
      expect(clamped.direction, equals(TransactionDirection.owedToUser));
      expect(clamped.status, equals(SettlementStatus.pending));
      expect(clamped.updatedAt, isNull);
    });
  });
}
