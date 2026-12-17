import 'dart:io';

import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';
import 'package:flutter/services.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

enum ExportOpenerPlatform { linux, macos, windows, android, ios, unsupported }

class IoExportOpener implements ExportOpener {
  static const MethodChannel defaultChannel = MethodChannel(
    'com.bookkeeping.app/document_opener',
  );

  final ProcessRunner _processRunner;
  final MethodChannel _channel;
  final ExportOpenerPlatform _platform;

  IoExportOpener({
    ProcessRunner? processRunner,
    MethodChannel? channel,
    ExportOpenerPlatform? platformOverride,
  }) : _processRunner = processRunner ?? Process.run,
       _channel = channel ?? defaultChannel,
       _platform = platformOverride ?? _detectPlatform();

  static ExportOpenerPlatform _detectPlatform() {
    if (Platform.isLinux) return ExportOpenerPlatform.linux;
    if (Platform.isMacOS) return ExportOpenerPlatform.macos;
    if (Platform.isWindows) return ExportOpenerPlatform.windows;
    if (Platform.isAndroid) return ExportOpenerPlatform.android;
    if (Platform.isIOS) return ExportOpenerPlatform.ios;
    return ExportOpenerPlatform.unsupported;
  }

  @override
  bool get isSupported => _platform != ExportOpenerPlatform.unsupported;

  String _inferMimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.json')) return 'application/json';
    if (lower.endsWith('.csv')) return 'text/csv';
    if (lower.endsWith('.md') || lower.endsWith('.markdown')) {
      return 'text/markdown';
    }
    return '*/*';
  }

  String _formatProcessError(String prefix, ProcessResult result) {
    final stderrText = result.stderr?.toString().trim() ?? '';
    if (stderrText.isNotEmpty) {
      return '$prefix: $stderrText';
    }
    return '$prefix (exit code ${result.exitCode})';
  }

  Future<OpenResult> _runProcess(
    String executable,
    List<String> arguments, {
    required String successMessage,
    required String failurePrefix,
  }) async {
    try {
      final result = await _processRunner(executable, arguments);
      if (result.exitCode == 0) {
        return OpenResult(success: true, message: successMessage);
      }
      return OpenResult(
        success: false,
        message: _formatProcessError(failurePrefix, result),
      );
    } on ProcessException catch (e) {
      return OpenResult(
        success: false,
        message: '$failurePrefix: ${e.message}',
      );
    } catch (e) {
      return OpenResult(success: false, message: '$failurePrefix: $e');
    }
  }

  Future<OpenResult> _invokeChannel(
    String method,
    Map<String, dynamic> arguments, {
    required String successMessage,
    required String failurePrefix,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>(method, arguments);
      if (ok == true) {
        return OpenResult(success: true, message: successMessage);
      }
      return OpenResult(success: false, message: failurePrefix);
    } on MissingPluginException {
      return const OpenResult(
        success: false,
        message: AppStrings.openFileUnsupported,
      );
    } on PlatformException catch (e) {
      final msg = e.message?.trim();
      return OpenResult(
        success: false,
        message: (msg != null && msg.isNotEmpty) ? msg : failurePrefix,
      );
    } catch (e) {
      return OpenResult(success: false, message: '$failurePrefix: $e');
    }
  }

  @override
  Future<OpenResult> openDocument(String filePath, {String? mimeType}) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) {
      return const OpenResult(
        success: false,
        message: AppStrings.openFileNotFound,
      );
    }

    final entityType = await FileSystemEntity.type(trimmed, followLinks: true);
    if (entityType == FileSystemEntityType.notFound) {
      return const OpenResult(
        success: false,
        message: AppStrings.openFileNotFound,
      );
    }

    final absPath = entityType == FileSystemEntityType.directory
        ? Directory(trimmed).absolute.path
        : File(trimmed).absolute.path;

    switch (_platform) {
      case ExportOpenerPlatform.linux:
        return _runProcess(
          'xdg-open',
          [absPath],
          successMessage: 'Opened file',
          failurePrefix: 'Unable to open file',
        );
      case ExportOpenerPlatform.macos:
        return _runProcess(
          'open',
          [absPath],
          successMessage: 'Opened file',
          failurePrefix: 'Unable to open file',
        );
      case ExportOpenerPlatform.windows:
        return _runProcess(
          'cmd',
          ['/c', 'start', '', absPath],
          successMessage: 'Opened file',
          failurePrefix: 'Unable to open file',
        );
      case ExportOpenerPlatform.android:
      case ExportOpenerPlatform.ios:
        final resolvedMime = (mimeType != null && mimeType.trim().isNotEmpty)
            ? mimeType.trim()
            : _inferMimeType(absPath);
        return _invokeChannel(
          'openDocument',
          {'path': absPath, 'mimeType': resolvedMime},
          successMessage: 'Opened file',
          failurePrefix: 'Unable to open file',
        );
      case ExportOpenerPlatform.unsupported:
        return const OpenResult(
          success: false,
          message: AppStrings.openFileUnsupported,
        );
    }
  }

  @override
  Future<OpenResult> showInFolder(String filePath) async {
    final trimmed = filePath.trim();
    if (trimmed.isEmpty) {
      return const OpenResult(
        success: false,
        message: AppStrings.openFileNotFound,
      );
    }

    final entityType = await FileSystemEntity.type(trimmed, followLinks: true);
    if (entityType == FileSystemEntityType.notFound) {
      return const OpenResult(
        success: false,
        message: AppStrings.openFileNotFound,
      );
    }

    final isDir = entityType == FileSystemEntityType.directory;
    final absPath = isDir
        ? Directory(trimmed).absolute.path
        : File(trimmed).absolute.path;
    final parentDir = isDir ? absPath : File(absPath).parent.path;

    switch (_platform) {
      case ExportOpenerPlatform.linux:
        if (!isDir) {
          final fileUri = Uri.file(absPath).toString();
          try {
            final dbusRes = await _processRunner('dbus-send', [
              '--session',
              '--dest=org.freedesktop.FileManager1',
              '--type=method_call',
              '/org/freedesktop/FileManager1',
              'org.freedesktop.FileManager1.ShowItems',
              'array:string:$fileUri',
              'string:',
            ]);
            if (dbusRes.exitCode == 0) {
              return const OpenResult(
                success: true,
                message: 'Opened in file manager',
              );
            }
          } catch (_) {
            // Fall back to opening the parent directory with xdg-open.
          }
        }
        return _runProcess(
          'xdg-open',
          [parentDir],
          successMessage: 'Opened folder',
          failurePrefix: 'Unable to open folder',
        );
      case ExportOpenerPlatform.macos:
        return _runProcess(
          'open',
          isDir ? [absPath] : ['-R', absPath],
          successMessage: 'Opened in Finder',
          failurePrefix: 'Unable to open folder',
        );
      case ExportOpenerPlatform.windows:
        return _runProcess(
          'explorer',
          isDir ? [absPath] : ['/select,$absPath'],
          successMessage: 'Opened in Explorer',
          failurePrefix: 'Unable to open folder',
        );
      case ExportOpenerPlatform.android:
      case ExportOpenerPlatform.ios:
        return _invokeChannel(
          'showInFolder',
          {'path': absPath, 'folderPath': parentDir},
          successMessage: 'Opened folder',
          failurePrefix: 'Unable to open folder',
        );
      case ExportOpenerPlatform.unsupported:
        return const OpenResult(
          success: false,
          message: AppStrings.openFileUnsupported,
        );
    }
  }
}

ExportOpener createPlatformExportOpener() => IoExportOpener();
