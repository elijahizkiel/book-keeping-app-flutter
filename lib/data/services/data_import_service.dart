import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/core/utils/money.dart';
import 'package:bookkeeping_app/core/utils/validators.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/data_transfer.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/repositories/friends_repository.dart';
import 'package:bookkeeping_app/domain/repositories/transactions_repository.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';

class DataImportService {
  static const int maxSafeMinorUnits = 0x1FFFFFFFFFFFFF;
  static const String _inferredFriendPrefix = '__inferred__:';

  final Uuid _uuid;

  const DataImportService({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  static String _stripBom(String input) {
    return input.startsWith('\uFEFF') ? input.substring(1) : input;
  }

  /// Detects the import format from [files] and optional explicit [format].
  DataTransferFormat detectFormat(
    List<ImportedFilePayload> files, {
    DataTransferFormat format = DataTransferFormat.auto,
  }) {
    if (files.isEmpty) {
      throw const ValidationFailure('No import data provided');
    }

    if (format != DataTransferFormat.auto) {
      if ((format == DataTransferFormat.json ||
              format == DataTransferFormat.markdown) &&
          files.length > 1) {
        throw const ValidationFailure(
          'Multiple files are only supported for CSV import.',
        );
      }
      return format;
    }

    if (files.length > 1) {
      for (final file in files) {
        final lowerName = file.fileName.trim().toLowerCase();
        if (lowerName.endsWith('.json') ||
            lowerName.endsWith('.md') ||
            lowerName.endsWith('.markdown')) {
          throw const ValidationFailure(
            'Multiple files are only supported for CSV import.',
          );
        }
        final trimmed = _stripBom(file.content).trim();
        if (trimmed.isEmpty) {
          throw ValidationFailure('Import file "${file.fileName}" is empty');
        }
        if (trimmed.startsWith('{') ||
            trimmed.startsWith('[') ||
            _looksLikeMarkdownTable(trimmed)) {
          throw const ValidationFailure(
            'Multiple files are only supported for CSV import.',
          );
        }
        if (!_looksLikeCsv(trimmed)) {
          throw const ValidationFailure(
            'Multiple files are only supported for CSV import.',
          );
        }
      }
      return DataTransferFormat.csv;
    }

    final payload = files.first;
    final trimmed = _stripBom(payload.content).trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure('Import content is empty');
    }

    final lowerName = payload.fileName.trim().toLowerCase();
    if (lowerName.endsWith('.json')) {
      if (trimmed.startsWith('[')) {
        throw const ValidationFailure('Expected JSON backup object {...}');
      }
      return DataTransferFormat.json;
    }
    if (lowerName.endsWith('.md') || lowerName.endsWith('.markdown')) {
      return DataTransferFormat.markdown;
    }
    if (lowerName.endsWith('.csv')) {
      return DataTransferFormat.csv;
    }

    if (trimmed.startsWith('[')) {
      throw const ValidationFailure('Expected JSON backup object {...}');
    }
    if (trimmed.startsWith('{')) {
      return DataTransferFormat.json;
    }
    if (_looksLikeMarkdownTable(trimmed)) {
      return DataTransferFormat.markdown;
    }
    if (_looksLikeCsv(trimmed)) {
      return DataTransferFormat.csv;
    }

    throw const ValidationFailure('Unsupported or unrecognized import format');
  }

  /// Parses [files] according to [format] (or auto-detection) into an in-memory
  /// [ParsedImportBundle] without mutating repositories.
  ParsedImportBundle parsePayloads(
    List<ImportedFilePayload> files, {
    DataTransferFormat format = DataTransferFormat.auto,
  }) {
    final resolvedFormat = detectFormat(files, format: format);
    switch (resolvedFormat) {
      case DataTransferFormat.json:
        return parseJson(files.first.content);
      case DataTransferFormat.markdown:
        return parseTabulatedMarkdown(files.first.content);
      case DataTransferFormat.csv:
        return parseCsvFiles(files);
      case DataTransferFormat.auto:
        throw const ValidationFailure(
          'Unsupported or unrecognized import format',
        );
    }
  }

  /// Parses and validates Schema v1 JSON backup text.
  ParsedImportBundle parseJson(String raw) {
    final trimmed = _stripBom(raw).trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure('JSON import content is empty');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException {
      throw const ValidationFailure('Invalid JSON format');
    }

    if (decoded is List) {
      throw const ValidationFailure('Expected JSON backup object {...}');
    }
    if (decoded is! Map) {
      throw const ValidationFailure('Invalid JSON backup structure');
    }

    final map = Map<String, dynamic>.from(decoded);
    if (map.containsKey('schemaVersion') && map['schemaVersion'] != null) {
      final version = map['schemaVersion'];
      if (version is! int || version != 1) {
        throw ValidationFailure('Unsupported JSON schema version: $version');
      }
    }

    final hasFriendsKey = map.containsKey('friends');
    final hasTransactionsKey = map.containsKey('transactions');
    if (!hasFriendsKey && !hasTransactionsKey) {
      throw const ValidationFailure(
        'JSON backup must contain "friends" and/or "transactions"',
      );
    }

    final friends = <Friend>[];
    if (hasFriendsKey && map['friends'] != null) {
      final rawFriends = map['friends'];
      if (rawFriends is! List) {
        throw const ValidationFailure('"friends" must be a JSON array');
      }
      for (var i = 0; i < rawFriends.length; i++) {
        final item = rawFriends[i];
        if (item is! Map) {
          throw ValidationFailure('Invalid friend entry at index $i');
        }
        friends.add(_parseJsonFriend(Map<String, dynamic>.from(item), i));
      }
    }

    final transactions = <Transaction>[];
    if (hasTransactionsKey && map['transactions'] != null) {
      final rawTxs = map['transactions'];
      if (rawTxs is! List) {
        throw const ValidationFailure('"transactions" must be a JSON array');
      }
      for (var i = 0; i < rawTxs.length; i++) {
        final item = rawTxs[i];
        if (item is! Map) {
          throw ValidationFailure('Invalid transaction entry at index $i');
        }
        transactions.add(
          _parseJsonTransaction(Map<String, dynamic>.from(item), i),
        );
      }
    }

    if (friends.isEmpty && transactions.isEmpty) {
      throw const ValidationFailure(
        'JSON backup contains no friends or transactions',
      );
    }

    return ParsedImportBundle(
      detectedFormat: DataTransferFormat.json,
      friends: friends,
      transactions: transactions,
    );
  }

  Friend _parseJsonFriend(Map<String, dynamic> json, int index) {
    final idRaw = json['id'];
    if (idRaw is! String || idRaw.trim().isEmpty) {
      throw ValidationFailure('Friend at index $index is missing a valid "id"');
    }
    final id = idRaw.trim();

    final nameRaw = json['name'];
    if (nameRaw is! String) {
      throw ValidationFailure('Friend "$id" is missing a valid "name"');
    }
    final nameErr = Validators.validateFriendName(nameRaw);
    if (nameErr != null) {
      throw ValidationFailure('Friend "$id": $nameErr');
    }
    final name = nameRaw.trim();

    final email = _optionalValidatedString(
      json['email'],
      label: 'Friend "$name" email',
      validator: Validators.validateEmail,
    );
    final phone = _optionalValidatedString(
      json['phone'],
      label: 'Friend "$name" phone',
      validator: Validators.validatePhone,
    );

    final avatarRaw = json['avatarUrl'];
    String? avatarUrl;
    if (avatarRaw != null) {
      if (avatarRaw is! String) {
        throw ValidationFailure('Friend "$name" has invalid avatarUrl');
      }
      final trimmedAvatar = avatarRaw.trim();
      avatarUrl = trimmedAvatar.isEmpty ? null : trimmedAvatar;
    }

    final bankAccounts = <BankAccount>[];
    final rawAccounts = json['bankAccounts'];
    if (rawAccounts != null) {
      if (rawAccounts is! List) {
        throw ValidationFailure('Friend "$name" bankAccounts must be an array');
      }
      for (final rawAcc in rawAccounts) {
        if (rawAcc is! Map) {
          throw ValidationFailure('Friend "$name" has invalid bank account');
        }
        final accMap = Map<String, dynamic>.from(rawAcc);
        final bankNameRaw = accMap['bankName'];
        final accNumRaw = accMap['accountNumber'];
        if (bankNameRaw is! String || accNumRaw is! String) {
          throw ValidationFailure(
            'Friend "$name" bank account requires bankName and accountNumber',
          );
        }
        final bankErr = Validators.validateBankName(bankNameRaw);
        if (bankErr != null) {
          throw ValidationFailure('Friend "$name" bank account: $bankErr');
        }
        final numErr = Validators.validateAccountNumber(accNumRaw);
        if (numErr != null) {
          throw ValidationFailure('Friend "$name" bank account: $numErr');
        }
        final accIdRaw = accMap['id'];
        final accId = (accIdRaw is String && accIdRaw.trim().isNotEmpty)
            ? accIdRaw.trim()
            : _uuid.v4();
        bankAccounts.add(
          BankAccount(
            id: accId,
            bankName: bankNameRaw.trim(),
            accountNumber: accNumRaw.trim(),
          ),
        );
      }
    }

    final createdAtRaw = json['createdAt'];
    if (createdAtRaw is! String || createdAtRaw.trim().isEmpty) {
      throw ValidationFailure('Friend "$name" is missing createdAt');
    }
    final createdAt = _parseIsoDateTime(
      createdAtRaw,
      fieldLabel: 'Friend "$name" createdAt',
    );

    return Friend(
      id: id,
      name: name,
      email: email,
      phone: phone,
      avatarUrl: avatarUrl,
      bankAccounts: bankAccounts,
      createdAt: createdAt,
    );
  }

  Transaction _parseJsonTransaction(Map<String, dynamic> json, int index) {
    final idRaw = json['id'];
    if (idRaw is! String || idRaw.trim().isEmpty) {
      throw ValidationFailure(
        'Transaction at index $index is missing a valid "id"',
      );
    }
    final id = idRaw.trim();

    final friendIdRaw = json['friendId'];
    if (friendIdRaw is! String || friendIdRaw.trim().isEmpty) {
      throw ValidationFailure('Transaction "$id" is missing "friendId"');
    }
    final friendId = friendIdRaw.trim();

    final descRaw = json['description'];
    if (descRaw is! String) {
      throw ValidationFailure('Transaction "$id" is missing "description"');
    }
    final descErr = Validators.validateDescription(descRaw);
    if (descErr != null) {
      throw ValidationFailure('Transaction "$id": $descErr');
    }
    final description = descRaw.trim();

    final amountRaw = json['amountMinor'];
    if (amountRaw is! int) {
      throw ValidationFailure(
        'Transaction "$id" amountMinor must be an integer',
      );
    }
    if (amountRaw <= 0 || amountRaw > maxSafeMinorUnits) {
      throw ValidationFailure(
        'Transaction "$id" amountMinor must be between 1 and $maxSafeMinorUnits',
      );
    }

    final direction = _parseDirection(json['direction']);
    final status = _parseStatus(json['status']);

    final categoryRaw = json['category'];
    var category = 'General';
    if (categoryRaw != null) {
      if (categoryRaw is! String) {
        throw ValidationFailure('Transaction "$id" category must be a string');
      }
      if (categoryRaw.trim().isNotEmpty) {
        category = categoryRaw.trim();
      }
    }

    String? currencyCode;
    final rawCode = json['currencyCode'];
    if (rawCode != null) {
      if (rawCode is! String) {
        throw ValidationFailure(
          'Transaction "$id" currencyCode must be a string',
        );
      }
      final trimmed = rawCode.trim().toUpperCase();
      if (trimmed.isNotEmpty) currencyCode = trimmed;
    }

    String? currencySymbol;
    final rawSymbol = json['currencySymbol'];
    if (rawSymbol != null) {
      if (rawSymbol is! String) {
        throw ValidationFailure(
          'Transaction "$id" currencySymbol must be a string',
        );
      }
      final trimmed = rawSymbol.trim();
      if (trimmed.isNotEmpty) currencySymbol = trimmed;
    }

    final dateRaw = json['date'];
    if (dateRaw is! String || dateRaw.trim().isEmpty) {
      throw ValidationFailure('Transaction "$id" is missing date');
    }
    final date = _parseIsoDateTime(
      dateRaw,
      fieldLabel: 'Transaction "$id" date',
    );

    final createdAtRaw = json['createdAt'];
    if (createdAtRaw is! String || createdAtRaw.trim().isEmpty) {
      throw ValidationFailure('Transaction "$id" is missing createdAt');
    }
    final createdAt = _parseIsoDateTime(
      createdAtRaw,
      fieldLabel: 'Transaction "$id" createdAt',
    );

    DateTime? updatedAt;
    final updatedAtRaw = json['updatedAt'];
    if (updatedAtRaw != null) {
      if (updatedAtRaw is! String || updatedAtRaw.trim().isEmpty) {
        throw ValidationFailure('Transaction "$id" has invalid updatedAt');
      }
      updatedAt = _parseIsoDateTime(
        updatedAtRaw,
        fieldLabel: 'Transaction "$id" updatedAt',
      );
    }

    String? notes;
    final notesRaw = json['notes'];
    if (notesRaw != null) {
      if (notesRaw is! String) {
        throw ValidationFailure('Transaction "$id" notes must be a string');
      }
      notes = notesRaw.isEmpty ? null : notesRaw;
    }

    return Transaction(
      id: id,
      friendId: friendId,
      description: description,
      amountMinor: amountRaw,
      direction: direction,
      status: status,
      category: category,
      currencyCode: currencyCode,
      currencySymbol: currencySymbol,
      date: date,
      notes: notes,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Parses and validates tabulated Markdown text containing `## Friends` and/or
  /// `## Transactions` tables (or standalone header-matched tables).
  ParsedImportBundle parseTabulatedMarkdown(String raw) {
    final trimmed = _stripBom(raw).trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure('Markdown import content is empty');
    }

    final lines = trimmed.split(RegExp(r'\r\n|\n|\r'));
    final friends = <Friend>[];
    final transactions = <Transaction>[];
    final inferredFriendNames = <String, String>{};

    String? currentSection;
    var parsedTableCount = 0;
    var i = 0;

    while (i < lines.length) {
      final line = lines[i].trim();
      if (line.startsWith('##')) {
        final heading = line.replaceFirst(RegExp(r'^#+\s*'), '').trim();
        final lower = heading.toLowerCase();
        if (lower == 'friends') {
          currentSection = 'friends';
        } else if (lower == 'transactions') {
          currentSection = 'transactions';
        } else {
          currentSection = null;
        }
        i++;
        continue;
      }

      if (!line.startsWith('|')) {
        i++;
        continue;
      }

      final headers = _parseMarkdownRow(line);
      if (i + 1 >= lines.length || !lines[i + 1].trim().startsWith('|')) {
        throw const ValidationFailure(
          'Malformed Markdown table: missing separator row',
        );
      }

      final separatorCells = _parseMarkdownRow(lines[i + 1].trim());
      if (separatorCells.length != headers.length) {
        throw const ValidationFailure(
          'Malformed Markdown table: separator column count mismatch',
        );
      }
      final sepPattern = RegExp(r'^:?-{3,}:?$');
      for (final cell in separatorCells) {
        if (!sepPattern.hasMatch(cell.trim())) {
          throw ValidationFailure(
            'Malformed Markdown table separator cell: "$cell"',
          );
        }
      }

      final tableKind = _identifyMarkdownTableKind(
        headers,
        sectionHint: currentSection,
      );
      parsedTableCount++;

      final headerMap = _buildHeaderIndexMap(headers);
      i += 2;

      while (i < lines.length) {
        final rowLine = lines[i].trim();
        if (!rowLine.startsWith('|')) break;

        final cells = _parseMarkdownRow(rowLine);
        if (cells.length != headers.length) {
          throw ValidationFailure(
            'Inconsistent Markdown table column count on line ${i + 1}',
          );
        }

        if (tableKind == _MarkdownTableKind.friends) {
          friends.add(_parseFriendTableRow(cells, headerMap));
        } else {
          final parsed = _parseTransactionTableRow(
            cells,
            headerMap,
            allowInferredFriend: true,
          );
          transactions.add(parsed.transaction);
          if (parsed.inferredFriendName != null) {
            inferredFriendNames[parsed.transaction.friendId] =
                parsed.inferredFriendName!;
          }
        }
        i++;
      }
    }

    if (parsedTableCount == 0) {
      throw const ValidationFailure(
        'No valid tabulated Markdown tables found in input',
      );
    }

    if (friends.isEmpty && transactions.isEmpty) {
      throw const ValidationFailure(
        'Markdown import contains no friends or transactions',
      );
    }

    return ParsedImportBundle(
      detectedFormat: DataTransferFormat.markdown,
      friends: friends,
      transactions: transactions,
      inferredFriendNames: inferredFriendNames,
    );
  }

  /// Parses one or multiple RFC 4180 CSV files (Per-Individual 16-col CSV and/or
  /// Flat Transactions CSV) into a combined [ParsedImportBundle].
  ParsedImportBundle parseCsvFiles(List<ImportedFilePayload> files) {
    if (files.isEmpty) {
      throw const ValidationFailure('No CSV files provided');
    }

    final allFriends = <Friend>[];
    final allTransactions = <Transaction>[];
    final allInferredFriendNames = <String, String>{};

    for (final file in files) {
      final rows = _parseCsvRecords(file.content);
      if (rows.isEmpty) {
        throw ValidationFailure('CSV file "${file.fileName}" is empty');
      }

      final headers = rows.first;
      if (headers.isEmpty) {
        throw ValidationFailure(
          'CSV file "${file.fileName}" is missing header columns',
        );
      }

      for (var r = 1; r < rows.length; r++) {
        if (rows[r].length != headers.length) {
          throw ValidationFailure(
            'CSV file "${file.fileName}" has inconsistent column count on row ${r + 1}',
          );
        }
      }

      final headerMap = _buildHeaderIndexMap(headers);
      if (headerMap.containsKey('recordtype')) {
        _parsePerIndividualCsvRows(
          fileName: file.fileName,
          rows: rows,
          headerMap: headerMap,
          outFriends: allFriends,
          outTransactions: allTransactions,
          outInferredFriendNames: allInferredFriendNames,
        );
      } else {
        _parseFlatTransactionsCsvRows(
          fileName: file.fileName,
          rows: rows,
          headerMap: headerMap,
          outTransactions: allTransactions,
          outInferredFriendNames: allInferredFriendNames,
        );
      }
    }

    if (allFriends.isEmpty && allTransactions.isEmpty) {
      throw const ValidationFailure(
        'CSV import contains no friends or transactions',
      );
    }

    return ParsedImportBundle(
      detectedFormat: DataTransferFormat.csv,
      friends: allFriends,
      transactions: allTransactions,
      inferredFriendNames: allInferredFriendNames,
    );
  }

  void _parsePerIndividualCsvRows({
    required String fileName,
    required List<List<String>> rows,
    required Map<String, int> headerMap,
    required List<Friend> outFriends,
    required List<Transaction> outTransactions,
    required Map<String, String> outInferredFriendNames,
  }) {
    if (!headerMap.containsKey('id') || !headerMap.containsKey('date')) {
      throw ValidationFailure(
        'CSV file "$fileName" is missing required RecordType/ID/Date columns',
      );
    }

    var rowCount = 0;
    for (var r = 1; r < rows.length; r++) {
      final row = rows[r];
      final recordType = _cell(row, headerMap, 'recordtype').toUpperCase();
      if (recordType == 'FRIEND') {
        outFriends.add(_parseFriendTableRow(row, headerMap));
        rowCount++;
      } else if (recordType == 'TRANSACTION') {
        final parsed = _parseTransactionTableRow(
          row,
          headerMap,
          allowInferredFriend: true,
        );
        outTransactions.add(parsed.transaction);
        if (parsed.inferredFriendName != null) {
          outInferredFriendNames[parsed.transaction.friendId] =
              parsed.inferredFriendName!;
        }
        rowCount++;
      } else {
        throw ValidationFailure(
          'CSV file "$fileName" has unknown RecordType "$recordType" on row ${r + 1}',
        );
      }
    }

    if (rowCount == 0) {
      throw ValidationFailure('CSV file "$fileName" contains no data rows');
    }
  }

  void _parseFlatTransactionsCsvRows({
    required String fileName,
    required List<List<String>> rows,
    required Map<String, int> headerMap,
    required List<Transaction> outTransactions,
    required Map<String, String> outInferredFriendNames,
  }) {
    final hasAmountCol =
        headerMap.containsKey('amountminor') ||
        headerMap.containsKey('amountformatted') ||
        headerMap.containsKey('amount');
    if (!headerMap.containsKey('id') ||
        !headerMap.containsKey('date') ||
        !headerMap.containsKey('description') ||
        !hasAmountCol) {
      throw ValidationFailure(
        'CSV file "$fileName" does not have recognized transaction columns',
      );
    }

    if (rows.length <= 1) {
      throw ValidationFailure(
        'CSV file "$fileName" contains headers only with no transactions',
      );
    }

    for (var r = 1; r < rows.length; r++) {
      final parsed = _parseTransactionTableRow(
        rows[r],
        headerMap,
        allowInferredFriend: true,
      );
      outTransactions.add(parsed.transaction);
      if (parsed.inferredFriendName != null) {
        outInferredFriendNames[parsed.transaction.friendId] =
            parsed.inferredFriendName!;
      }
    }
  }

  /// Merges [bundle] into [friendsRepo] and [transactionsRepo] without
  /// discarding pre-existing records. If [targetFriendId] is supplied, guards
  /// and scopes the import to that friend.
  Future<ImportSummary> mergeBundle({
    required ParsedImportBundle bundle,
    required FriendsRepository friendsRepo,
    required TransactionsRepository transactionsRepo,
    String? targetFriendId,
  }) async {
    final existingFriends = await friendsRepo.getFriends();
    final existingTransactions = await transactionsRepo.getTransactions(null);

    Friend? targetFriend;
    if (targetFriendId != null) {
      for (final f in existingFriends) {
        if (f.id == targetFriendId) {
          targetFriend = f;
          break;
        }
      }
      if (targetFriend == null) {
        throw const NotFoundFailure('Friend not found');
      }
    }

    if (targetFriend != null) {
      _validateFriendScopedBundle(
        bundle: bundle,
        targetFriend: targetFriend,
        existingFriends: existingFriends,
      );
    }

    final workingFriends = List<Friend>.from(existingFriends);
    final existingIds = {for (final f in existingFriends) f.id};
    final originalChangedIds = <String>{};
    final originalSeenIds = <String>{};
    final friendIdRemap = <String, String>{};
    final batchSeenIdToNormalizedName = <String, String>{};

    var friendsAdded = 0;

    for (final imported in bundle.friends) {
      final importedId = imported.id.trim();
      final importedNormName = imported.normalizedName;

      if (importedId.isNotEmpty) {
        final prevName = batchSeenIdToNormalizedName[importedId];
        if (prevName != null && prevName != importedNormName) {
          throw ValidationFailure(
            'Conflicting friend records share ID "$importedId"',
          );
        }
        batchSeenIdToNormalizedName[importedId] = importedNormName;
      }

      final matchIndices = _findMatchingFriendIndices(workingFriends, imported);
      if (matchIndices.length > 1) {
        throw ValidationFailure(
          'Imported friend "${imported.name}" conflicts with multiple existing friends',
        );
      }

      if (matchIndices.length == 1) {
        final idx = matchIndices.first;
        final current = workingFriends[idx];
        final merged = _mergeFriendRecords(
          existing: current,
          incoming: imported,
        );

        // Ensure merged email/phone doesn't collide with any other friend.
        final postMergeConflicts = _findMatchingFriendIndices(
          workingFriends,
          merged,
        ).where((otherIdx) => otherIdx != idx).toList();
        if (postMergeConflicts.isNotEmpty) {
          throw ValidationFailure(
            'Merged details for "${current.name}" conflict with another friend',
          );
        }

        workingFriends[idx] = merged;
        if (importedId.isNotEmpty) {
          friendIdRemap[importedId] = current.id;
        }
        if (existingIds.contains(current.id)) {
          originalSeenIds.add(current.id);
          if (_friendRecordChanged(current, merged)) {
            originalChangedIds.add(current.id);
          }
        }
      } else {
        final resolvedId = importedId.isNotEmpty ? importedId : _uuid.v4();
        final newFriend = imported.copyWith(id: resolvedId);
        workingFriends.add(newFriend);
        if (importedId.isNotEmpty) {
          friendIdRemap[importedId] = resolvedId;
        }
        friendsAdded++;
      }
    }

    // Resolve inferred friend names for transactions without explicit Friend rows.
    final earliestDateByInferredKey = <String, DateTime>{};
    for (final tx in bundle.transactions) {
      final existingEarliest = earliestDateByInferredKey[tx.friendId];
      if (existingEarliest == null || tx.date.isBefore(existingEarliest)) {
        earliestDateByInferredKey[tx.friendId] = tx.date;
      }
    }

    for (final tx in bundle.transactions) {
      if (targetFriend != null) {
        friendIdRemap[tx.friendId] = targetFriend.id;
        originalSeenIds.add(targetFriend.id);
        continue;
      }

      if (friendIdRemap.containsKey(tx.friendId)) {
        continue;
      }

      final matchesExistingId = workingFriends.any((f) => f.id == tx.friendId);
      if (matchesExistingId) {
        if (existingIds.contains(tx.friendId)) {
          originalSeenIds.add(tx.friendId);
        }
        continue;
      }

      final rawInferredName =
          bundle.inferredFriendNames[tx.friendId]?.trim() ?? '';
      if (rawInferredName.isEmpty) {
        throw ValidationFailure(
          'Transaction "${tx.description}" references unknown friend "${tx.friendId}"',
        );
      }

      final nameErr = Validators.validateFriendName(rawInferredName);
      if (nameErr != null) {
        throw ValidationFailure(
          'Transaction "${tx.description}" has invalid friend name: $nameErr',
        );
      }

      final normName = rawInferredName.toLowerCase();
      Friend? matchedByName;
      for (final f in workingFriends) {
        if (f.normalizedName == normName) {
          matchedByName = f;
          break;
        }
      }

      if (matchedByName != null) {
        friendIdRemap[tx.friendId] = matchedByName.id;
        if (existingIds.contains(matchedByName.id)) {
          originalSeenIds.add(matchedByName.id);
        }
      } else {
        final newId =
            (tx.friendId.isNotEmpty &&
                !tx.friendId.startsWith(_inferredFriendPrefix))
            ? tx.friendId
            : _uuid.v4();
        final created = Friend(
          id: newId,
          name: rawInferredName,
          createdAt: earliestDateByInferredKey[tx.friendId] ?? tx.date,
        );
        workingFriends.add(created);
        friendIdRemap[tx.friendId] = created.id;
        friendsAdded++;
      }
    }

    // Merge transactions and deduplicate by Transaction.id.
    final validFriendIds = {for (final f in workingFriends) f.id};
    final mergedTransactions = List<Transaction>.from(existingTransactions);
    final seenTxIds = {for (final t in existingTransactions) t.id};

    var transactionsAdded = 0;
    var transactionsSkipped = 0;

    for (final tx in bundle.transactions) {
      final resolvedFriendId = targetFriend != null
          ? targetFriend.id
          : (friendIdRemap[tx.friendId] ?? tx.friendId);

      if (!validFriendIds.contains(resolvedFriendId)) {
        throw ValidationFailure(
          'Transaction "${tx.description}" references unknown friend "$resolvedFriendId"',
        );
      }

      if (seenTxIds.contains(tx.id)) {
        transactionsSkipped++;
        continue;
      }
      seenTxIds.add(tx.id);

      final rawCode = tx.currencyCode?.trim();
      final String? normalizedCode = (rawCode == null || rawCode.isEmpty)
          ? null
          : rawCode.toUpperCase();
      String? resolvedSymbol;
      if (normalizedCode != null) {
        final rawSymbol = tx.currencySymbol?.trim();
        resolvedSymbol = (rawSymbol != null && rawSymbol.isNotEmpty)
            ? rawSymbol
            : AppStrings.currencyForCode(normalizedCode).symbol;
      }

      mergedTransactions.add(
        Transaction(
          id: tx.id,
          friendId: resolvedFriendId,
          description: tx.description,
          amountMinor: tx.amountMinor,
          direction: tx.direction,
          status: tx.status,
          category: tx.category,
          currencyCode: normalizedCode,
          currencySymbol: resolvedSymbol,
          date: tx.date,
          notes: tx.notes,
          createdAt: tx.createdAt,
          updatedAt: tx.updatedAt,
        ),
      );
      transactionsAdded++;
    }

    final friendsMerged = originalChangedIds.length;
    final friendsUnchanged = originalSeenIds
        .difference(originalChangedIds)
        .length;

    // Atomic commit with best-effort rollback on transactions failure.
    await friendsRepo.replaceAll(workingFriends);
    try {
      await transactionsRepo.replaceAll(mergedTransactions);
    } catch (_) {
      await _bestEffortRollbackFriends(friendsRepo, existingFriends);
      rethrow;
    }

    return ImportSummary(
      format: bundle.detectedFormat,
      friendsAdded: friendsAdded,
      friendsMerged: friendsMerged,
      friendsUnchanged: friendsUnchanged,
      transactionsAdded: transactionsAdded,
      transactionsSkipped: transactionsSkipped,
    );
  }

  /// Parses [files] and atomically merges them into local repositories.
  Future<ImportSummary> importPayloads({
    required List<ImportedFilePayload> files,
    DataTransferFormat format = DataTransferFormat.auto,
    required FriendsRepository friendsRepo,
    required TransactionsRepository transactionsRepo,
    String? targetFriendId,
  }) async {
    final bundle = parsePayloads(files, format: format);
    return mergeBundle(
      bundle: bundle,
      friendsRepo: friendsRepo,
      transactionsRepo: transactionsRepo,
      targetFriendId: targetFriendId,
    );
  }

  /// Convenience wrapper for importing pasted text content.
  Future<ImportSummary> importText({
    required String content,
    String fileName = 'pasted.txt',
    DataTransferFormat format = DataTransferFormat.auto,
    required FriendsRepository friendsRepo,
    required TransactionsRepository transactionsRepo,
    String? targetFriendId,
  }) {
    return importPayloads(
      files: [ImportedFilePayload(fileName: fileName, content: content)],
      format: format,
      friendsRepo: friendsRepo,
      transactionsRepo: transactionsRepo,
      targetFriendId: targetFriendId,
    );
  }

  Future<void> _bestEffortRollbackFriends(
    FriendsRepository friendsRepo,
    List<Friend> previousFriends,
  ) async {
    try {
      await friendsRepo.replaceAll(previousFriends);
    } catch (_) {
      // Never mask the primary StorageFailure with a secondary rollback failure.
    }
  }

  void _validateFriendScopedBundle({
    required ParsedImportBundle bundle,
    required Friend targetFriend,
    required List<Friend> existingFriends,
  }) {
    if (bundle.friends.isNotEmpty) {
      // Check distinct friends within the bundle.
      final stagedDistinct = <Friend>[];
      for (final f in bundle.friends) {
        final matches = _findMatchingFriendIndices(stagedDistinct, f);
        if (matches.isEmpty) {
          stagedDistinct.add(f);
        } else if (matches.length > 1) {
          throw const ValidationFailure(
            'Multiple friends detected. Import multi-friend files from Settings > Data Management.',
          );
        }
      }

      if (stagedDistinct.length > 1) {
        throw const ValidationFailure(
          'Multiple friends detected. Import multi-friend files from Settings > Data Management.',
        );
      }

      final imported = stagedDistinct.first;
      if (!_friendsMatch(targetFriend, imported)) {
        throw ValidationFailure(
          'Imported data belongs to "${imported.name}", not "${targetFriend.name}".',
        );
      }
      return;
    }

    // 0 explicit friend rows: inspect inferred friend names and transaction IDs.
    for (final tx in bundle.transactions) {
      final inferredName =
          bundle.inferredFriendNames[tx.friendId]?.trim() ?? '';
      if (inferredName.isNotEmpty) {
        if (inferredName.toLowerCase() != targetFriend.normalizedName &&
            tx.friendId != targetFriend.id) {
          throw ValidationFailure(
            'Imported data belongs to "$inferredName", not "${targetFriend.name}".',
          );
        }
      } else if (tx.friendId != targetFriend.id &&
          !tx.friendId.startsWith(_inferredFriendPrefix)) {
        for (final other in existingFriends) {
          if (other.id == tx.friendId && other.id != targetFriend.id) {
            throw ValidationFailure(
              'Imported data belongs to "${other.name}", not "${targetFriend.name}".',
            );
          }
        }
      }
    }
  }

  bool _friendsMatch(Friend a, Friend b) {
    if (a.id.isNotEmpty && b.id.isNotEmpty && a.id == b.id) return true;
    if (a.normalizedName == b.normalizedName) return true;
    if (a.normalizedEmail != null &&
        b.normalizedEmail != null &&
        a.normalizedEmail == b.normalizedEmail) {
      return true;
    }
    if (a.normalizedPhone != null &&
        b.normalizedPhone != null &&
        a.normalizedPhone == b.normalizedPhone) {
      return true;
    }
    return false;
  }

  List<int> _findMatchingFriendIndices(List<Friend> pool, Friend candidate) {
    final matched = <int>[];
    final candidateId = candidate.id.trim();
    final candidateName = candidate.normalizedName;
    final candidateEmail = candidate.normalizedEmail;
    final candidatePhone = candidate.normalizedPhone;

    for (var i = 0; i < pool.length; i++) {
      final existing = pool[i];
      final idMatch = candidateId.isNotEmpty && existing.id == candidateId;
      final nameMatch = existing.normalizedName == candidateName;
      final emailMatch =
          candidateEmail != null && existing.normalizedEmail == candidateEmail;
      final phoneMatch =
          candidatePhone != null && existing.normalizedPhone == candidatePhone;
      if (idMatch || nameMatch || emailMatch || phoneMatch) {
        matched.add(i);
      }
    }
    return matched;
  }

  Friend _mergeFriendRecords({
    required Friend existing,
    required Friend incoming,
  }) {
    final mergedEmail =
        (existing.email != null && existing.email!.trim().isNotEmpty)
        ? existing.email
        : incoming.email;
    final mergedPhone =
        (existing.phone != null && existing.phone!.trim().isNotEmpty)
        ? existing.phone
        : incoming.phone;
    final mergedAvatar =
        (existing.avatarUrl != null && existing.avatarUrl!.trim().isNotEmpty)
        ? existing.avatarUrl
        : incoming.avatarUrl;

    final mergedAccounts = List<BankAccount>.from(existing.bankAccounts);
    final seenAccountKeys = {
      for (final acc in existing.bankAccounts)
        '${acc.normalizedBankName}\u0000${acc.normalizedAccountNumber}',
    };
    for (final acc in incoming.bankAccounts) {
      final key =
          '${acc.normalizedBankName}\u0000${acc.normalizedAccountNumber}';
      if (seenAccountKeys.add(key)) {
        mergedAccounts.add(acc);
      }
    }

    final earliestCreatedAt = incoming.createdAt.isBefore(existing.createdAt)
        ? incoming.createdAt
        : existing.createdAt;

    return existing.copyWith(
      email: mergedEmail,
      phone: mergedPhone,
      avatarUrl: mergedAvatar,
      bankAccounts: mergedAccounts,
      createdAt: earliestCreatedAt,
    );
  }

  bool _friendRecordChanged(Friend before, Friend after) {
    return before != after || before.createdAt != after.createdAt;
  }

  bool _looksLikeMarkdownTable(String trimmed) {
    final lines = trimmed.split(RegExp(r'\r\n|\n|\r'));
    final sepPattern = RegExp(r'^:?-{3,}:?$');
    for (var i = 0; i + 1 < lines.length; i++) {
      final first = lines[i].trim();
      final second = lines[i + 1].trim();
      if (!first.startsWith('|') || !second.startsWith('|')) continue;
      try {
        final headerCells = _parseMarkdownRow(first);
        final sepCells = _parseMarkdownRow(second);
        if (headerCells.length >= 2 &&
            sepCells.length == headerCells.length &&
            sepCells.every((c) => sepPattern.hasMatch(c.trim()))) {
          return true;
        }
      } catch (_) {
        // Keep scanning subsequent lines.
      }
    }
    return false;
  }

  bool _looksLikeCsv(String trimmed) {
    final lines = trimmed.split(RegExp(r'\r\n|\n|\r'));
    for (final line in lines) {
      final t = line.trim();
      if (t.isEmpty) continue;
      return t.contains(',');
    }
    return false;
  }

  List<String> _parseMarkdownRow(String rawLine) {
    final s = rawLine.trim();
    if (!s.startsWith('|')) {
      throw const ValidationFailure('Malformed Markdown table row');
    }

    final cells = <String>[];
    final current = StringBuffer();
    var closedAtEnd = false;
    var i = 1;

    while (i < s.length) {
      final ch = s[i];
      if (ch == '\\') {
        if (i + 1 < s.length && (s[i + 1] == '\\' || s[i + 1] == '|')) {
          current.write(s[i + 1]);
          i += 2;
          continue;
        }
        current.write('\\');
        i += 1;
        continue;
      }
      if (ch == '|') {
        final cellText = current.toString().trim().replaceAll(
          RegExp(r'<br\s*/?>', caseSensitive: false),
          '\n',
        );
        cells.add(cellText);
        current.clear();
        if (i == s.length - 1) {
          closedAtEnd = true;
        }
        i += 1;
        continue;
      }
      current.write(ch);
      i += 1;
    }

    if (!closedAtEnd || cells.isEmpty) {
      throw const ValidationFailure('Malformed Markdown table row');
    }
    return cells;
  }

  _MarkdownTableKind _identifyMarkdownTableKind(
    List<String> headers, {
    String? sectionHint,
  }) {
    final norm = headers.map(_normalizeHeaderName).toSet();
    final isFriendsSig = norm.contains('id') && norm.contains('name');
    final isTxSig =
        norm.contains('id') &&
        norm.contains('date') &&
        norm.contains('description') &&
        (norm.contains('amountminor') || norm.contains('amount'));

    if (sectionHint == 'friends') {
      if (!isFriendsSig) {
        throw const ValidationFailure(
          'Friends Markdown table is missing required ID or Name column',
        );
      }
      return _MarkdownTableKind.friends;
    }
    if (sectionHint == 'transactions') {
      if (!isTxSig) {
        throw const ValidationFailure(
          'Transactions Markdown table is missing required columns',
        );
      }
      return _MarkdownTableKind.transactions;
    }

    if (isTxSig) return _MarkdownTableKind.transactions;
    if (isFriendsSig) return _MarkdownTableKind.friends;

    throw const ValidationFailure('Unrecognized Markdown table header columns');
  }

  String _normalizeHeaderName(String raw) {
    return raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  Map<String, int> _buildHeaderIndexMap(List<String> headers) {
    final map = <String, int>{};
    for (var i = 0; i < headers.length; i++) {
      final key = _normalizeHeaderName(headers[i]);
      if (key.isNotEmpty) {
        map.putIfAbsent(key, () => i);
      }
    }
    return map;
  }

  String _cell(List<String> row, Map<String, int> headerMap, String key) {
    final idx = headerMap[key];
    if (idx == null || idx < 0 || idx >= row.length) return '';
    return row[idx].trim();
  }

  Friend _parseFriendTableRow(List<String> row, Map<String, int> headerMap) {
    final id = _cell(row, headerMap, 'id');
    if (id.isEmpty) {
      throw const ValidationFailure('Friend row is missing required ID');
    }

    final rawName = headerMap.containsKey('friendname')
        ? _cell(row, headerMap, 'friendname')
        : _cell(row, headerMap, 'name');
    final nameErr = Validators.validateFriendName(rawName);
    if (nameErr != null) {
      throw ValidationFailure('Friend "$id": $nameErr');
    }

    final emailRaw = _cell(row, headerMap, 'email');
    if (emailRaw.isNotEmpty) {
      final emailErr = Validators.validateEmail(emailRaw);
      if (emailErr != null) {
        throw ValidationFailure('Friend "$rawName": $emailErr');
      }
    }

    final phoneRaw = _cell(row, headerMap, 'phone');
    if (phoneRaw.isNotEmpty) {
      final phoneErr = Validators.validatePhone(phoneRaw);
      if (phoneErr != null) {
        throw ValidationFailure('Friend "$rawName": $phoneErr');
      }
    }

    final accountsRaw = _cell(row, headerMap, 'bankaccounts');
    final bankAccounts = _parseBankAccountsCell(
      accountsRaw,
      friendName: rawName,
    );

    final createdAtRaw = headerMap.containsKey('createdat')
        ? _cell(row, headerMap, 'createdat')
        : _cell(row, headerMap, 'date');
    final DateTime createdAt;
    if (createdAtRaw.isEmpty) {
      if (headerMap.containsKey('createdat') || headerMap.containsKey('date')) {
        throw ValidationFailure('Friend "$rawName" is missing Created At date');
      }
      createdAt = DateTime.now().toUtc();
    } else {
      createdAt = _parseStrictDate(createdAtRaw);
    }

    return Friend(
      id: id,
      name: rawName,
      email: emailRaw.isEmpty ? null : emailRaw,
      phone: phoneRaw.isEmpty ? null : phoneRaw,
      bankAccounts: bankAccounts,
      createdAt: createdAt,
    );
  }

  List<BankAccount> _parseBankAccountsCell(
    String raw, {
    required String friendName,
  }) {
    if (raw.trim().isEmpty) return const [];
    final accounts = <BankAccount>[];
    for (final segment in raw.split(';')) {
      final entry = segment.trim();
      if (entry.isEmpty) continue;
      final colonIdx = entry.lastIndexOf(':');
      if (colonIdx <= 0 || colonIdx == entry.length - 1) {
        throw ValidationFailure(
          'Friend "$friendName" has invalid bank account entry: "$entry"',
        );
      }
      final bankName = entry.substring(0, colonIdx).trim();
      final accountNumber = entry.substring(colonIdx + 1).trim();
      final bankErr = Validators.validateBankName(bankName);
      if (bankErr != null) {
        throw ValidationFailure('Friend "$friendName" bank account: $bankErr');
      }
      final numErr = Validators.validateAccountNumber(accountNumber);
      if (numErr != null) {
        throw ValidationFailure('Friend "$friendName" bank account: $numErr');
      }
      accounts.add(
        BankAccount(
          id: _uuid.v4(),
          bankName: bankName,
          accountNumber: accountNumber,
        ),
      );
    }
    return accounts;
  }

  _ParsedRowTransaction _parseTransactionTableRow(
    List<String> row,
    Map<String, int> headerMap, {
    required bool allowInferredFriend,
  }) {
    final id = _cell(row, headerMap, 'id');
    if (id.isEmpty) {
      throw const ValidationFailure('Transaction row is missing required ID');
    }

    final dateRaw = _cell(row, headerMap, 'date');
    final date = _parseStrictDate(dateRaw);

    final description = _cell(row, headerMap, 'description');
    final descErr = Validators.validateDescription(description);
    if (descErr != null) {
      throw ValidationFailure('Transaction "$id": $descErr');
    }

    final friendIdCell = _cell(row, headerMap, 'friendid');
    final friendNameCell = headerMap.containsKey('friendname')
        ? _cell(row, headerMap, 'friendname')
        : _cell(row, headerMap, 'friend');

    String resolvedFriendId;
    String? inferredFriendName;
    if (friendIdCell.isNotEmpty) {
      resolvedFriendId = friendIdCell;
      if (allowInferredFriend && friendNameCell.isNotEmpty) {
        inferredFriendName = friendNameCell;
      }
    } else if (allowInferredFriend) {
      resolvedFriendId =
          '$_inferredFriendPrefix${friendNameCell.toLowerCase()}';
      inferredFriendName = friendNameCell;
    } else {
      throw ValidationFailure('Transaction "$id" is missing Friend ID');
    }

    final categoryCell = _cell(row, headerMap, 'category');
    final category = categoryCell.isEmpty ? 'General' : categoryCell;

    final directionCell = _cell(row, headerMap, 'direction');
    final direction = _parseDirection(directionCell);

    final statusCell = _cell(row, headerMap, 'status');
    final status = _parseStatus(
      statusCell,
      allowEmptyAsPending: !headerMap.containsKey('status'),
    );

    final currencyCell = _cell(row, headerMap, 'currency');
    final currencyCode = currencyCell.isEmpty
        ? null
        : currencyCell.toUpperCase();
    final currencySymbol = currencyCode == null
        ? null
        : AppStrings.currencyForCode(currencyCode).symbol;

    final amountMinorCell = _cell(row, headerMap, 'amountminor');
    final amountFormattedCell = headerMap.containsKey('amountformatted')
        ? _cell(row, headerMap, 'amountformatted')
        : _cell(row, headerMap, 'amount');
    final amountMinor = _parseAmountMinor(
      amountMinorCell: amountMinorCell,
      amountFormattedCell: amountFormattedCell,
    );

    final notesRaw = headerMap.containsKey('notes')
        ? row[headerMap['notes']!]
        : '';
    final notes = notesRaw.trim().isEmpty ? null : notesRaw;

    return _ParsedRowTransaction(
      transaction: Transaction(
        id: id,
        friendId: resolvedFriendId,
        description: description,
        amountMinor: amountMinor,
        direction: direction,
        status: status,
        category: category,
        currencyCode: currencyCode,
        currencySymbol: currencySymbol,
        date: date,
        notes: notes,
        createdAt: date,
        updatedAt: null,
      ),
      inferredFriendName: inferredFriendName,
    );
  }

  List<List<String>> _parseCsvRecords(String raw) {
    final content = _stripBom(raw);
    if (content.trim().isEmpty) {
      return const [];
    }

    final rows = <List<String>>[];
    var currentRow = <String>[];
    final currentField = StringBuffer();
    var inQuotes = false;
    var atFieldStart = true;

    for (var i = 0; i < content.length; i++) {
      final ch = content[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < content.length && content[i + 1] == '"') {
            currentField.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField.write(ch);
        }
      } else {
        if (ch == '"' && atFieldStart) {
          inQuotes = true;
          atFieldStart = false;
        } else if (ch == '"') {
          throw const ValidationFailure(
            'Malformed CSV: unexpected quote in unquoted field',
          );
        } else if (ch == ',') {
          currentRow.add(currentField.toString());
          currentField.clear();
          atFieldStart = true;
        } else if (ch == '\r' || ch == '\n') {
          if (ch == '\r' && i + 1 < content.length && content[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentField.toString());
          currentField.clear();
          rows.add(currentRow);
          currentRow = <String>[];
          atFieldStart = true;
        } else {
          currentField.write(ch);
          atFieldStart = false;
        }
      }
    }

    if (inQuotes) {
      throw const ValidationFailure('Malformed CSV: unclosed quoted field');
    }

    if (!atFieldStart || currentRow.isNotEmpty) {
      currentRow.add(currentField.toString());
      rows.add(currentRow);
    }

    // Remove trailing completely blank lines (e.g. extra newline at EOF).
    while (rows.length > 1 &&
        rows.last.length == 1 &&
        rows.last.first.trim().isEmpty) {
      rows.removeLast();
    }

    return rows;
  }

  int _parseAmountMinor({
    required String amountMinorCell,
    required String amountFormattedCell,
  }) {
    final minorTrimmed = amountMinorCell.trim();
    if (minorTrimmed.isNotEmpty) {
      if (!RegExp(r'^-?\d+$').hasMatch(minorTrimmed)) {
        throw ValidationFailure('Invalid AmountMinor value: "$minorTrimmed"');
      }
      final parsed = int.tryParse(minorTrimmed);
      if (parsed == null || parsed <= 0 || parsed > maxSafeMinorUnits) {
        throw ValidationFailure(
          'AmountMinor must be between 1 and $maxSafeMinorUnits',
        );
      }
      return parsed;
    }

    final formattedTrimmed = amountFormattedCell.trim();
    if (formattedTrimmed.isEmpty) {
      throw const ValidationFailure('Transaction amount is required');
    }
    if (formattedTrimmed.contains('-')) {
      throw const ValidationFailure('Amount must be greater than zero');
    }

    var cleaned = formattedTrimmed;
    // Iteratively strip leading/trailing currency symbols and codes.
    final leadingCurrency = RegExp(
      r'^(?:[$€£¥₹]|(?:USD|EUR|GBP|ETB|[A-Z]{3}|Br)(?=\s|\d|[$€£¥₹]))\s*',
    );
    final trailingCurrency = RegExp(
      r'\s*(?:[$€£¥₹]|(?<=\s|\d)(?:USD|EUR|GBP|ETB|[A-Z]{3}|Br))$',
    );

    String prev;
    do {
      prev = cleaned;
      cleaned = cleaned
          .replaceFirst(leadingCurrency, '')
          .replaceFirst(trailingCurrency, '')
          .trim();
    } while (cleaned != prev);

    return Money.parse(cleaned).minorUnits;
  }

  DateTime _parseIsoDateTime(String raw, {required String fieldLabel}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw ValidationFailure('$fieldLabel cannot be empty');
    }
    final dateOnlyMatch = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(trimmed);
    if (dateOnlyMatch == null) {
      throw ValidationFailure('Invalid date in $fieldLabel: "$raw"');
    }
    try {
      DateFormat('yyyy-MM-dd', 'en_US').parseStrict(dateOnlyMatch.group(1)!);
    } on FormatException {
      throw ValidationFailure('Invalid date in $fieldLabel: "$raw"');
    }
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) {
      throw ValidationFailure('Invalid date in $fieldLabel: "$raw"');
    }
    return parsed;
  }

  DateTime _parseStrictDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure('Date cannot be empty');
    }

    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) {
      try {
        return DateFormat('yyyy-MM-dd', 'en_US').parseStrict(trimmed);
      } on FormatException {
        throw ValidationFailure('Invalid date format: "$raw"');
      }
    }

    if (RegExp(r'^\d{4}-\d{2}-\d{2}[Tt ]\d{2}:\d{2}').hasMatch(trimmed)) {
      final datePrefix = trimmed.substring(0, 10);
      try {
        DateFormat('yyyy-MM-dd', 'en_US').parseStrict(datePrefix);
      } on FormatException {
        throw ValidationFailure('Invalid date format: "$raw"');
      }
      final parsed = DateTime.tryParse(trimmed);
      if (parsed != null) return parsed;
    }

    for (final pattern in const ['MMM dd, yyyy', 'dd/MM/yyyy']) {
      try {
        return DateFormat(pattern, 'en_US').parseStrict(trimmed);
      } on FormatException {
        // Try next strict date format.
      }
    }

    throw ValidationFailure('Invalid date format: "$raw"');
  }

  TransactionDirection _parseDirection(dynamic raw) {
    if (raw is int) {
      if (raw == 0) return TransactionDirection.owes;
      if (raw == 1) return TransactionDirection.owedToUser;
      throw ValidationFailure('Invalid transaction direction: "$raw"');
    }
    if (raw is String) {
      switch (raw.trim().toLowerCase()) {
        case 'owes':
        case 'you owe':
        case 'i owe':
        case 'i owe (-)':
        case 'debt':
        case '0':
          return TransactionDirection.owes;
        case 'owedtouser':
        case 'owed_to_user':
        case 'owed to you':
        case 'owed to me':
        case 'owed to me (+)':
        case 'credit':
        case '1':
          return TransactionDirection.owedToUser;
      }
    }
    throw ValidationFailure('Invalid transaction direction: "$raw"');
  }

  SettlementStatus _parseStatus(
    dynamic raw, {
    bool allowEmptyAsPending = false,
  }) {
    if (raw == null || (raw is String && raw.trim().isEmpty)) {
      if (allowEmptyAsPending) return SettlementStatus.pending;
      throw const ValidationFailure('Transaction status is required');
    }
    if (raw is int) {
      if (raw == 0) return SettlementStatus.pending;
      if (raw == 1) return SettlementStatus.settled;
      throw ValidationFailure('Invalid transaction status: "$raw"');
    }
    if (raw is String) {
      switch (raw.trim().toLowerCase()) {
        case 'pending':
        case 'active':
        case '0':
          return SettlementStatus.pending;
        case 'settled':
        case '1':
          return SettlementStatus.settled;
      }
    }
    throw ValidationFailure('Invalid transaction status: "$raw"');
  }

  String? _optionalValidatedString(
    dynamic raw, {
    required String label,
    required String? Function(String?) validator,
  }) {
    if (raw == null) return null;
    if (raw is! String) {
      throw ValidationFailure('$label must be a string');
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final err = validator(trimmed);
    if (err != null) {
      throw ValidationFailure('$label: $err');
    }
    return trimmed;
  }
}

enum _MarkdownTableKind { friends, transactions }

class _ParsedRowTransaction {
  final Transaction transaction;
  final String? inferredFriendName;

  const _ParsedRowTransaction({
    required this.transaction,
    this.inferredFriendName,
  });
}
