import 'dart:io';

import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:path_provider/path_provider.dart';

class IoExportWriter implements ExportWriter {
  static const String exportFolderName = AppStrings.exportFolderName;

  final Future<Directory> Function()? directoryResolver;

  const IoExportWriter({this.directoryResolver});

  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    try {
      final baseDir =
          await (directoryResolver?.call() ??
              getApplicationDocumentsDirectory());
      final exportDir = Directory(
        '${baseDir.path}${Platform.pathSeparator}$exportFolderName',
      );
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }
      final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = File('${exportDir.path}${Platform.pathSeparator}$sanitized');
      await file.writeAsString(content, flush: true);
      return ExportResult(
        success: true,
        filePath: file.path,
        message: 'Exported to $exportFolderName/$sanitized',
      );
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to write export file: $e');
    }
  }
}

ExportWriter createPlatformExportWriter() => const IoExportWriter();
