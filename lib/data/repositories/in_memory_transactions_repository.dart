import 'dart:async';

import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/repositories/transactions_repository.dart';

class InMemoryTransactionsRepository implements TransactionsRepository {
  final List<Transaction> _transactions = [];
  final _controller = StreamController<List<Transaction>>.broadcast();

  InMemoryTransactionsRepository({List<Transaction>? initial}) {
    if (initial != null) {
      _transactions.addAll(initial);
    }
  }

  void _notify() {
    _controller.add(List.unmodifiable(_transactions));
  }

  @override
  Future<List<Transaction>> getTransactions([
    FilterCriteria? filter,
    Map<String, String>? friendNames,
  ]) async {
    final criteria = filter ?? const FilterCriteria();
    final filtered = filter == null
        ? _transactions
        : _transactions.where(
            (tx) => criteria.matches(tx, friendNames: friendNames),
          );
    return List.unmodifiable(criteria.applySort(filtered));
  }

  @override
  Future<Transaction?> getTransactionById(String id) async {
    try {
      return _transactions.firstWhere((t) => t.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<Transaction>> getTransactionsByFriend(String friendId) async {
    final list = _transactions.where((t) => t.friendId == friendId).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return List.unmodifiable(list);
  }

  @override
  Future<Transaction> addTransaction(Transaction transaction) async {
    _transactions.add(transaction);
    _notify();
    return transaction;
  }

  @override
  Future<Transaction> updateTransaction(Transaction transaction) async {
    final index = _transactions.indexWhere((t) => t.id == transaction.id);
    if (index == -1) {
      throw const NotFoundFailure('Transaction not found');
    }
    _transactions[index] = transaction;
    _notify();
    return transaction;
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _transactions.removeWhere((t) => t.id == id);
    _notify();
  }

  @override
  Future<void> settleTransaction(String id) async {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) {
      throw const NotFoundFailure('Transaction not found');
    }
    _transactions[index] = _transactions[index].copyWith(
      status: SettlementStatus.settled,
      updatedAt: DateTime.now(),
    );
    _notify();
  }

  @override
  Future<void> unsettleTransaction(String id) async {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) {
      throw const NotFoundFailure('Transaction not found');
    }
    _transactions[index] = _transactions[index].copyWith(
      status: SettlementStatus.pending,
      updatedAt: DateTime.now(),
    );
    _notify();
  }

  @override
  Future<void> settleAllForFriend(String friendId) async {
    final now = DateTime.now();
    for (int i = 0; i < _transactions.length; i++) {
      if (_transactions[i].friendId == friendId &&
          !_transactions[i].isSettled) {
        _transactions[i] = _transactions[i].copyWith(
          status: SettlementStatus.settled,
          updatedAt: now,
        );
      }
    }
    _notify();
  }

  @override
  Future<void> deleteTransactionsByFriend(String friendId) async {
    _transactions.removeWhere((t) => t.friendId == friendId);
    _notify();
  }

  @override
  Future<void> replaceAll(List<Transaction> transactions) async {
    _transactions
      ..clear()
      ..addAll(transactions);
    _notify();
  }

  @override
  Future<void> clearAll() async {
    _transactions.clear();
    _notify();
  }

  @override
  Stream<List<Transaction>> watchTransactions([
    FilterCriteria? filter,
    Map<String, String>? friendNames,
  ]) {
    final criteria = filter ?? const FilterCriteria();
    return _controller.stream.map((list) {
      final filtered = filter == null
          ? list
          : list.where((tx) => criteria.matches(tx, friendNames: friendNames));
      return criteria.applySort(filtered);
    });
  }

  void dispose() {
    _controller.close();
  }
}
