import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';

class StubImportReader implements ImportReader {
  const StubImportReader();

  @override
  Future<List<ImportedFilePayload>?> pickImportFiles({
    required List<String> allowedExtensions,
    bool allowMultiple = true,
  }) {
    throw const StorageFailure('Import is not supported on this platform');
  }

  @override
  Future<List<ImportedFilePayload>> listSavedExportFiles({
    required List<String> allowedExtensions,
  }) async {
    return const [];
  }

  @override
  Future<List<ImportedFilePayload>> readFilesFromPaths(List<String> paths) {
    throw const StorageFailure('Import is not supported on this platform');
  }
}

ImportReader createPlatformImportReader() => const StubImportReader();
