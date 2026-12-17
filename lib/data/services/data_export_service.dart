import 'dart:convert';
import 'dart:math' as math;

import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/data/models/friend_model.dart';
import 'package:bookkeeping_app/data/models/transaction_model.dart';
import 'package:bookkeeping_app/domain/entities/data_transfer.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';

class DataExportService {
  static const String markdownFormatVersion = 'BookKeeping-Markdown-v1';

  final ExportWriter _writer;

  const DataExportService(this._writer);

  /// Escapes a Markdown table cell so backslashes, pipes, and newlines never
  /// corrupt table structure.
  static String escapeMarkdownCell(String value) {
    return value
        .replaceAll('\\', '\\\\')
        .replaceAll('|', '\\|')
        .replaceAll('\r\n', '<br>')
        .replaceAll('\n', '<br>')
        .replaceAll('\r', '<br>');
  }

  /// Builds a deterministic, collision-resistant CSV file name for [friend].
  static String buildIndividualCsvFileName(Friend friend) {
    return _buildIndividualCsvFileNameFromParts(friend.name, friend.id);
  }

  static String _buildIndividualCsvFileNameFromParts(String name, String id) {
    final slug = _slugify(name);
    final idToken = _sanitizeIdToken(id);
    return 'bookkeeping_friend_${slug}_$idToken.csv';
  }

  static String _slugify(String value) {
    final slug = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return slug.isEmpty ? 'friend' : slug;
  }

  static String _sanitizeIdToken(String rawId) {
    final sanitized = rawId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (sanitized.isEmpty) {
      return 'id_${_fnv1aHex(rawId)}';
    }
    if (sanitized.length > 48) {
      return '${sanitized.substring(0, 39)}_${_fnv1aHex(rawId)}';
    }
    return sanitized;
  }

