import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';

class WebExportWriter implements ExportWriter {
  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    try {
      final document = globalContext.getProperty<JSObject?>('document'.toJS);
      if (document == null) {
        throw const StorageFailure('Document context unavailable for export');
      }
      final encoded = base64Encode(utf8.encode(content));
      final dataUri = 'data:$mimeType;base64,$encoded';
      final anchor = document.callMethod<JSObject>(
        'createElement'.toJS,
        'a'.toJS,
      );
      anchor.setProperty('href'.toJS, dataUri.toJS);
      anchor.setProperty('download'.toJS, fileName.toJS);
      anchor.callMethod<JSAny?>('click'.toJS);
      return ExportResult(
        success: true,
        filePath: fileName,
        message: 'Downloaded $fileName',
      );
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Web export failed: $e');
    }
  }
}

ExportWriter createPlatformExportWriter() => WebExportWriter();
