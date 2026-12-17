import 'package:bookkeeping_app/domain/services/import_reader.dart';

import 'import_reader_stub.dart'
    if (dart.library.io) 'import_reader_io.dart'
    if (dart.library.js_interop) 'import_reader_web.dart';

ImportReader createImportReader() => createPlatformImportReader();
