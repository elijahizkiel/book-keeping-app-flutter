import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';

abstract class TransactionsRepository {
  Future<List<Transaction>> getTransactions([
    FilterCriteria? filter,
    Map<String, String>? friendNames,
  ]);
  Future<Transaction?> getTransactionById(String id);
  Future<List<Transaction>> getTransactionsByFriend(String friendId);
  Future<Transaction> addTransaction(Transaction transaction);
  Future<Transaction> updateTransaction(Transaction transaction);
  Future<void> deleteTransaction(String id);
  Future<void> settleTransaction(String id);
  Future<void> unsettleTransaction(String id);
  Future<void> settleAllForFriend(String friendId);
  Future<void> deleteTransactionsByFriend(String friendId);
  Future<void> replaceAll(List<Transaction> transactions);
  Future<void> clearAll();
  Stream<List<Transaction>> watchTransactions([
    FilterCriteria? filter,
    Map<String, String>? friendNames,
  ]);
}
