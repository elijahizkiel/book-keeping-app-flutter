import 'dart:io';

import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';
import 'package:path_provider/path_provider.dart';

class IoImportReader implements ImportReader {
  final Future<Directory> Function()? directoryResolver;

  const IoImportReader({this.directoryResolver});

  Set<String> _normalizeExtensions(List<String> allowedExtensions) {
    return allowedExtensions
        .map((ext) => ext.trim().toLowerCase())
        .map((ext) => ext.startsWith('.') ? ext.substring(1) : ext)
        .where((ext) => ext.isNotEmpty)
        .toSet();
  }

  String _extractFileName(File file) {
    final segments = file.uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty) {
      return segments.last;
    }
    final parts = file.path.split(Platform.pathSeparator);
    return parts.isEmpty ? file.path : parts.last;
  }

  String _normalizePath(String path) {
    return File(path).absolute.uri.normalizePath().toFilePath();
  }

  bool _matchesExtension(String fileName, Set<String> normalizedExts) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex <= 0 || dotIndex == fileName.length - 1) {
      return false;
    }
    final ext = fileName.substring(dotIndex + 1).toLowerCase();
    return normalizedExts.contains(ext);
  }

  @override
  Future<List<ImportedFilePayload>?> pickImportFiles({
    required List<String> allowedExtensions,
    bool allowMultiple = true,
  }) async {
    final files = await listSavedExportFiles(
      allowedExtensions: allowedExtensions,
    );
    if (files.isEmpty) {
      return null;
    }
    if (!allowMultiple) {
      return [files.first];
    }
    return files;
  }

  @override
  Future<List<ImportedFilePayload>> listSavedExportFiles({
    required List<String> allowedExtensions,
  }) async {
    final normalizedExts = _normalizeExtensions(allowedExtensions);
    if (normalizedExts.isEmpty) {
      return const [];
    }

    try {
      final baseDir =
          await (directoryResolver?.call() ??
              getApplicationDocumentsDirectory());
      final bookKeepDir = Directory(
        '${baseDir.path}${Platform.pathSeparator}${AppStrings.exportFolderName}',
      );

      final scanDirs = <Directory>[bookKeepDir, baseDir];
      final seenDirs = <String>{};
      final seenPaths = <String>{};
      final results = <ImportedFilePayload>[];

      for (final dir in scanDirs) {
        final normalizedDir = dir.absolute.uri.normalizePath().toFilePath();
        if (!seenDirs.add(normalizedDir)) continue;
        if (!await dir.exists()) continue;

        final entities = await dir.list(followLinks: false).toList();
        for (final entity in entities) {
          if (entity is! File) continue;
          final normalizedPath = _normalizePath(entity.path);
          if (!seenPaths.add(normalizedPath)) continue;

          final fileName = _extractFileName(entity);
          if (!_matchesExtension(fileName, normalizedExts)) continue;

          try {
            final content = await entity.readAsString();
            results.add(
              ImportedFilePayload(fileName: fileName, content: content),
            );
          } catch (_) {
            // Isolate unreadable or non-UTF-8 files so other valid exports still list.
            continue;
          }
        }
      }

      results.sort((a, b) {
        final cmp = a.fileName.toLowerCase().compareTo(
          b.fileName.toLowerCase(),
        );
        return cmp != 0 ? cmp : a.fileName.compareTo(b.fileName);
      });
      return results;
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to list export files: $e');
    }
  }

  @override
  Future<List<ImportedFilePayload>> readFilesFromPaths(
    List<String> paths,
  ) async {
    if (paths.isEmpty) {
      throw const ValidationFailure('No file paths provided');
    }

    final results = <ImportedFilePayload>[];
    for (final rawPath in paths) {
      final trimmed = rawPath.trim();
      if (trimmed.isEmpty) {
        throw const ValidationFailure('File path cannot be empty');
      }

      final entityType = await FileSystemEntity.type(
        trimmed,
        followLinks: true,
      );
      if (entityType == FileSystemEntityType.notFound) {
        throw ValidationFailure('File not found: $trimmed');
      }
      if (entityType != FileSystemEntityType.file) {
        throw ValidationFailure('Path is not a file: $trimmed');
      }

      final file = File(trimmed);
      try {
        final content = await file.readAsString();
        results.add(
          ImportedFilePayload(
            fileName: _extractFileName(file),
            content: content,
          ),
        );
      } on FormatException {
        throw ValidationFailure('File "$trimmed" is not valid UTF-8 text');
      } on FileSystemException catch (e) {
        throw StorageFailure('Failed to read file "$trimmed": ${e.message}');
      } catch (e) {
        if (e is Failure) rethrow;
        throw StorageFailure('Failed to read file "$trimmed": $e');
      }
    }

    return results;
  }
}

ImportReader createPlatformImportReader() => const IoImportReader();
