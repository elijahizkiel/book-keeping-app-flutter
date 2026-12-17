import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';

class WebImportReader implements ImportReader {
  @override
  Future<List<ImportedFilePayload>?> pickImportFiles({
    required List<String> allowedExtensions,
    bool allowMultiple = true,
  }) async {
    final document = globalContext.getProperty<JSObject?>('document'.toJS);
    if (document == null) {
      throw const StorageFailure('Document context unavailable for import');
    }

    final accept = allowedExtensions
        .map((ext) => ext.trim().toLowerCase())
        .where((ext) => ext.isNotEmpty)
        .map((ext) => ext.startsWith('.') ? ext : '.$ext')
        .join(',');

    final input = document.callMethod<JSObject>(
      'createElement'.toJS,
      'input'.toJS,
    );
    input.setProperty('type'.toJS, 'file'.toJS);
    if (allowMultiple) {
      input.setProperty('multiple'.toJS, true.toJS);
    }
    if (accept.isNotEmpty) {
      input.setProperty('accept'.toJS, accept.toJS);
    }
    final style = input.getProperty<JSObject?>('style'.toJS);
    style?.setProperty('display'.toJS, 'none'.toJS);
    final body = document.getProperty<JSObject?>('body'.toJS);
    body?.callMethod<JSAny?>('appendChild'.toJS, input);

    final completer = Completer<List<ImportedFilePayload>?>();
    Timer? focusTimer;
    var cleanedUp = false;

    late final JSFunction onChange;
    late final JSFunction onCancel;
    late final JSFunction onFocus;

    void cleanup() {
      if (cleanedUp) return;
      cleanedUp = true;
      focusTimer?.cancel();
      focusTimer = null;
      input.callMethod<JSAny?>(
        'removeEventListener'.toJS,
        'change'.toJS,
        onChange,
      );
      input.callMethod<JSAny?>(
        'removeEventListener'.toJS,
        'cancel'.toJS,
        onCancel,
      );
      globalContext.callMethod<JSAny?>(
        'removeEventListener'.toJS,
        'focus'.toJS,
        onFocus,
      );
      input.callMethod<JSAny?>('remove'.toJS);
    }

    onChange = ((JSAny? _) async {
      final fileList = input.getProperty<JSObject?>('files'.toJS);
      final length =
          fileList?.getProperty<JSNumber?>('length'.toJS)?.toDartInt ?? 0;
      cleanup();
      if (fileList == null || length == 0) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
        return;
      }

      try {
        final payloads = <ImportedFilePayload>[];
        for (var i = 0; i < length; i++) {
          final jsFile = fileList.callMethod<JSObject?>('item'.toJS, i.toJS);
          if (jsFile == null) continue;
          payloads.add(await _readFileAsUtf8(jsFile));
        }
        if (!completer.isCompleted) {
          completer.complete(payloads.isEmpty ? null : payloads);
        }
      } catch (e) {
        if (!completer.isCompleted) {
          completer.completeError(
            e is Failure ? e : StorageFailure('Web import failed: $e'),
          );
        }
      }
    }).toJS;

    onCancel = ((JSAny? _) {
      cleanup();
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    }).toJS;

    onFocus = ((JSAny? _) {
      focusTimer?.cancel();
      focusTimer = Timer(const Duration(milliseconds: 300), () {
        if (completer.isCompleted || cleanedUp) return;
        final fileList = input.getProperty<JSObject?>('files'.toJS);
        final length =
            fileList?.getProperty<JSNumber?>('length'.toJS)?.toDartInt ?? 0;
        if (length == 0) {
          cleanup();
          completer.complete(null);
        }
      });
    }).toJS;

    try {
      input.callMethod<JSAny?>(
        'addEventListener'.toJS,
        'change'.toJS,
        onChange,
      );
      input.callMethod<JSAny?>(
        'addEventListener'.toJS,
        'cancel'.toJS,
        onCancel,
      );
      globalContext.callMethod<JSAny?>(
        'addEventListener'.toJS,
        'focus'.toJS,
        onFocus,
      );
      input.callMethod<JSAny?>('click'.toJS);
    } catch (e) {
      cleanup();
      if (e is Failure) rethrow;
      throw StorageFailure('Web import failed: $e');
    }

    return completer.future;
  }

  Future<ImportedFilePayload> _readFileAsUtf8(JSObject jsFile) {
    final completer = Completer<ImportedFilePayload>();
    final fileName =
        jsFile.getProperty<JSString?>('name'.toJS)?.toDart ?? 'import.txt';
    final ctor = globalContext.getProperty<JSFunction?>('FileReader'.toJS);
    if (ctor == null) {
      return Future.error(
        const StorageFailure('FileReader API unavailable in browser'),
      );
    }
    final reader = ctor.callAsConstructor<JSObject>();

    late final JSFunction onLoad;
    late final JSFunction onError;

    void cleanupReader() {
      reader.callMethod<JSAny?>(
        'removeEventListener'.toJS,
        'load'.toJS,
        onLoad,
      );
      reader.callMethod<JSAny?>(
        'removeEventListener'.toJS,
        'error'.toJS,
        onError,
      );
    }

    onLoad = ((JSAny? _) {
      cleanupReader();
      if (!completer.isCompleted) {
        final result =
            reader.getProperty<JSString?>('result'.toJS)?.toDart ?? '';
        completer.complete(
          ImportedFilePayload(fileName: fileName, content: result),
        );
      }
    }).toJS;

    onError = ((JSAny? _) {
      cleanupReader();
      if (!completer.isCompleted) {
        completer.completeError(
          StorageFailure('Failed to read selected file "$fileName"'),
        );
      }
    }).toJS;

    reader.callMethod<JSAny?>('addEventListener'.toJS, 'load'.toJS, onLoad);
    reader.callMethod<JSAny?>('addEventListener'.toJS, 'error'.toJS, onError);
    reader.callMethod<JSAny?>('readAsText'.toJS, jsFile, 'UTF-8'.toJS);

    return completer.future;
  }

  @override
  Future<List<ImportedFilePayload>> listSavedExportFiles({
    required List<String> allowedExtensions,
  }) async {
    return const [];
  }

  @override
  Future<List<ImportedFilePayload>> readFilesFromPaths(List<String> paths) {
    throw const StorageFailure(
      'Reading local file paths is not supported on Web',
    );
  }
}

ImportReader createPlatformImportReader() => WebImportReader();
