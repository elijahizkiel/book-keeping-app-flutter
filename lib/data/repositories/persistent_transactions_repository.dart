import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/models/transaction_model.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/repositories/transactions_repository.dart';

class PersistentTransactionsRepository implements TransactionsRepository {
  static const _keyTransactions = 'bookkeeping_transactions_store_v1';
  final SharedPreferences _prefs;
  final List<Transaction> _cache = [];
  final _controller = StreamController<List<Transaction>>.broadcast();

  PersistentTransactionsRepository(this._prefs) {
    _load();
  }

  void _load() {
    final raw = _prefs.getString(_keyTransactions);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _cache.clear();
          for (final item in decoded) {
            if (item is Map) {
              try {
                _cache.add(
                  TransactionModel.fromJson(Map<String, dynamic>.from(item)),
                );
              } catch (_) {
                // Skip malformed entry without discarding valid transactions
              }
            }
          }
        }
      } catch (_) {
        _cache.clear();
      }
    }
    _notify();
  }

  Future<void> _persistWithRollback(List<Transaction> snapshot) async {
    try {
      final list = _cache.map((t) => TransactionModel.toJson(t)).toList();
      final ok = await _prefs.setString(_keyTransactions, jsonEncode(list));
      if (!ok) {
        throw const StorageFailure(
          'Failed to persist transactions to local storage',
        );
      }
      _notify();
    } catch (e) {
      _cache
        ..clear()
        ..addAll(snapshot);
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to persist transactions: $e');
    }
  }

  void _notify() {
    _controller.add(List.unmodifiable(_cache));
  }

  @override
  Future<List<Transaction>> getTransactions([
    FilterCriteria? filter,
    Map<String, String>? friendNames,
  ]) async {
    final criteria = filter ?? const FilterCriteria();
    final filtered = filter == null
        ? _cache
        : _cache.where((tx) => criteria.matches(tx, friendNames: friendNames));
    return List.unmodifiable(criteria.applySort(filtered));
  }

  @override
  Future<Transaction?> getTransactionById(String id) async {
    try {
      return _cache.firstWhere((t) => t.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<Transaction>> getTransactionsByFriend(String friendId) async {
    final list = _cache.where((t) => t.friendId == friendId).toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return List.unmodifiable(list);
  }

  @override
  Future<Transaction> addTransaction(Transaction transaction) async {
    final snapshot = List<Transaction>.from(_cache);
    _cache.add(transaction);
    await _persistWithRollback(snapshot);
    return transaction;
  }

  @override
  Future<Transaction> updateTransaction(Transaction transaction) async {
    final index = _cache.indexWhere((t) => t.id == transaction.id);
    if (index == -1) {
      throw const NotFoundFailure('Transaction not found');
    }
    final snapshot = List<Transaction>.from(_cache);
    _cache[index] = transaction;
    await _persistWithRollback(snapshot);
    return transaction;
  }

  @override
  Future<void> deleteTransaction(String id) async {
    final snapshot = List<Transaction>.from(_cache);
    _cache.removeWhere((t) => t.id == id);
    await _persistWithRollback(snapshot);
  }

  @override
  Future<void> settleTransaction(String id) async {
    final index = _cache.indexWhere((t) => t.id == id);
    if (index == -1) {
      throw const NotFoundFailure('Transaction not found');
    }
    final snapshot = List<Transaction>.from(_cache);
    _cache[index] = _cache[index].copyWith(
      status: SettlementStatus.settled,
      updatedAt: DateTime.now(),
    );
    await _persistWithRollback(snapshot);
  }

  @override
  Future<void> unsettleTransaction(String id) async {
    final index = _cache.indexWhere((t) => t.id == id);
    if (index == -1) {
      throw const NotFoundFailure('Transaction not found');
    }
    final snapshot = List<Transaction>.from(_cache);
    _cache[index] = _cache[index].copyWith(
      status: SettlementStatus.pending,
      updatedAt: DateTime.now(),
    );
    await _persistWithRollback(snapshot);
  }

  @override
  Future<void> settleAllForFriend(String friendId) async {
    final snapshot = List<Transaction>.from(_cache);
    final now = DateTime.now();
    for (int i = 0; i < _cache.length; i++) {
      if (_cache[i].friendId == friendId && !_cache[i].isSettled) {
        _cache[i] = _cache[i].copyWith(
          status: SettlementStatus.settled,
          updatedAt: now,
        );
      }
    }
    await _persistWithRollback(snapshot);
  }

  @override
  Future<void> deleteTransactionsByFriend(String friendId) async {
    final snapshot = List<Transaction>.from(_cache);
    _cache.removeWhere((t) => t.friendId == friendId);
    await _persistWithRollback(snapshot);
  }

  @override
  Future<void> replaceAll(List<Transaction> transactions) async {
    final snapshot = List<Transaction>.from(_cache);
    _cache
      ..clear()
      ..addAll(transactions);
    await _persistWithRollback(snapshot);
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

  @override
  Future<void> clearAll() async {
    try {
      final ok = await _prefs.remove(_keyTransactions);
      if (!ok) {
        throw const StorageFailure(
          'Failed to clear transactions from local storage',
        );
      }
      _cache.clear();
      _notify();
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to clear transactions: $e');
    }
  }
}
