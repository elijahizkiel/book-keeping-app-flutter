import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';

class WebExportOpener implements ExportOpener {
  const WebExportOpener();

  @override
  bool get isSupported => false;

  @override
  Future<OpenResult> openDocument(String filePath, {String? mimeType}) async {
    return const OpenResult(
      success: false,
      message: AppStrings.openFileWebUnsupported,
    );
  }

  @override
  Future<OpenResult> showInFolder(String filePath) async {
    return const OpenResult(
      success: false,
      message: AppStrings.openFileWebUnsupported,
    );
  }
}

ExportOpener createPlatformExportOpener() => const WebExportOpener();
