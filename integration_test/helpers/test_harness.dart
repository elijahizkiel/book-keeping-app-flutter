import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bookkeeping_app/app/app.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/repositories/local_preferences_repository.dart';
import 'package:bookkeeping_app/data/repositories/persistent_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/persistent_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';

class FakeExportWriter implements ExportWriter {
  final bool shouldFail;
  final List<String> exportedFiles = [];
  String? lastFileName;
  String? lastContent;
  String? lastMimeType;

  FakeExportWriter({this.shouldFail = false});

  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    if (shouldFail) {
      throw const StorageFailure('Disk full');
    }
    exportedFiles.add(fileName);
    lastFileName = fileName;
    lastContent = content;
    lastMimeType = mimeType;
    return ExportResult(
      success: true,
      filePath: '/tmp/$fileName',
      message: 'Exported',
    );
  }
}

class E2eAppSession {
  final SharedPreferences sharedPrefs;
  final LocalPreferencesRepository prefsRepo;
  final PersistentFriendsRepository friendsRepo;
  final PersistentTransactionsRepository transactionsRepo;
  final FakeExportWriter exportWriter;

  E2eAppSession({
    required this.sharedPrefs,
    required this.prefsRepo,
    required this.friendsRepo,
    required this.transactionsRepo,
    required this.exportWriter,
  });
}

class E2eHarness {
  E2eHarness._();

  static Future<E2eAppSession> createSession({
    Map<String, Object> initialPrefs = const {},
    List<Friend> seedFriends = const [],
    List<Transaction> seedTransactions = const [],
    bool exportShouldFail = false,
  }) async {
    SharedPreferences.setMockInitialValues(initialPrefs);
    final sharedPrefs = await SharedPreferences.getInstance();
    final prefsRepo = LocalPreferencesRepository(sharedPrefs);
    final friendsRepo = PersistentFriendsRepository(sharedPrefs);
    final transactionsRepo = PersistentTransactionsRepository(sharedPrefs);

    for (final friend in seedFriends) {
      await friendsRepo.addFriend(friend);
    }
    for (final tx in seedTransactions) {
      await transactionsRepo.addTransaction(tx);
    }

    return E2eAppSession(
      sharedPrefs: sharedPrefs,
      prefsRepo: prefsRepo,
      friendsRepo: friendsRepo,
      transactionsRepo: transactionsRepo,
      exportWriter: FakeExportWriter(shouldFail: exportShouldFail),
    );
  }

  static Future<void> launchApp(
    WidgetTester tester,
    E2eAppSession session, {
    Size viewport = const Size(390, 844),
  }) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          preferencesRepositoryProvider.overrideWithValue(session.prefsRepo),
          friendsRepositoryProvider.overrideWithValue(session.friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(
            session.transactionsRepo,
          ),
          exportWriterProvider.overrideWithValue(session.exportWriter),
        ],
        child: const BookkeepingApp(),
      ),
    );

    // Allow SplashView's 300ms readiness/animation delay to complete.
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
  }

  static Future<E2eAppSession> restartApp(
    WidgetTester tester,
    E2eAppSession previousSession, {
    Size viewport = const Size(390, 844),
  }) async {
    // Unmount old ProviderScope and GoRouter completely.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    // Recreate repositories backed by the same persisted SharedPreferences.
    final nextSession = E2eAppSession(
      sharedPrefs: previousSession.sharedPrefs,
      prefsRepo: LocalPreferencesRepository(previousSession.sharedPrefs),
      friendsRepo: PersistentFriendsRepository(previousSession.sharedPrefs),
      transactionsRepo: PersistentTransactionsRepository(
        previousSession.sharedPrefs,
      ),
      exportWriter: FakeExportWriter(),
    );

    await launchApp(tester, nextSession, viewport: viewport);
    return nextSession;
  }

  static Future<void> tapNavTab(WidgetTester tester, String label) async {
    final tabFinder = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );
    expect(tabFinder, findsOneWidget);
    await tester.tap(tabFinder);
    await tester.pumpAndSettle();
  }

  static Future<void> scrollAndTap(
    WidgetTester tester,
    Finder target, {
    double delta = 200,
  }) async {
    final verticalScrollable = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    if (verticalScrollable.evaluate().isNotEmpty) {
      await tester.scrollUntilVisible(
        target,
        delta,
        scrollable: verticalScrollable.first,
      );
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  static Future<void> tapDialogButton(
    WidgetTester tester,
    String buttonText,
  ) async {
    final buttonFinder = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(buttonText),
    );
    expect(buttonFinder, findsOneWidget);
    await tester.tap(buttonFinder);
    await tester.pumpAndSettle();
  }
}
