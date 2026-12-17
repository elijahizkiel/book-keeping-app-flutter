import 'dart:convert';

import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/data/models/friend_model.dart';
import 'package:bookkeeping_app/data/models/transaction_model.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';

class DataExportService {
  final ExportWriter _writer;

  const DataExportService(this._writer);

  /// Escapes a CSV field according to RFC 4180.
  static String escapeCsvField(String value) {
    final needsQuotes =
        value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  String generateTransactionsCsv(
    List<Transaction> transactions, {
    Map<String, String> friendNames = const {},
    AppDateFormatPreference dateFormat = AppDateFormatPreference.iso,
    String currencyCode = 'USD',
    String currencySymbol = '\$',
  }) {
    final buffer = StringBuffer();
    buffer.writeln(
      'ID,Date,Friend,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes',
    );

    for (final tx in transactions) {
      final friendName = friendNames[tx.friendId] ?? tx.friendId;
      final dateStr = DateFormatter.formatFull(tx.date, format: dateFormat);
      final directionStr = tx.direction == TransactionDirection.owedToUser
          ? 'Owed to you'
          : 'You owe';
      final statusStr = tx.isSettled ? 'Settled' : 'Pending';
      final txCurrencyCode = tx.resolveCurrencyCode(currencyCode);
      final fallbackSymbol = txCurrencyCode == currencyCode
          ? currencySymbol
          : AppStrings.currencyForCode(txCurrencyCode).symbol;
      final txCurrencySymbol = tx.resolveCurrencySymbol(fallbackSymbol);
      final amountFormatted = MoneyFormatter.format(
        tx.amountMinor,
        currencyCode: txCurrencyCode,
        symbol: txCurrencySymbol,
      );

      final row = [
        tx.id,
        dateStr,
        friendName,
        tx.description,
        tx.category,
        directionStr,
        statusStr,
        txCurrencyCode,
        tx.amountMinor.toString(),
        amountFormatted,
        tx.notes ?? '',
      ].map(escapeCsvField).join(',');

      buffer.writeln(row);
    }

    return buffer.toString();
  }

  String generateFullBackupJson({
    required List<Friend> friends,
    required List<Transaction> transactions,
    required UserPreferences preferences,
    DateTime? exportedAt,
  }) {
    final payload = {
      'schemaVersion': 1,
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'preferences': {
        'hasCompletedOnboarding': preferences.hasCompletedOnboarding,
        'themePreference': preferences.themePreference.name,
        'currencyCode': preferences.currencyCode,
        'currencySymbol': preferences.currencySymbol,
        'userName': preferences.userName,
        'userEmail': preferences.userEmail,
        'userPhone': preferences.userPhone,
        'userBankAccounts': preferences.userBankAccounts
            .map((a) => a.toJson())
            .toList(),
        'dateFormatPreference': preferences.dateFormatPreference.name,
        'localeCode': preferences.localeCode,
        'localStoragePermissionAcknowledged':
            preferences.localStoragePermissionAcknowledged,
        'hideNetBalance': preferences.hideNetBalance,
        'hideCreditBalance': preferences.hideCreditBalance,
        'hideDebtBalance': preferences.hideDebtBalance,
      },
      'friends': friends.map(FriendModel.toJson).toList(),
      'transactions': transactions.map(TransactionModel.toJson).toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<ExportResult> exportTransactionsCsv({
    required List<Transaction> transactions,
    Map<String, String> friendNames = const {},
    AppDateFormatPreference dateFormat = AppDateFormatPreference.iso,
    String currencyCode = 'USD',
    String currencySymbol = '\$',
    String? fileName,
  }) async {
    try {
      final csv = generateTransactionsCsv(
        transactions,
        friendNames: friendNames,
        dateFormat: dateFormat,
        currencyCode: currencyCode,
        currencySymbol: currencySymbol,
      );
      final targetName =
          fileName ??
          'bookkeeping_transactions_${DateTime.now().millisecondsSinceEpoch}.csv';
      return await _writer.writeExport(
        fileName: targetName,
        content: csv,
        mimeType: 'text/csv',
      );
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to export CSV: $e');
    }
  }

  Future<ExportResult> exportFullBackupJson({
    required List<Friend> friends,
    required List<Transaction> transactions,
    required UserPreferences preferences,
    String? fileName,
  }) async {
    try {
      final jsonContent = generateFullBackupJson(
        friends: friends,
        transactions: transactions,
        preferences: preferences,
      );
      final targetName =
          fileName ??
          'bookkeeping_backup_${DateTime.now().millisecondsSinceEpoch}.json';
      return await _writer.writeExport(
        fileName: targetName,
        content: jsonContent,
        mimeType: 'application/json',
      );
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to export JSON backup: $e');
    }
  }
}
