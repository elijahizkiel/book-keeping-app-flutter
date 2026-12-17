import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';

class StubExportWriter implements ExportWriter {
  const StubExportWriter();

  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) {
    throw const StorageFailure('Export is not supported on this platform');
  }
}

ExportWriter createPlatformExportWriter() => const StubExportWriter();
