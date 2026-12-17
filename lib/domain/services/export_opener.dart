class OpenResult {
  final bool success;
  final String message;

  const OpenResult({required this.success, required this.message});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenResult &&
          runtimeType == other.runtimeType &&
          success == other.success &&
          message == other.message;

  @override
  int get hashCode => success.hashCode ^ message.hashCode;
}

abstract class ExportOpener {
  bool get isSupported;

  /// Opens [filePath] in the device's default document viewer.
  Future<OpenResult> openDocument(String filePath, {String? mimeType});

  /// Reveals [filePath] in the device's default file manager (or opens its parent folder).
  Future<OpenResult> showInFolder(String filePath);
}