  /// 32-bit FNV-1a hash split into 16-bit halves so multiplication stays well
  /// below JS's 2^53 safe integer limit across both VM and Web targets.
  static String _fnv1aHex(String input) {
    var hash = 0x811c9dc5;
    const prime = 0x01000193;
    for (final unit in utf8.encode(input)) {
      hash ^= unit;
      final lo = hash & 0xFFFF;
      final hi = (hash >> 16) & 0xFFFF;
      hash = ((lo * prime) + (((hi * prime) & 0xFFFF) << 16)) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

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

  /// Generates a Schema v1 JSON payload scoped to a single [friend].
  String generateFriendBackupJson({
    required Friend friend,
    required List<Transaction> transactions,
    DateTime? exportedAt,
  }) {
    final friendTxs = transactions
        .where((tx) => tx.friendId == friend.id)
        .toList();
    final payload = {
      'schemaVersion': 1,
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'scope': 'friend',
      'friends': [FriendModel.toJson(friend)],
      'transactions': friendTxs.map(TransactionModel.toJson).toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Exports a Schema v1 JSON payload scoped to a single [friend].
  Future<ExportResult> exportFriendBackupJson({
    required Friend friend,
    required List<Transaction> transactions,
    String? fileName,
  }) async {
    try {
      final jsonContent = generateFriendBackupJson(
        friend: friend,
        transactions: transactions,
      );
      final targetName =
          fileName ??
          'bookkeeping_friend_${_slugify(friend.name)}_${_sanitizeIdToken(friend.id)}_${DateTime.now().millisecondsSinceEpoch}.json';
      return await _writer.writeExport(
        fileName: targetName,
        content: jsonContent,
        mimeType: 'application/json',
      );
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to export friend JSON backup: $e');
    }
  }

  /// Generates properly tabulated Markdown containing `## Friends` and
  /// `## Transactions` tables aligned across all header, separator, and data rows.
  String generateTabulatedMarkdown({
    required List<Friend> friends,
    required List<Transaction> transactions,
    Friend? scopeFriend,
    String currencyCode = 'USD',
    String currencySymbol = '\$',
    DateTime? exportedAt,
  }) {
    final effectiveFriends = scopeFriend != null ? [scopeFriend] : friends;
    final effectiveTransactions = scopeFriend != null
        ? transactions.where((t) => t.friendId == scopeFriend.id).toList()
        : transactions;
    final friendNames = {for (final f in effectiveFriends) f.id: f.name};

    final buffer = StringBuffer();
    if (scopeFriend != null) {
      buffer.writeln('# BookKeeping Export — ${scopeFriend.name}');
    } else {
      buffer.writeln('# BookKeeping Export');
    }
    buffer.writeln();
    buffer.writeln('- Format: $markdownFormatVersion');
    buffer.writeln('- Scope: ${scopeFriend != null ? 'friend' : 'full'}');
    buffer.writeln(
      '- Exported: ${(exportedAt ?? DateTime.now()).toUtc().toIso8601String()}',
    );
    buffer.writeln();

    buffer.writeln('## Friends');
    buffer.writeln();
    final friendHeaders = const [
      'ID',
      'Name',
      'Email',
      'Phone',
      'Bank Accounts',
      'Created At',
    ];
    final friendRows = effectiveFriends.map((f) {
      final accountsStr = f.bankAccounts
          .map((a) => '${a.bankName}: ${a.accountNumber}')
          .join('; ');
      return [
        f.id,
        f.name,
        f.email ?? '',
        f.phone ?? '',
        accountsStr,
        f.createdAt.toUtc().toIso8601String(),
      ];
    }).toList();
    _writeMarkdownTable(buffer, friendHeaders, friendRows);
    buffer.writeln();

    buffer.writeln('## Transactions');
    buffer.writeln();
    final txHeaders = const [
      'ID',
      'Date',
      'Friend ID',
      'Friend',
      'Description',
      'Category',
      'Direction',
      'Status',
      'Currency',
      'Amount Minor',
      'Amount',
      'Notes',
    ];
    final txRows = effectiveTransactions.map((tx) {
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
      return [
        tx.id,
        tx.date.toUtc().toIso8601String(),
        tx.friendId,
        friendNames[tx.friendId] ?? tx.friendId,
        tx.description,
        tx.category,
        tx.direction == TransactionDirection.owedToUser
            ? 'Owed to you'
            : 'You owe',
        tx.isSettled ? 'Settled' : 'Pending',
        txCurrencyCode,
        tx.amountMinor.toString(),
        amountFormatted,
        tx.notes ?? '',
      ];
    }).toList();
    _writeMarkdownTable(
      buffer,
      txHeaders,
      txRows,
      rightAlignColumns: const {9, 10},
    );

    return buffer.toString();
  }

  void _writeMarkdownTable(
    StringBuffer buffer,
    List<String> headers,
    List<List<String>> rawRows, {
    Set<int> rightAlignColumns = const {},
  }) {
    final colCount = headers.length;
    final escapedHeaders = headers.map(escapeMarkdownCell).toList();
    final escapedRows = rawRows
        .map((r) => r.map(escapeMarkdownCell).toList())
        .toList();

    final widths = List<int>.generate(colCount, (c) {
      var w = math.max(3, escapedHeaders[c].length);
      for (final row in escapedRows) {
        if (row[c].length > w) {
          w = row[c].length;
        }
      }
      return w;
    });

    String formatRow(List<String> cells) {
      final padded = List<String>.generate(colCount, (c) {
        return rightAlignColumns.contains(c)
            ? cells[c].padLeft(widths[c])
            : cells[c].padRight(widths[c]);
      });
      return '| ${padded.join(' | ')} |';
    }

    final separatorCells = List<String>.generate(colCount, (c) {
      return rightAlignColumns.contains(c)
          ? '${'-' * (widths[c] - 1)}:'
          : '-' * widths[c];
    });

    buffer.writeln(formatRow(escapedHeaders));
    buffer.writeln('| ${separatorCells.join(' | ')} |');
    for (final row in escapedRows) {
      buffer.writeln(formatRow(row));
    }
  }

  /// Exports tabulated Markdown via [ExportWriter].
  Future<ExportResult> exportTabulatedMarkdown({
    required List<Friend> friends,
    required List<Transaction> transactions,
    Friend? scopeFriend,
    String currencyCode = 'USD',
    String currencySymbol = '\$',
    String? fileName,
  }) async {
    try {
      final markdown = generateTabulatedMarkdown(
        friends: friends,
        transactions: transactions,
        scopeFriend: scopeFriend,
        currencyCode: currencyCode,
        currencySymbol: currencySymbol,
      );
      final targetName =
          fileName ??
          (scopeFriend != null
              ? 'bookkeeping_friend_${_slugify(scopeFriend.name)}_${_sanitizeIdToken(scopeFriend.id)}_${DateTime.now().millisecondsSinceEpoch}.md'
              : 'bookkeeping_ledger_${DateTime.now().millisecondsSinceEpoch}.md');
      return await _writer.writeExport(
        fileName: targetName,
        content: markdown,
        mimeType: 'text/markdown',
      );
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to export Markdown: $e');
    }
  }

  /// Generates 1 rectangular 16-column RFC 4180 CSV file per individual
  /// (friend or orphan `friendId` group).
  List<CsvExportFile> generatePerIndividualCsvs({
    required List<Friend> friends,
    required List<Transaction> transactions,
    Friend? scopeFriend,
    String currencyCode = 'USD',
    String currencySymbol = '\$',
  }) {
    if (scopeFriend == null && friends.isEmpty && transactions.isEmpty) {
      throw const ValidationFailure(AppStrings.noDataToExport);
    }

    final targetFriends = scopeFriend != null ? [scopeFriend] : friends;
    final knownFriendIds = {for (final f in targetFriends) f.id};

    final txsByFriend = <String, List<Transaction>>{};
    for (final tx in transactions) {
      if (scopeFriend != null && tx.friendId != scopeFriend.id) continue;
      txsByFriend.putIfAbsent(tx.friendId, () => []).add(tx);
    }

    final orphanFriendIds = <String>[];
    if (scopeFriend == null) {
      for (final friendId in txsByFriend.keys) {
        if (!knownFriendIds.contains(friendId)) {
          orphanFriendIds.add(friendId);
        }
      }
    }

    final usedFileNamesLower = <String>{};
    final output = <CsvExportFile>[];

    String allocateUniqueFileName(String candidate) {
      if (usedFileNamesLower.add(candidate.toLowerCase())) {
        return candidate;
      }
      final stem = candidate.endsWith('.csv')
          ? candidate.substring(0, candidate.length - 4)
          : candidate;
      var suffix = 2;
      while (true) {
        final next = '${stem}_$suffix.csv';
        if (usedFileNamesLower.add(next.toLowerCase())) {
          return next;
        }
        suffix++;
      }
    }

    String buildCsvContent({
      Friend? friend,
      required String friendId,
      required String friendName,
      required List<Transaction> friendTransactions,
    }) {
      final sortedTxs = List<Transaction>.from(friendTransactions)
        ..sort((a, b) => b.date.compareTo(a.date));

      final buffer = StringBuffer();
      buffer.writeln(
        'RecordType,ID,Date,FriendID,FriendName,Email,Phone,BankAccounts,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes',
      );

      if (friend != null) {
        final bankAccountsStr = friend.bankAccounts
            .map((a) => '${a.bankName}: ${a.accountNumber}')
            .join('; ');
        final friendRow = [
          'FRIEND',
          friend.id,
          friend.createdAt.toUtc().toIso8601String(),
          friend.id,
          friend.name,
          friend.email ?? '',
          friend.phone ?? '',
          bankAccountsStr,
          '',
          '',
          '',
          '',
          '',
          '',
          '',
          '',
        ].map(escapeCsvField).join(',');
        buffer.writeln(friendRow);
      }

      for (final tx in sortedTxs) {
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
        final directionStr = tx.direction == TransactionDirection.owedToUser
            ? 'Owed to you'
            : 'You owe';
        final statusStr = tx.isSettled ? 'Settled' : 'Pending';

        final txRow = [
          'TRANSACTION',
          tx.id,
          tx.date.toUtc().toIso8601String(),
          tx.friendId,
          friendName,
          '',
          '',
          '',
          tx.description,
          tx.category,
          directionStr,
          statusStr,
          txCurrencyCode,
          tx.amountMinor.toString(),
          amountFormatted,
          tx.notes ?? '',
        ].map(escapeCsvField).join(',');
        buffer.writeln(txRow);
      }

      return buffer.toString();
    }

    for (final friend in targetFriends) {
      final baseName = buildIndividualCsvFileName(friend);
      final uniqueName = allocateUniqueFileName(baseName);
      final content = buildCsvContent(
        friend: friend,
        friendId: friend.id,
        friendName: friend.name,
        friendTransactions: txsByFriend[friend.id] ?? const [],
      );
      output.add(
        CsvExportFile(
          fileName: uniqueName,
          content: content,
          friendId: friend.id,
          friendName: friend.name,
        ),
      );
    }

    for (final orphanId in orphanFriendIds) {
      final baseName = _buildIndividualCsvFileNameFromParts(orphanId, orphanId);
      final uniqueName = allocateUniqueFileName(baseName);
      final content = buildCsvContent(
        friend: null,
        friendId: orphanId,
        friendName: orphanId,
        friendTransactions: txsByFriend[orphanId] ?? const [],
      );
      output.add(
        CsvExportFile(
          fileName: uniqueName,
          content: content,
          friendId: orphanId,
          friendName: orphanId,
        ),
      );
    }

    return output;
  }

  /// Exports separate per-individual CSV files via [ExportWriter].
  Future<BatchExportResult> exportPerIndividualCsvs({
    required List<Friend> friends,
    required List<Transaction> transactions,
    Friend? scopeFriend,
    String currencyCode = 'USD',
    String currencySymbol = '\$',
  }) async {
    try {
      final files = generatePerIndividualCsvs(
        friends: friends,
        transactions: transactions,
        scopeFriend: scopeFriend,
        currencyCode: currencyCode,
        currencySymbol: currencySymbol,
      );

      final results = <ExportResult>[];
      for (final file in files) {
        final result = await _writer.writeExport(
          fileName: file.fileName,
          content: file.content,
          mimeType: 'text/csv',
        );
        results.add(result);
      }

      final allSucceeded =
          results.isNotEmpty && results.every((r) => r.success);
      final message = allSucceeded
          ? 'Exported ${results.length} individual CSV file${results.length == 1 ? '' : 's'}!'
          : results
                .firstWhere(
                  (r) => !r.success,
                  orElse: () => const ExportResult(
                    success: false,
                    message: AppStrings.exportFailure,
                  ),
                )
                .message;

      return BatchExportResult(files: results, message: message);
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to export individual CSV files: $e');
    }
  }
}
