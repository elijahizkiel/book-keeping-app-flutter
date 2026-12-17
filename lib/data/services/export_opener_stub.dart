import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';

class StubExportOpener implements ExportOpener {
  const StubExportOpener();

  @override
  bool get isSupported => false;

  @override
  Future<OpenResult> openDocument(String filePath, {String? mimeType}) async {
    return const OpenResult(
      success: false,
      message: AppStrings.openFileUnsupported,
    );
  }

  @override
  Future<OpenResult> showInFolder(String filePath) async {
    return const OpenResult(
      success: false,
      message: AppStrings.openFileUnsupported,
    );
  }
}

ExportOpener createPlatformExportOpener() => const StubExportOpener();
