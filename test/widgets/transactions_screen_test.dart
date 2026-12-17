import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/features/transactions/transactions_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

class _FailingDeleteTransactionsRepository
    extends InMemoryTransactionsRepository {
  _FailingDeleteTransactionsRepository({super.initial});

  @override
  Future<void> deleteTransaction(String id) async {
    throw const StorageFailure('Disk write failed');
  }
}

class _FakeExportWriter implements ExportWriter {
  final bool shouldFail;
  String? lastFileName;
  String? lastContent;
  String? lastMimeType;

  _FakeExportWriter({this.shouldFail = false});

  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    if (shouldFail) {
      throw const StorageFailure('Disk full');
    }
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

void main() {
  testWidgets(
    'TransactionsView shows transaction list, grouping, search, and filter chips',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: TransactionsView()),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Title, Search & Grouping Header
      expect(find.text('Transactions'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('February 2026'), findsOneWidget);

      // Verify Filter Chips
      expect(find.widgetWithText(ChoiceChip, 'All'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Owed to me'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'I owe'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Settled'), findsOneWidget);

      // Verify Totals Footer Bar
      expect(find.text('Total You Owe'), findsOneWidget);
      expect(find.text('Total Owed to You'), findsOneWidget);
      expect(find.text('\$35.00'), findsOneWidget);
      expect(find.text('\$50.00'), findsOneWidget);

      // Verify List Items
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
      expect(find.text('Uber ride share'), findsOneWidget);
      expect(find.text('Coffee at Starbucks'), findsOneWidget);

      // Search by friend name
      await tester.enterText(find.byKey(const Key('tx_search_field')), 'Bob');
      await tester.pumpAndSettle();
      expect(find.text('Uber ride share'), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsNothing);

      // Clear search
      await tester.tap(find.byIcon(Icons.clear_rounded));
      await tester.pumpAndSettle();

      // Tap 'Settled' filter chip
      await tester.tap(find.widgetWithText(ChoiceChip, 'Settled'));
      await tester.pumpAndSettle();

      expect(find.text('Coffee at Starbucks'), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsNothing);
    },
  );

