class ImportedFilePayload {
  final String fileName;
  final String content;

  const ImportedFilePayload({required this.fileName, required this.content});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ImportedFilePayload &&
          runtimeType == other.runtimeType &&
          fileName == other.fileName &&
          content == other.content;

  @override
  int get hashCode => fileName.hashCode ^ content.hashCode;
}

abstract class ImportReader {
  /// Picks one or more files from device/browser (Web: <input type="file" multiple>;
  /// IO: returns saved export files or null if unavailable/cancelled).
  Future<List<ImportedFilePayload>?> pickImportFiles({
    required List<String> allowedExtensions,
    bool allowMultiple = true,
  });

  /// Lists readable matching files in the app export directory (IO) or [] (Web/Stub).
  Future<List<ImportedFilePayload>> listSavedExportFiles({
    required List<String> allowedExtensions,
  });

  /// Reads specific local file paths (IO). Throws ValidationFailure / StorageFailure on errors.
  Future<List<ImportedFilePayload>> readFilesFromPaths(List<String> paths);
}
