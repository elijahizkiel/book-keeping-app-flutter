import 'package:bookkeeping_app/domain/services/export_writer.dart';

import 'export_writer_stub.dart'
    if (dart.library.io) 'export_writer_io.dart'
    if (dart.library.js_interop) 'export_writer_web.dart';

ExportWriter createExportWriter() => createPlatformExportWriter();
