import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';

enum DataTransferFormat { auto, json, markdown, csv }

class CsvExportFile {
  final String fileName;
  final String content;
  final String? friendId;
  final String friendName;

  const CsvExportFile({
    required this.fileName,
    required this.content,
    this.friendId,
    required this.friendName,
  });
}

class BatchExportResult {
  final List<ExportResult> files;
  final String message;

  const BatchExportResult({required this.files, required this.message});

  bool get success => files.isNotEmpty && files.every((f) => f.success);
}

class ParsedImportBundle {
  final DataTransferFormat detectedFormat;
  final List<Friend> friends;
  final List<Transaction> transactions;

  /// Maps transaction.friendId -> raw friend display name when imported from
  /// flat CSV/Markdown without explicit Friend rows.
  final Map<String, String> inferredFriendNames;

  const ParsedImportBundle({
    required this.detectedFormat,
    required this.friends,
    required this.transactions,
    this.inferredFriendNames = const {},
  });
}

class ImportSummary {
  final DataTransferFormat format;
  final int friendsAdded;
  final int friendsMerged;
  final int friendsUnchanged;
  final int transactionsAdded;
  final int transactionsSkipped;

  const ImportSummary({
    required this.format,
    required this.friendsAdded,
    required this.friendsMerged,
    required this.friendsUnchanged,
    required this.transactionsAdded,
    required this.transactionsSkipped,
  });
}
