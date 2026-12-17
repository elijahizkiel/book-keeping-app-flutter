import 'package:bookkeeping_app/domain/services/export_opener.dart';

import 'export_opener_stub.dart'
    if (dart.library.io) 'export_opener_io.dart'
    if (dart.library.js_interop) 'export_opener_web.dart';

ExportOpener createExportOpener() => createPlatformExportOpener();
