class ExportResult {
  final bool success;
  final String? filePath;
  final String message;

  const ExportResult({
    required this.success,
    this.filePath,
    required this.message,
  });
}

abstract class ExportWriter {
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  });
}
