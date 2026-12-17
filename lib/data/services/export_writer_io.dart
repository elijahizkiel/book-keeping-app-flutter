import 'dart:io';

import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:path_provider/path_provider.dart';

class IoExportWriter implements ExportWriter {
  final Future<Directory> Function()? directoryResolver;

  const IoExportWriter({this.directoryResolver});

  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    try {
      final dir =
          await (directoryResolver?.call() ??
              getApplicationDocumentsDirectory());
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = File('${dir.path}${Platform.pathSeparator}$sanitized');
      await file.writeAsString(content, flush: true);
      return ExportResult(
        success: true,
        filePath: file.path,
        message: 'Exported to ${file.path}',
      );
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to write export file: $e');
    }
  }
}

ExportWriter createPlatformExportWriter() => const IoExportWriter();
