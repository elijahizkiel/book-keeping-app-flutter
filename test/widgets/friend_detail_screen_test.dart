import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/data/services/data_export_service.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/features/friends/friend_detail_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

void main() {
  testWidgets(
    'FriendDetailView displays profile with phone, net balance, and date-grouped history isolated from filters (B7)',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(
          currencyCode: 'EUR',
          currencySymbol: '€',
          dateFormatPreference: AppDateFormatPreference.iso,
        ),
      );

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: ThemeMode.dark,
                home: const FriendDetailView(friendId: 'f1'),
              );
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Mutate transactionFilterProvider to verify B7 isolation from filtered transactionsListProvider
      container.read(transactionFilterProvider.notifier).setSearchQuery('Uber');
      await tester.pumpAndSettle();

      // Profile Info (name, email, phone)
      expect(find.text('Alice Johnson'), findsOneWidget);
      expect(find.text('alice@example.com'), findsOneWidget);
      expect(find.text('555-0101'), findsOneWidget);

      // Dark-mode balance card surface (B7 fix)
      final balanceCard = tester.widget<AppCard>(
        find.byKey(const Key('friend_detail_balance_card')),
      );
      expect(balanceCard.backgroundColor, equals(AppColors.creditDarkSurface));

      // Per-Friend Balance
      expect(find.text('Alice Johnson owes you'), findsOneWidget);
      expect(find.text('€35.00'), findsOneWidget);

      // Actions
      expect(find.text('Add Expense'), findsOneWidget);
      expect(find.text('Settle All'), findsOneWidget);

      // Date-grouped Transaction History (ISO date format applied)
      expect(find.text('Transaction History'), findsOneWidget);
      expect(find.text('February 2026'), findsOneWidget);
      expect(find.text('2026-02-10'), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
      expect(find.text('Groceries reimbursement'), findsOneWidget);
    },
  );

  testWidgets(
    'FriendDetailView requires confirmation before Settle All and settles pending transactions',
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
          child: const MaterialApp(home: FriendDetailView(friendId: 'f1')),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Settle All -> confirmation dialog opens
      await tester.tap(
        find.byKey(const Key('friend_detail_settle_all_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Settle All Balances?'), findsOneWidget);

      // Cancel preserves pending balance
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Alice Johnson owes you'), findsOneWidget);

      // Confirm settles all pending transactions for Alice
      await tester.tap(
        find.byKey(const Key('friend_detail_settle_all_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Settle All').last);
      await tester.pumpAndSettle();

      expect(find.text('All Settled Up'), findsOneWidget);
      expect(
        find.text('All balances with Alice Johnson settled'),
        findsOneWidget,
      );
      final aliceTxs = await txRepo.getTransactionsByFriend('f1');
      expect(aliceTxs.every((t) => t.isSettled), isTrue);
    },
  );

  testWidgets(
    'FriendDetailView supports Edit navigation and Delete Friend with cascade confirmation at 320dp width',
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
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();

      String? navigatedTo;
      final router = GoRouter(
        initialLocation: '/friends/detail/f1',
        routes: [
          GoRoute(
            path: '/friends',
            builder: (_, _) => const Scaffold(body: Text('Friends Root')),
          ),
          GoRoute(
            path: '/friends/detail/:id',
            builder: (_, state) =>
                FriendDetailView(friendId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/friends/edit/:id',
            builder: (_, state) {
              navigatedTo = '/friends/edit/${state.pathParameters['id']}';
              return const Scaffold(body: Text('Edit Friend Route'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Open menu -> Edit Friend
      await tester.tap(find.byKey(const Key('friend_detail_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit Friend'));
      await tester.pumpAndSettle();
      expect(navigatedTo, equals('/friends/edit/f1'));

      // Return to detail and test Delete Friend with cascade confirmation
      router.go('/friends/detail/f1');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('friend_detail_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Friend'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Friend?'), findsOneWidget);
      expect(
        find.textContaining('permanently delete all associated transactions'),
        findsOneWidget,
      );

      // Confirm deletion
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(await friendsRepo.getFriendById('f1'), isNull);
      expect(await txRepo.getTransactionsByFriend('f1'), isEmpty);
      // Bob's transaction remains untouched
      expect(await txRepo.getTransactionsByFriend('f2'), hasLength(1));
    },
  );

  testWidgets(
    'FriendDetailView renders recoverable not-found state for missing friend ID',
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
          child: const MaterialApp(
            home: FriendDetailView(friendId: 'unknown-friend'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Friend not found'), findsOneWidget);
      expect(find.text('Go Back'), findsOneWidget);
    },
  );

  testWidgets(
    'FriendDetailView displays friend bank accounts, copies account number, and surfaces them when settling owed balance',
    (tester) async {
      String? copiedAccount;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedAccount =
                  (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final friendWithBanks = SampleData.friendBob.copyWith(
        bankAccounts: const [
          BankAccount(
            id: 'ba1',
            bankName: 'Chase',
            accountNumber: '1122334455',
          ),
          BankAccount(
            id: 'ba2',
            bankName: 'Dashen Bank',
            accountNumber: '5544332211',
          ),
        ],
      );
      final friendsRepo = InMemoryFriendsRepository(initial: [friendWithBanks]);
      final txRepo = InMemoryTransactionsRepository(
        initial: [SampleData.tx2Debt],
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
            home: FriendDetailView(friendId: friendWithBanks.id),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bank Accounts'), findsOneWidget);
      expect(find.text('Chase'), findsOneWidget);
      expect(find.text('1122334455'), findsOneWidget);
      expect(find.text('Dashen Bank'), findsOneWidget);
      expect(find.text('5544332211'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('copy_bank_account_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('copy_bank_account_0')));
      await tester.pumpAndSettle();
      expect(copiedAccount, equals('1122334455'));
      expect(find.text('Copied Chase account number'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('friend_detail_settle_all_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Settle All Balances?'), findsOneWidget);
      expect(find.text('Chase: 1122334455'), findsOneWidget);
      expect(find.text('Dashen Bank: 5544332211'), findsOneWidget);
    },
  );

  testWidgets(
    'FriendDetailView exports single-friend JSON, Tabulated Markdown, and 1 individual CSV via button & menu and copies preview',
    (tester) async {
      String? copiedPreview;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedPreview =
                  (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();
      final writer = _FakeFriendExportWriter();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(writer),
          ],
          child: const MaterialApp(home: FriendDetailView(friendId: 'f1')),
        ),
      );
      await tester.pumpAndSettle();

      // Entry point 1: Inline Export button
      await tester.ensureVisible(
        find.byKey(const Key('friend_detail_export_button')),
      );
      await tester.tap(find.byKey(const Key('friend_detail_export_button')));
      await tester.pumpAndSettle();

      // Default format: JSON (scoped to Alice, excludes Bob)
      final jsonPreview = tester.widget<SelectableText>(
        find.byKey(const Key('friend_export_preview_text')),
      );
      expect(jsonPreview.data, contains('Alice Johnson'));
      expect(jsonPreview.data, isNot(contains('Bob Smith')));

      // Save JSON
      await tester.ensureVisible(
        find.byKey(const Key('friend_export_save_button')),
      );
      await tester.tap(find.byKey(const Key('friend_export_save_button')));
      await tester.pumpAndSettle();
      expect(writer.exportedFiles, hasLength(1));
      expect(writer.lastMimeType, equals('application/json'));
      expect(writer.lastFileName, endsWith('.json'));

      // Switch to Tabulated Markdown
      await tester.tap(find.byKey(const Key('friend_export_format_markdown')));
      await tester.pumpAndSettle();
      final mdPreview = tester.widget<SelectableText>(
        find.byKey(const Key('friend_export_preview_text')),
      );
      expect(mdPreview.data, contains('# BookKeeping Export — Alice Johnson'));
      expect(mdPreview.data, contains('- Scope: friend'));
      expect(mdPreview.data, isNot(contains('Bob Smith')));

      // Copy Text
      await tester.ensureVisible(
        find.byKey(const Key('friend_export_copy_button')),
      );
      await tester.tap(find.byKey(const Key('friend_export_copy_button')));
      await tester.pumpAndSettle();
      expect(copiedPreview, equals(mdPreview.data));
      expect(find.text('Copied to clipboard'), findsOneWidget);

      // Save Markdown
      await tester.ensureVisible(
        find.byKey(const Key('friend_export_save_button')),
      );
      await tester.tap(find.byKey(const Key('friend_export_save_button')));
      await tester.pumpAndSettle();
      expect(writer.exportedFiles, hasLength(2));
      expect(writer.lastMimeType, equals('text/markdown'));
      expect(writer.lastFileName, endsWith('.md'));

      // Switch to CSV (Individual) -> 1 individual CSV file
      await tester.tap(find.byKey(const Key('friend_export_format_csv')));
      await tester.pumpAndSettle();
      final csvPreview = tester.widget<SelectableText>(
        find.byKey(const Key('friend_export_preview_text')),
      );
      expect(csvPreview.data, contains('FRIEND,f1,'));
      expect(csvPreview.data, contains(',f1,Alice Johnson,'));
      expect(csvPreview.data, isNot(contains('Bob Smith')));

      await tester.ensureVisible(
        find.byKey(const Key('friend_export_save_button')),
      );
      await tester.tap(find.byKey(const Key('friend_export_save_button')));
      await tester.pumpAndSettle();
      expect(writer.exportedFiles, hasLength(3));
      expect(writer.lastMimeType, equals('text/csv'));
      expect(writer.lastFileName, endsWith('.csv'));
      expect(find.text('Exported 1 individual CSV file!'), findsOneWidget);

      await tester.tap(find.byKey(const Key('friend_export_close_button')));
      await tester.pumpAndSettle();

      // Entry point 2: AppBar Overflow Menu -> Export Friend Data
      await tester.tap(find.byKey(const Key('friend_detail_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('friend_detail_export_menu_item')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('friend_export_preview_text')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('friend_export_close_button')));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'FriendDetailView friend-scoped import merges valid records and recomputes balance while rejecting mismatched/multi-friend payloads',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();
      final exportSvc = DataExportService(_FakeFriendExportWriter());

      final mismatchedBobJson = exportSvc.generateFriendBackupJson(
        friend: SampleData.friendBob,
        transactions: [
          Transaction(
            id: 'tx_bob_new',
            friendId: SampleData.friendBob.id,
            description: 'Bob Lunch',
            amountMinor: 1500,
            direction: TransactionDirection.owes,
            date: DateTime.utc(2026, 5, 1),
            createdAt: DateTime.utc(2026, 5, 1),
          ),
        ],
      );
      final multiFriendMd = exportSvc.generateTabulatedMarkdown(
        friends: SampleData.friends,
        transactions: SampleData.transactions,
      );
      final validAliceJson = exportSvc.generateFriendBackupJson(
        friend: SampleData.friendAlice,
        transactions: [
          Transaction(
            id: 'tx_alice_imported',
            friendId: SampleData.friendAlice.id,
            description: 'Imported Concert',
            amountMinor: 2500,
            direction: TransactionDirection.owedToUser,
            status: SettlementStatus.pending,
            date: DateTime.utc(2026, 5, 2),
            createdAt: DateTime.utc(2026, 5, 2),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: FriendDetailView(friendId: 'f1')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('\$35.00'), findsOneWidget);

      // 1. Open via menu item -> mismatched friend rejected with inline error
      await tester.tap(find.byKey(const Key('friend_detail_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('friend_detail_import_menu_item')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        mismatchedBobJson,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import_error_banner')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('import_error_banner')),
          matching: find.textContaining('Bob Smith'),
        ),
        findsOneWidget,
      );
      expect(
        await txRepo.getTransactions(null),
        hasLength(SampleData.transactions.length),
      );

      // 2. Multi-friend Markdown rejected with inline error
      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        multiFriendMd,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import_error_banner')), findsOneWidget);
      expect(find.textContaining('Multiple friends detected'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('import_cancel_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('import_cancel_button')));
      await tester.pumpAndSettle();
      expect(find.text('\$35.00'), findsOneWidget);

      // 3. Open via inline Import button -> valid Alice JSON merges and recomputes balance ($35 + $25 = $60)
      await tester.ensureVisible(
        find.byKey(const Key('friend_detail_import_button')),
      );
      await tester.tap(find.byKey(const Key('friend_detail_import_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('import_content_field')),
        validAliceJson,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import_submit_button')));
      await tester.tap(find.byKey(const Key('import_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('\$60.00'), findsOneWidget);
      expect(find.text('Imported Concert'), findsOneWidget);
      expect(find.text('Dinner at Italian Bistro'), findsOneWidget);
      expect(await txRepo.getTransactionsByFriend('f2'), hasLength(1));
    },
  );

  testWidgets(
    'FriendDetailView FriendExportSheet status banner shows Open and Show in Folder links and surfaces open errors',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: SampleData.transactions,
      );
      final fakePrefs = FakePreferencesRepository();
      final fakeWriter = _FakeFriendExportWriter();
      final fakeOpener = _FakeFriendExportOpener();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            transactionsRepositoryProvider.overrideWithValue(txRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
            exportWriterProvider.overrideWithValue(fakeWriter),
            exportOpenerProvider.overrideWithValue(fakeOpener),
          ],
          child: const MaterialApp(home: FriendDetailView(friendId: 'f1')),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('friend_detail_export_button')),
      );
      await tester.tap(find.byKey(const Key('friend_detail_export_button')));
      await tester.pumpAndSettle();

      // Save JSON -> banner displays Open & Show in Folder
      await tester.ensureVisible(
        find.byKey(const Key('friend_export_save_button')),
      );
      await tester.tap(find.byKey(const Key('friend_export_save_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('export_banner_open_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('export_banner_show_folder_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('export_banner_open_button')));
      await tester.pumpAndSettle();
      expect(fakeOpener.openedPaths.last, contains('.json'));
      expect(fakeOpener.openedMimeTypes.last, equals('application/json'));

      await tester.tap(
        find.byKey(const Key('export_banner_show_folder_button')),
      );
      await tester.pumpAndSettle();
      expect(fakeOpener.shownFolderPaths.last, contains('.json'));

      // Switching format clears previous banner -> Save CSV -> test open failure banner message
      await tester.tap(find.byKey(const Key('friend_export_format_csv')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('friend_export_status_banner')),
        findsNothing,
      );

      await tester.ensureVisible(
        find.byKey(const Key('friend_export_save_button')),
      );
      await tester.tap(find.byKey(const Key('friend_export_save_button')));
      await tester.pumpAndSettle();

      fakeOpener.nextResult = const OpenResult(
        success: false,
        message: 'No CSV app installed',
      );
      await tester.tap(find.byKey(const Key('export_banner_open_button')));
      await tester.pumpAndSettle();
      expect(fakeOpener.openedMimeTypes.last, equals('text/csv'));
      expect(
        find.byKey(const Key('export_banner_open_error_text')),
        findsOneWidget,
      );
      expect(find.text('No CSV app installed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _FakeFriendExportWriter implements ExportWriter {
  final List<String> exportedFiles = [];
  String? lastFileName;
  String? lastContent;
  String? lastMimeType;

  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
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

class _FakeFriendExportOpener implements ExportOpener {
  OpenResult nextResult = const OpenResult(success: true, message: 'Opened');
  final List<String> openedPaths = [];
  final List<String?> openedMimeTypes = [];
  final List<String> shownFolderPaths = [];

  @override
  bool get isSupported => true;

  @override
  Future<OpenResult> openDocument(String filePath, {String? mimeType}) async {
    openedPaths.add(filePath);
    openedMimeTypes.add(mimeType);
    return nextResult;
  }

  @override
  Future<OpenResult> showInFolder(String filePath) async {
    shownFolderPaths.add(filePath);
    return nextResult;
  }
}