  testWidgets(
    'TransactionsView switches between List, Grid, and Table views and sorts items',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: TransactionsView()),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Grid view
      await tester.tap(find.byKey(const Key('tx_view_mode_grid')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tx_grid_view')), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);

      // Switch to Table view
      await tester.tap(find.byKey(const Key('tx_view_mode_table')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tx_table_view')), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Friend'), findsOneWidget);

      // Sort by Highest amount
      await tester.tap(find.byKey(const Key('tx_sort_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Highest').last);
      await tester.pumpAndSettle();
      expect(find.text('Sort: Highest'), findsOneWidget);

      // Filter by This Month (no 2026-02 items in 2026-12) -> shows empty state & clear
      await tester.ensureVisible(find.byKey(const Key('tx_date_range_button')));
      await tester.tap(find.byKey(const Key('tx_date_range_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('This Month').last);
      await tester.pumpAndSettle();
      expect(find.text('No Matching Transactions'), findsOneWidget);

      await tester.tap(find.text('Clear Filters'));
      await tester.pumpAndSettle();
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
    },
  );

  testWidgets('TransactionsView swipe-to-delete requires confirmation dialog', (
    tester,
  ) async {
    final friendsRepo = InMemoryFriendsRepository(initial: SampleData.friends);
    final txRepo = InMemoryTransactionsRepository(
      initial: [SampleData.tx1Credit],
    );
    final fakePrefs = FakePreferencesRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          friendsRepositoryProvider.overrideWithValue(friendsRepo),
          transactionsRepositoryProvider.overrideWithValue(txRepo),
          preferencesRepositoryProvider.overrideWithValue(fakePrefs),
        ],
        child: const MaterialApp(home: TransactionsView()),
      ),
    );
    await tester.pumpAndSettle();

    // Swipe endToStart to trigger delete confirmation
    await tester.drag(
      find.byKey(const ValueKey('tx_dismiss_tx1')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delete Transaction'), findsOneWidget);

    // Cancel preserves item
    await tester.tap(find.text(AppStrings.cancel));
    await tester.pumpAndSettle();
    expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
    expect((await txRepo.getTransactions()).length, equals(1));

    // Swipe again and confirm delete
    await tester.drag(
      find.byKey(const ValueKey('tx_dismiss_tx1')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(AppStrings.delete),
      ),
    );
    await tester.pumpAndSettle();

    expect((await txRepo.getTransactions()), isEmpty);
    expect(find.text('Transaction deleted'), findsOneWidget);
  });

  testWidgets(
    'TransactionsView CSV export confirms dialog and handles success and failure',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(currencyCode: 'EUR', currencySymbol: '€'),
      );
      final successWriter = _FakeExportWriter();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(successWriter),
          ],
          child: const MaterialApp(home: TransactionsView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tx_export_csv_button')));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Export?'), findsOneWidget);

      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();

      expect(successWriter.lastMimeType, equals('text/csv'));
      expect(successWriter.lastContent, contains('Dinner at Italian Bistro'));
      expect(find.text(AppStrings.exportSuccess), findsOneWidget);

      // Now test failure feedback
      await tester.pump(const Duration(seconds: 5));
      final failingWriter = _FakeExportWriter(shouldFail: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(failingWriter),
          ],
          child: MaterialApp(key: UniqueKey(), home: const TransactionsView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tx_export_csv_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.exportFailure), findsOneWidget);
    },
  );

  testWidgets(
    'TransactionsView renders cleanly in dark theme and 320dp compact width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: <Transaction>[...SampleData.transactions],
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: const TransactionsView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TransactionsView swipe-to-delete failure shows error snackbar and keeps Dismissible tree healthy on rebuild',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = _FailingDeleteTransactionsRepository(
        initial: [SampleData.tx1Credit],
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: TransactionsView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const ValueKey('tx_dismiss_tx1')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.delete),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Failed to delete transaction'),
        findsOneWidget,
      );
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);

      // Subsequent rebuilds (search / filter chip) must not crash Dismissible tree.
      await tester.enterText(
        find.byKey(const Key('tx_search_field')),
        'Dinner',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Owed to me'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TransactionsView export CSV shows Open and Show in Folder links in notification',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();
      final fakeWriter = _FakeExportWriter();
      final fakeOpener = _FakeTxExportOpener();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(fakeWriter),
            exportOpenerProvider.overrideWithValue(fakeOpener),
          ],
          child: const MaterialApp(home: TransactionsView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tx_export_csv_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Export'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.exportSuccess), findsOneWidget);
      expect(find.byKey(const Key('export_notif_open_button')), findsOneWidget);
      expect(
        find.byKey(const Key('export_notif_show_folder_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('export_notif_open_button')));
      await tester.pumpAndSettle();
      expect(fakeOpener.openedPaths.single, contains('/tmp/'));
      expect(fakeOpener.openedMimeTypes.single, equals('text/csv'));

      await tester.tap(
        find.byKey(const Key('export_notif_show_folder_button')),
      );
      await tester.pumpAndSettle();
      expect(fakeOpener.shownFolderPaths.single, contains('/tmp/'));
      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeTxExportOpener implements ExportOpener {
  final List<String> openedPaths = [];
  final List<String?> openedMimeTypes = [];
  final List<String> shownFolderPaths = [];

  @override
  bool get isSupported => true;

  @override
  Future<OpenResult> openDocument(String filePath, {String? mimeType}) async {
    openedPaths.add(filePath);
    openedMimeTypes.add(mimeType);
    return const OpenResult(success: true, message: 'Opened');
  }

  @override
  Future<OpenResult> showInFolder(String filePath) async {
    shownFolderPaths.add(filePath);
    return const OpenResult(success: true, message: 'Opened folder');
  }
}
