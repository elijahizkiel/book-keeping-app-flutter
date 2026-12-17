import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/data/services/export_opener_io.dart';
import 'package:bookkeeping_app/data/services/export_opener_stub.dart';
import 'package:bookkeeping_app/data/services/export_opener_web.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StubExportOpener and WebExportOpener', () {
    test(
      'report isSupported == false and return failure messages cleanly',
      () async {
        const stub = StubExportOpener();
        const web = WebExportOpener();

        expect(stub.isSupported, isFalse);
        expect(web.isSupported, isFalse);

        final stubOpen = await stub.openDocument('/tmp/a.json');
        final stubFolder = await stub.showInFolder('/tmp/a.json');
        expect(stubOpen.success, isFalse);
        expect(stubOpen.message, equals(AppStrings.openFileUnsupported));
        expect(stubFolder.success, isFalse);
        expect(stubFolder.message, equals(AppStrings.openFileUnsupported));

        final webOpen = await web.openDocument('/tmp/a.json');
        final webFolder = await web.showInFolder('/tmp/a.json');
        expect(webOpen.success, isFalse);
        expect(webOpen.message, equals(AppStrings.openFileWebUnsupported));
        expect(webFolder.success, isFalse);
        expect(webFolder.message, equals(AppStrings.openFileWebUnsupported));
      },
    );
  });

  group('IoExportOpener', () {
    late Directory tempDir;
    late File sampleJsonFile;
    late File sampleMdFile;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('export_opener_test_');
      sampleJsonFile = File('${tempDir.path}/Book-keep/backup.json');
      await sampleJsonFile.parent.create(recursive: true);
      await sampleJsonFile.writeAsString('{"ok":true}');

      sampleMdFile = File('${tempDir.path}/Book-keep/summary.md');
      await sampleMdFile.writeAsString('# Summary\n');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('returns openFileNotFound when path is empty or missing', () async {
      final opener = IoExportOpener(
        platformOverride: ExportOpenerPlatform.linux,
        processRunner: (exe, args) async => ProcessResult(0, 0, '', ''),
      );

      final emptyOpen = await opener.openDocument('   ');
      final emptyFolder = await opener.showInFolder('');
      final missingOpen = await opener.openDocument(
        '${tempDir.path}/missing.csv',
      );
      final missingFolder = await opener.showInFolder(
        '${tempDir.path}/missing.csv',
      );

      expect(emptyOpen.success, isFalse);
      expect(emptyOpen.message, equals(AppStrings.openFileNotFound));
      expect(emptyFolder.success, isFalse);
      expect(emptyFolder.message, equals(AppStrings.openFileNotFound));
      expect(missingOpen.success, isFalse);
      expect(missingOpen.message, equals(AppStrings.openFileNotFound));
      expect(missingFolder.success, isFalse);
      expect(missingFolder.message, equals(AppStrings.openFileNotFound));
    });

    test('Linux openDocument and showInFolder use xdg-open and dbus-send with fallback', () async {
      final calls = <({String exe, List<String> args})>[];
      var dbusExitCode = 0;
      var throwOnDbus = false;

      final opener = IoExportOpener(
        platformOverride: ExportOpenerPlatform.linux,
        processRunner: (exe, args) async {
          calls.add((exe: exe, args: args));
          if (exe == 'dbus-send') {
            if (throwOnDbus) {
              throw const ProcessException('dbus-send', [], 'not found');
            }
            return ProcessResult(1, dbusExitCode, '', 'dbus fail');
          }
          return ProcessResult(2, 0, '', '');
        },
      );

      expect(opener.isSupported, isTrue);

      final openRes = await opener.openDocument(sampleJsonFile.path);
      expect(openRes.success, isTrue);
      expect(calls.last.exe, equals('xdg-open'));
      expect(calls.last.args, equals([sampleJsonFile.absolute.path]));

      // dbus-send succeeds
      final dbusRes = await opener.showInFolder(sampleJsonFile.path);
      expect(dbusRes.success, isTrue);
      expect(calls.last.exe, equals('dbus-send'));
      expect(
        calls.last.args,
        contains('array:string:${Uri.file(sampleJsonFile.absolute.path)}'),
      );

      // dbus-send fails -> falls back to xdg-open on parent folder
      dbusExitCode = 1;
      calls.clear();
      final fallbackRes = await opener.showInFolder(sampleJsonFile.path);
      expect(fallbackRes.success, isTrue);
      expect(calls, hasLength(2));
      expect(calls[0].exe, equals('dbus-send'));
      expect(calls[1].exe, equals('xdg-open'));
      expect(calls[1].args, equals([sampleJsonFile.parent.absolute.path]));

      // dbus-send throws -> falls back to xdg-open on parent folder
      throwOnDbus = true;
      calls.clear();
      final catchFallback = await opener.showInFolder(sampleJsonFile.path);
      expect(catchFallback.success, isTrue);
      expect(calls, hasLength(2));
      expect(calls[1].exe, equals('xdg-open'));
      expect(calls[1].args, equals([sampleJsonFile.parent.absolute.path]));
    });

    test(
      'macOS and Windows pass expected native commands and arguments',
      () async {
        final macCalls = <({String exe, List<String> args})>[];
        final macOpener = IoExportOpener(
          platformOverride: ExportOpenerPlatform.macos,
          processRunner: (exe, args) async {
            macCalls.add((exe: exe, args: args));
            return ProcessResult(1, 0, '', '');
          },
        );
        expect(
          (await macOpener.openDocument(sampleJsonFile.path)).success,
          isTrue,
        );
        expect(macCalls.last.exe, equals('open'));
        expect(macCalls.last.args, equals([sampleJsonFile.absolute.path]));

        expect(
          (await macOpener.showInFolder(sampleJsonFile.path)).success,
          isTrue,
        );
        expect(macCalls.last.exe, equals('open'));
        expect(
          macCalls.last.args,
          equals(['-R', sampleJsonFile.absolute.path]),
        );

        final winCalls = <({String exe, List<String> args})>[];
        final winOpener = IoExportOpener(
          platformOverride: ExportOpenerPlatform.windows,
          processRunner: (exe, args) async {
            winCalls.add((exe: exe, args: args));
            return ProcessResult(1, 0, '', '');
          },
        );
        expect(
          (await winOpener.openDocument(sampleJsonFile.path)).success,
          isTrue,
        );
        expect(winCalls.last.exe, equals('cmd'));
        expect(
          winCalls.last.args,
          equals(['/c', 'start', '', sampleJsonFile.absolute.path]),
        );

        expect(
          (await winOpener.showInFolder(sampleJsonFile.path)).success,
          isTrue,
        );
        expect(winCalls.last.exe, equals('explorer'));
        expect(
          winCalls.last.args,
          equals(['/select,${sampleJsonFile.absolute.path}']),
        );
      },
    );

    test('process failure and unsupported platform return readable error OpenResult', () async {
      final failingOpener = IoExportOpener(
        platformOverride: ExportOpenerPlatform.linux,
        processRunner: (exe, args) async =>
            ProcessResult(1, 2, '', 'no default app'),
      );
      final failRes = await failingOpener.openDocument(sampleJsonFile.path);
      expect(failRes.success, isFalse);
      expect(failRes.message, contains('no default app'));

      final throwingOpener = IoExportOpener(
        platformOverride: ExportOpenerPlatform.linux,
        processRunner: (exe, args) async =>
            throw const ProcessException('xdg-open', [], 'missing binary'),
      );
      final throwRes = await throwingOpener.openDocument(sampleJsonFile.path);
      expect(throwRes.success, isFalse);
      expect(throwRes.message, contains('missing binary'));

      final unsupported = IoExportOpener(
        platformOverride: ExportOpenerPlatform.unsupported,
      );
      expect(unsupported.isSupported, isFalse);
      final unsupportedOpen = await unsupported.openDocument(
        sampleJsonFile.path,
      );
      final unsupportedFolder = await unsupported.showInFolder(
        sampleJsonFile.path,
      );
      expect(unsupportedOpen.success, isFalse);
      expect(unsupportedOpen.message, equals(AppStrings.openFileUnsupported));
      expect(unsupportedFolder.success, isFalse);
      expect(unsupportedFolder.message, equals(AppStrings.openFileUnsupported));
    });

    test('Android MethodChannel handles openDocument, showInFolder, MissingPluginException, and PlatformException', () async {
      const channel = MethodChannel('com.bookkeeping.app/document_opener_test');
      final recorded = <MethodCall>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            recorded.add(call);
            if (call.arguments is Map &&
                (call.arguments as Map)['path'] == sampleMdFile.absolute.path) {
              throw PlatformException(
                code: 'OPEN_FAILED',
                message: 'No Markdown viewer installed',
              );
            }
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final opener = IoExportOpener(
        platformOverride: ExportOpenerPlatform.android,
        channel: channel,
      );
      expect(opener.isSupported, isTrue);

      final okOpen = await opener.openDocument(sampleJsonFile.path);
      expect(okOpen.success, isTrue);
      expect(recorded.last.method, equals('openDocument'));
      expect(recorded.last.arguments, {
        'path': sampleJsonFile.absolute.path,
        'mimeType': 'application/json',
      });

      final okFolder = await opener.showInFolder(sampleJsonFile.path);
      expect(okFolder.success, isTrue);
      expect(recorded.last.method, equals('showInFolder'));
      expect(recorded.last.arguments, {
        'path': sampleJsonFile.absolute.path,
        'folderPath': sampleJsonFile.parent.absolute.path,
      });

      final platformFail = await opener.openDocument(sampleMdFile.path);
      expect(platformFail.success, isFalse);
      expect(platformFail.message, equals('No Markdown viewer installed'));

      const unattachedChannel = MethodChannel(
        'com.bookkeeping.app/unattached_channel_test',
      );
      final missingPluginOpener = IoExportOpener(
        platformOverride: ExportOpenerPlatform.android,
        channel: unattachedChannel,
      );
      final missingRes = await missingPluginOpener.openDocument(
        sampleJsonFile.path,
      );
      expect(missingRes.success, isFalse);
      expect(missingRes.message, equals(AppStrings.openFileUnsupported));
    });
  });
}
