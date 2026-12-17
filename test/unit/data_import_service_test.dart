import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/data/services/data_export_service.dart';
import 'package:bookkeeping_app/data/services/data_import_service.dart';
import 'package:bookkeeping_app/domain/entities/balance_summary.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/data_transfer.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/repositories/friends_repository.dart';
import 'package:bookkeeping_app/domain/repositories/transactions_repository.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';

class _NoopExportWriter implements ExportWriter {
  @override
  Future<ExportResult> writeExport({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    return ExportResult(success: true, filePath: fileName, message: 'ok');
  }
}

class _MockFriendsRepo extends Mock implements FriendsRepository {}

class _MockTransactionsRepo extends Mock implements TransactionsRepository {}

void main() {
  late DataExportService exportService;
  late DataImportService importService;

  setUp(() {
    exportService = DataExportService(_NoopExportWriter());
    importService = const DataImportService();
  });

  final alice = Friend(
    id: 'f_alice',
    name: 'Alice Johnson',
    email: 'alice@example.com',
    phone: '+1 555-0101',
    avatarUrl: 'https://example.com/alice.png',
    bankAccounts: const [
      BankAccount(id: 'ba1', bankName: 'Bank: One', accountNumber: '1234-5678'),
      BankAccount(id: 'ba2', bankName: 'Chase', accountNumber: '98765432'),
    ],
    createdAt: DateTime.utc(2026, 1, 1, 8, 0),
  );

  final bob = Friend(
    id: 'f_bob',
    name: 'Bob Smith',
    email: 'bob@example.com',
    createdAt: DateTime.utc(2026, 1, 2, 9, 0),
  );

  final txAlicePending = Transaction(
    id: 'tx_1',
    friendId: 'f_alice',
    description: 'Dinner | Split \\ Share',
    amountMinor: 5025,
    direction: TransactionDirection.owedToUser,
    status: SettlementStatus.pending,
    category: 'Food',
    currencyCode: 'USD',
    currencySymbol: '\$',
    date: DateTime.utc(2026, 4, 2, 18, 0),
    notes: 'Line 1\nLine 2',
    createdAt: DateTime.utc(2026, 4, 2, 18, 0),
  );

  final txBobSettled = Transaction(
    id: 'tx_2',
    friendId: 'f_bob',
    description: 'Taxi, "Airport"',
    amountMinor: 1200,
    direction: TransactionDirection.owes,
    status: SettlementStatus.settled,
    category: 'Travel',
    currencyCode: 'EUR',
    currencySymbol: '€',
    date: DateTime.utc(2026, 4, 3, 9, 0),
    notes: 'Paid cash',
    createdAt: DateTime.utc(2026, 4, 3, 9, 0),
    updatedAt: DateTime.utc(2026, 4, 4, 10, 0),
  );

  group('JSON Import & Validation', () {
    test('round-trips full backup JSON and ignores preferences', () async {
      const prefs = UserPreferences(
        hasCompletedOnboarding: true,
        themePreference: AppThemePreference.dark,
        currencyCode: 'GBP',
        currencySymbol: '£',
        userName: 'Foreign User',
      );
      final jsonText = exportService.generateFullBackupJson(
        friends: [alice, bob],
        transactions: [txAlicePending, txBobSettled],
        preferences: prefs,
        exportedAt: DateTime.utc(2026, 5, 1),
      );

      final parsed = importService.parseJson(jsonText);
      expect(parsed.detectedFormat, equals(DataTransferFormat.json));
      expect(parsed.friends, hasLength(2));
      expect(parsed.transactions, hasLength(2));
      expect(parsed.friends.first.bankAccounts, hasLength(2));
      expect(
        parsed.transactions[1].updatedAt,
        equals(DateTime.utc(2026, 4, 4, 10, 0)),
      );

      // Verify preferences in JSON never leak or alter anything on merge
      final friendsRepo = InMemoryFriendsRepository();
      final txRepo = InMemoryTransactionsRepository();
      final summary = await importService.importText(
        content: jsonText,
        fileName: 'backup.json',
        friendsRepo: friendsRepo,
        transactionsRepo: txRepo,
      );
      expect(summary.friendsAdded, equals(2));
      expect(summary.transactionsAdded, equals(2));
      expect(await friendsRepo.getFriends(), hasLength(2));
      expect(await txRepo.getTransactions(null), hasLength(2));
    });

    test('round-trips single-friend backup JSON', () {
      final friendJson = exportService.generateFriendBackupJson(
        friend: alice,
        transactions: [txAlicePending, txBobSettled],
      );
      final parsed = importService.parseJson(friendJson);
      expect(parsed.friends, hasLength(1));
      expect(parsed.friends.single.id, equals('f_alice'));
      expect(parsed.transactions, hasLength(1));
      expect(parsed.transactions.single.id, equals('tx_1'));
    });

    test('rejects invalid schemaVersion, malformed/empty/non-object JSON, and invalid fields', () {
      final validTx = {
        'id': 'tx_1',
        'friendId': 'f1',
        'description': 'Coffee',
        'amountMinor': 500,
        'direction': 0,
        'status': 0,
        'date': '2026-04-02T10:00:00.000Z',
        'createdAt': '2026-04-02T10:00:00.000Z',
      };
      final validFriend = {
        'id': 'f1',
        'name': 'Alice',
        'createdAt': '2026-04-01T10:00:00.000Z',
      };

      final invalidJsonPayloads = <String, String>{
        'empty': '   ',
        'malformed': '{bad json',
        'array root': '[{"id":"1"}]',
        'primitive root': '42',
        'missing keys': '{"exportedAt":"2026-05-01T00:00:00Z"}',
        'empty arrays': '{"schemaVersion":1,"friends":[],"transactions":[]}',
        'schemaVersion 2': jsonEncode({
          'schemaVersion': 2,
          'friends': [validFriend],
          'transactions': [],
        }),
        'schemaVersion string': jsonEncode({
          'schemaVersion': '1',
          'friends': [validFriend],
          'transactions': [],
        }),
        'negative amountMinor': jsonEncode({
          'friends': [validFriend],
          'transactions': [
            {...validTx, 'amountMinor': -50},
          ],
        }),
        'zero amountMinor': jsonEncode({
          'friends': [validFriend],
          'transactions': [
            {...validTx, 'amountMinor': 0},
          ],
        }),
        'double amountMinor': jsonEncode({
          'friends': [validFriend],
          'transactions': [
            {...validTx, 'amountMinor': 12.5},
          ],
        }),
        'overflow amountMinor': jsonEncode({
          'friends': [validFriend],
          'transactions': [
            {...validTx, 'amountMinor': 9007199254740992},
          ],
        }),
        'invalid date': jsonEncode({
          'friends': [validFriend],
          'transactions': [
            {...validTx, 'date': '2026-02-30T10:00:00.000Z'},
          ],
        }),
        'invalid friend createdAt': jsonEncode({
          'friends': [
            {...validFriend, 'createdAt': 'not-a-date'},
          ],
          'transactions': [],
        }),
        'invalid direction': jsonEncode({
          'friends': [validFriend],
          'transactions': [
            {...validTx, 'direction': 99},
          ],
        }),
        'invalid direction string': jsonEncode({
          'friends': [validFriend],
          'transactions': [
            {...validTx, 'direction': 'sideways'},
          ],
        }),
      };

      for (final entry in invalidJsonPayloads.entries) {
        expect(
          () => importService.parseJson(entry.value),
          throwsA(isA<ValidationFailure>()),
          reason: 'Expected ValidationFailure for case: ${entry.key}',
        );
      }
    });
  });

  group('Tabulated Markdown Import & Validation', () {
    test('round-trips full and friend-scoped tabulated Markdown with escaping and bank colons', () {
      final fullMd = exportService.generateTabulatedMarkdown(
        friends: [alice, bob],
        transactions: [txAlicePending, txBobSettled],
      );

      final parsedFull = importService.parseTabulatedMarkdown(fullMd);
      expect(parsedFull.detectedFormat, equals(DataTransferFormat.markdown));
      expect(parsedFull.friends, hasLength(2));
      expect(parsedFull.transactions, hasLength(2));

      final parsedAlice = parsedFull.friends.firstWhere(
        (f) => f.id == 'f_alice',
      );
      expect(parsedAlice.bankAccounts, hasLength(2));
      expect(parsedAlice.bankAccounts[0].bankName, equals('Bank: One'));
      expect(parsedAlice.bankAccounts[0].accountNumber, equals('1234-5678'));

      final parsedTx1 = parsedFull.transactions.firstWhere(
        (t) => t.id == 'tx_1',
      );
      expect(parsedTx1.description, equals('Dinner | Split \\ Share'));
      expect(parsedTx1.notes, equals('Line 1\nLine 2'));
      expect(parsedTx1.amountMinor, equals(5025));
      expect(parsedTx1.direction, equals(TransactionDirection.owedToUser));

      // Friend-scoped Markdown
      final friendMd = exportService.generateTabulatedMarkdown(
        friends: [alice, bob],
        transactions: [txAlicePending, txBobSettled],
        scopeFriend: alice,
      );
      final parsedScoped = importService.parseTabulatedMarkdown(friendMd);
      expect(parsedScoped.friends, hasLength(1));
      expect(parsedScoped.transactions, hasLength(1));
      expect(parsedScoped.transactions.single.id, equals('tx_1'));
    });

    test('parses friends-only with empty transactions table, transactions-only, escaped a\\\\|b, strict dates, and Amount fallback', () {
      // Friends-only with empty ## Transactions table
      const friendsOnlyWithEmptyTx = '''
## Friends

| ID | Name | Email | Phone | Bank Accounts | Created At |
| -- | ---- | ----- | ----- | ------------- | ---------- |
| f1 | Clara | clara@example.com | | Bank: Alpha: 9999 | 2026-01-01T00:00:00Z |

## Transactions

| ID | Date | Friend ID | Friend | Description | Category | Direction | Status | Currency | Amount Minor | Amount | Notes |
| -- | ---- | --------- | ------ | ----------- | -------- | --------- | ------ | -------- | -----------: | -----: | ----- |
''';
      final friendsOnly = importService.parseTabulatedMarkdown(
        friendsOnlyWithEmptyTx.replaceAll('| -- |', '| --- |'),
      );
      expect(friendsOnly.friends, hasLength(1));
      expect(
        friendsOnly.friends.single.bankAccounts.single.bankName,
        equals('Bank: Alpha'),
      );
      expect(friendsOnly.transactions, isEmpty);

      // Transactions-only with a\\|b splitting across Description | Category
      // (escaped backslash before unescaped pipe), a\|b literal pipe, <br>
      // multiline notes, 3 strict date formats, and Amount fallback.
      const txOnlyMd = r'''
## Transactions

| ID | Date | Friend | Description | Category | Direction | Status | Currency | Amount | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | ---: | --- |
| t_iso | 2026-04-02 | Alice | a\\|b | Owed to you | Pending | USD | $50.25 | First<br>Second |
| t_mmm | Apr 03, 2026 | Bob | a\|b | Drinks | You owe | Settled | EUR | €12.50 | |
| t_dmy | 04/04/2026 | Clara | Lunch | Food | You owe | Pending | ETB | Br 100.00 | Note<br/>End |
''';
      final txOnly = importService.parseTabulatedMarkdown(txOnlyMd);
      expect(txOnly.friends, isEmpty);
      expect(txOnly.transactions, hasLength(3));
      expect(txOnly.transactions[0].description, equals(r'a\'));
      expect(txOnly.transactions[0].category, equals('b'));
      expect(txOnly.transactions[0].notes, equals('First\nSecond'));
      expect(txOnly.transactions[0].amountMinor, equals(5025));
      expect(txOnly.transactions[1].description, equals('a|b'));
      expect(txOnly.transactions[1].date, equals(DateTime(2026, 4, 3)));
      expect(txOnly.transactions[1].amountMinor, equals(1250));
      expect(txOnly.transactions[2].date, equals(DateTime(2026, 4, 4)));
      expect(txOnly.transactions[2].amountMinor, equals(10000));
      expect(txOnly.transactions[2].notes, equals('Note\nEnd'));
      expect(
        txOnly.inferredFriendNames.values,
        containsAll(['Alice', 'Bob', 'Clara']),
      );
    });

    test('rejects invalid Markdown inputs (malformed separator, column mismatch, empty ID, negative Amount, bad dates, prose)', () {
      final invalidMarkdown = <String, String>{
        'empty': '',
        'prose only': '# Just a heading\nSome paragraph text.',
        'missing separator': '| ID | Name |\n| f1 | Alice |',
        'malformed separator': '| ID | Name |\n| -- | --- |\n| f1 | Alice |',
        'column count mismatch':
            '| ID | Name |\n| --- | --- |\n| f1 | Alice | Extra |',
        'empty ID': '| ID | Name | Created At |\n| --- | --- | --- |\n|  | Alice | 2026-01-01 |',
        'invalid date calendar': '| ID | Date | Friend | Description | Direction | Status | Amount |\n| --- | --- | --- | --- | --- | --- | ---: |\n| t1 | 31/02/2026 | Bob | Tea | You owe | Pending | \$5.00 |',
        'negative Amount fallback': '| ID | Date | Friend | Description | Direction | Status | Amount |\n| --- | --- | --- | --- | --- | --- | ---: |\n| t1 | 2026-04-01 | Bob | Tea | You owe | Pending | -\$5.00 |',
      };

      for (final entry in invalidMarkdown.entries) {
        expect(
          () => importService.parseTabulatedMarkdown(entry.value),
          throwsA(isA<ValidationFailure>()),
          reason: 'Expected ValidationFailure for Markdown case: ${entry.key}',
        );
      }
    });
  });

  group('CSV Import & Validation', () {
    test('round-trips single and multi-file per-individual CSVs', () {
      final singleCsv = exportService.generatePerIndividualCsvs(
        friends: [alice],
        transactions: [txAlicePending],
      );
      final parsedSingle = importService.parseCsvFiles([
        ImportedFilePayload(
          fileName: singleCsv.single.fileName,
          content: singleCsv.single.content,
        ),
      ]);
      expect(parsedSingle.detectedFormat, equals(DataTransferFormat.csv));
      expect(parsedSingle.friends, hasLength(1));
      expect(parsedSingle.transactions, hasLength(1));
      expect(parsedSingle.transactions.single.notes, equals('Line 1\nLine 2'));

      final multiCsv = exportService.generatePerIndividualCsvs(
        friends: [alice, bob],
        transactions: [txAlicePending, txBobSettled],
      );
      expect(multiCsv, hasLength(2));
      final parsedMulti = importService.parseCsvFiles(
        multiCsv
            .map(
              (f) =>
                  ImportedFilePayload(fileName: f.fileName, content: f.content),
            )
            .toList(),
      );
      expect(parsedMulti.friends, hasLength(2));
      expect(parsedMulti.transactions, hasLength(2));
    });

    test('round-trips flat generateTransactionsCsv across all 3 date formats, BOM, CRLF, and multiline quoted fields', () {
      for (final dateFmt in AppDateFormatPreference.values) {
        final flatCsv = exportService.generateTransactionsCsv(
          [txAlicePending, txBobSettled],
          friendNames: {'f_alice': 'Alice Johnson', 'f_bob': 'Bob Smith'},
          dateFormat: dateFmt,
        );
        // Add UTF-8 BOM and CRLF record endings while keeping \n inside quoted notes
        final bomCrlf =
            '\uFEFF${flatCsv.replaceAll('\n', '\r\n').replaceAll('"Line 1\r\nLine 2"', '"Line 1\nLine 2"')}';
        final parsed = importService.parseCsvFiles([
          ImportedFilePayload(
            fileName: 'flat_${dateFmt.name}.csv',
            content: bomCrlf,
          ),
        ]);
        expect(parsed.friends, isEmpty);
        expect(parsed.transactions, hasLength(2));
        expect(
          parsed.transactions[0].description,
          equals('Dinner | Split \\ Share'),
        );
        expect(parsed.transactions[0].notes, equals('Line 1\nLine 2'));
        expect(parsed.transactions[1].description, equals('Taxi, "Airport"'));
        expect(
          parsed.inferredFriendNames.values,
          containsAll(['Alice Johnson', 'Bob Smith']),
        );
      }
    });

    test('rejects unclosed quotes, header-only CSV, empty CSV, and bad columns', () {
      const validHeader =
          'ID,Date,Friend,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes';

      final invalidCsvs = <String, String>{
        'empty': '',
        'header-only flat CSV': '$validHeader\n',
        'unclosed quote':
            '$validHeader\nt1,2026-04-01,Alice,"Unclosed,Food,You owe,Pending,USD,500,\$5.00,',
        'inconsistent column count': '$validHeader\nt1,2026-04-01,Alice',
        'empty ID in flat CSV':
            '$validHeader\n,2026-04-01,Alice,Lunch,Food,You owe,Pending,USD,500,\$5.00,',
        'per-individual header only': 'RecordType,ID,Date,FriendID,FriendName,Email,Phone,BankAccounts,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes\n',
      };

      for (final entry in invalidCsvs.entries) {
        expect(
          () => importService.parseCsvFiles([
            ImportedFilePayload(fileName: 'bad.csv', content: entry.value),
          ]),
          throwsA(isA<ValidationFailure>()),
          reason: 'Expected ValidationFailure for CSV case: ${entry.key}',
        );
      }
    });
  });

  group('Auto Format Detection & Multi-File Rules', () {
    test('detects JSON, Markdown, and CSV automatically and rejects multi-file JSON/Markdown', () {
      final jsonText = exportService.generateFriendBackupJson(
        friend: alice,
        transactions: [txAlicePending],
      );
      final mdText = exportService.generateTabulatedMarkdown(
        friends: [alice],
        transactions: [txAlicePending],
      );
      final csvFiles = exportService.generatePerIndividualCsvs(
        friends: [alice, bob],
        transactions: [txAlicePending, txBobSettled],
      );

      expect(
        importService.detectFormat([
          ImportedFilePayload(fileName: 'pasted.txt', content: jsonText),
        ]),
        equals(DataTransferFormat.json),
      );
      expect(
        importService.detectFormat([
          ImportedFilePayload(fileName: 'pasted.txt', content: mdText),
        ]),
        equals(DataTransferFormat.markdown),
      );
      expect(
        importService.detectFormat(
          csvFiles
              .map(
                (f) => ImportedFilePayload(
                  fileName: f.fileName,
                  content: f.content,
                ),
              )
              .toList(),
        ),
        equals(DataTransferFormat.csv),
      );

      // Multi-file JSON or Markdown rejected (both auto and explicit)
      expect(
        () => importService.detectFormat([
          ImportedFilePayload(fileName: 'a.json', content: jsonText),
          ImportedFilePayload(fileName: 'b.json', content: jsonText),
        ]),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => importService.detectFormat([
          ImportedFilePayload(fileName: 'a.md', content: mdText),
          ImportedFilePayload(fileName: 'b.md', content: mdText),
        ]),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => importService.detectFormat([
          ImportedFilePayload(
            fileName: 'a.csv',
            content: csvFiles.first.content,
          ),
          ImportedFilePayload(fileName: 'b.json', content: jsonText),
        ]),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('R3 Merge Integrity, Scoped Guards, & Atomic Rollback', () {
    test('preserves pre-existing records, merges friend metadata/banks/earliest createdAt, deduplicates transactions, and updates derived balances', () async {
      final existingAlice = Friend(
        id: 'f_alice_local',
        name: 'Alice Johnson',
        email: 'alice@example.com',
        phone: null,
        avatarUrl: null,
        bankAccounts: const [
          BankAccount(
            id: 'ba_old',
            bankName: 'Chase',
            accountNumber: '98765432',
          ),
        ],
        createdAt: DateTime.utc(2026, 2, 1),
      );
      final existingCharlie = Friend(
        id: 'f_charlie',
        name: 'Charlie Brown',
        createdAt: DateTime.utc(2026, 1, 15),
      );
      final existingTxLocal = Transaction(
        id: 'tx_1',
        friendId: 'f_alice_local',
        description: 'Local Edited Settlement',
        amountMinor: 5025,
        direction: TransactionDirection.owedToUser,
        status: SettlementStatus.settled, // locally settled!
        date: DateTime.utc(2026, 4, 2),
        notes: 'Keep local edit',
        createdAt: DateTime.utc(2026, 4, 2),
      );
      final preExistingCharlieTx = Transaction(
        id: 'tx_charlie_1',
        friendId: 'f_charlie',
        description: 'Pre-existing Dinner',
        amountMinor: 2000,
        direction: TransactionDirection.owes,
        status: SettlementStatus.pending,
        date: DateTime.utc(2026, 3, 20),
        createdAt: DateTime.utc(2026, 3, 20),
      );

      final friendsRepo = InMemoryFriendsRepository(
        initial: [existingAlice, existingCharlie],
      );
      final txRepo = InMemoryTransactionsRepository(
        initial: [existingTxLocal, preExistingCharlieTx],
      );

      // Imported Alice has earlier createdAt, missing local fields (phone, avatarUrl),
      // one overlapping bank account ('chase' / '98765432'), and one new bank account.
      final importedAlice = Friend(
        id: 'f_alice_ext',
        name: 'alice johnson', // matched by normalizedName, must keep 'Alice Johnson'
        email: 'other@example.com', // existing email must NOT be overwritten
        phone: '+1 555-9999',
        avatarUrl: 'https://example.com/a.png',
        bankAccounts: const [
          BankAccount(
            id: 'ba_dup',
            bankName: 'chase',
            accountNumber: '98765432',
          ),
          BankAccount(
            id: 'ba_new',
            bankName: 'Monzo',
            accountNumber: '11223344',
          ),
        ],
        createdAt: DateTime.utc(2026, 1, 1), // earlier!
      );
      final newTxAlice = Transaction(
        id: 'tx_alice_new',
        friendId: 'f_alice_ext',
        description: 'Concert Ticket',
        amountMinor: 7500,
        direction: TransactionDirection.owedToUser,
        status: SettlementStatus.pending,
        date: DateTime.utc(2026, 4, 10),
        createdAt: DateTime.utc(2026, 4, 10),
      );
      final duplicateTx1 = txAlicePending.copyWith(
        id: 'tx_1',
        friendId: 'f_alice_ext',
        status: SettlementStatus.pending,
      );

      final summary = await importService.mergeBundle(
        bundle: ParsedImportBundle(
          detectedFormat: DataTransferFormat.json,
          friends: [importedAlice, bob],
          transactions: [duplicateTx1, newTxAlice, txBobSettled],
        ),
        friendsRepo: friendsRepo,
        transactionsRepo: txRepo,
      );

      expect(summary.friendsAdded, equals(1)); // Bob
      expect(summary.friendsMerged, equals(1)); // Alice
      expect(summary.transactionsAdded, equals(2)); // newTxAlice + txBobSettled
      expect(summary.transactionsSkipped, equals(1)); // tx_1 skipped

      final allFriends = await friendsRepo.getFriends();
      expect(
        allFriends.map((f) => f.id),
        containsAll(['f_alice_local', 'f_charlie', 'f_bob']),
      );

      final mergedAlice = allFriends.firstWhere((f) => f.id == 'f_alice_local');
      expect(mergedAlice.name, equals('Alice Johnson'));
      expect(mergedAlice.email, equals('alice@example.com'));
      expect(mergedAlice.phone, equals('+1 555-9999'));
      expect(mergedAlice.avatarUrl, equals('https://example.com/a.png'));
      expect(mergedAlice.bankAccounts, hasLength(2));
      expect(mergedAlice.createdAt, equals(DateTime.utc(2026, 1, 1)));

      final allTxs = await txRepo.getTransactions(null);
      expect(allTxs, hasLength(4));
      final keptTx1 = allTxs.firstWhere((t) => t.id == 'tx_1');
      expect(keptTx1.isSettled, isTrue);
      expect(keptTx1.notes, equals('Keep local edit'));

      // Derived balance checks: pending transactions are preExistingCharlieTx (owes 2000) + newTxAlice (owedToUser 7500)
      final balance = BalanceSummary.fromTransactions(allTxs);
      expect(balance.owedToUserMinor, equals(7500));
      expect(balance.owedByUserMinor, equals(2000));
      expect(balance.netBalanceMinor, equals(5500));
    });

    test('resolves inferredFriendNames in global import and rejects intra-batch conflicts or blank inferred names', () async {
      final friendsRepo = InMemoryFriendsRepository(initial: [alice]);
      final txRepo = InMemoryTransactionsRepository();

      // Flat CSV matching Alice by name and creating Bob from inferred name
      const flatCsv =
          'ID,Date,Friend,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes\n'
          't_a,2026-04-01,Alice Johnson,Tea,Food,Owed to you,Pending,USD,350,\$3.50,\n'
          't_b,2026-04-05,Bob Builder,Tools,General,You owe,Pending,USD,1000,\$10.00,\n';

      final summary = await importService.importPayloads(
        files: const [
          ImportedFilePayload(fileName: 'flat.csv', content: flatCsv),
        ],
        friendsRepo: friendsRepo,
        transactionsRepo: txRepo,
      );
      expect(summary.friendsAdded, equals(1)); // Bob Builder
      expect(summary.friendsUnchanged, equals(1)); // Alice Johnson
      expect(summary.transactionsAdded, equals(2));

      // Blank Friend name in global import rejected before mutation
      const blankFriendCsv =
          'ID,Date,Friend,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes\n'
          't_blank,2026-04-06,,Mystery,Food,You owe,Pending,USD,300,\$3.00,\n';
      await expectLater(
        () => importService.importPayloads(
          files: const [
            ImportedFilePayload(fileName: 'blank.csv', content: blankFriendCsv),
          ],
          friendsRepo: friendsRepo,
          transactionsRepo: txRepo,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await txRepo.getTransactions(null), hasLength(2));

      // Intra-batch conflicting friend records sharing same ID with different names
      await expectLater(
        () => importService.mergeBundle(
          bundle: ParsedImportBundle(
            detectedFormat: DataTransferFormat.json,
            friends: [
              Friend(
                id: 'same_id',
                name: 'Person A',
                createdAt: DateTime.utc(2026, 1, 1),
              ),
              Friend(
                id: 'same_id',
                name: 'Person B',
                createdAt: DateTime.utc(2026, 1, 2),
              ),
            ],
            transactions: const [],
          ),
          friendsRepo: friendsRepo,
          transactionsRepo: txRepo,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('validates friend-scoped targetFriendId (NotFoundFailure, mismatched friend, multi-friend rejection, blank inferred allowed)', () async {
      final friendsRepo = InMemoryFriendsRepository(initial: [alice, bob]);
      final txRepo = InMemoryTransactionsRepository();

      // Unknown targetFriendId -> NotFoundFailure
      await expectLater(
        () => importService.mergeBundle(
          bundle: ParsedImportBundle(
            detectedFormat: DataTransferFormat.json,
            friends: [alice],
            transactions: [txAlicePending],
          ),
          friendsRepo: friendsRepo,
          transactionsRepo: txRepo,
          targetFriendId: 'missing_friend',
        ),
        throwsA(isA<NotFoundFailure>()),
      );

      // Multi-friend payload -> ValidationFailure
      await expectLater(
        () => importService.mergeBundle(
          bundle: ParsedImportBundle(
            detectedFormat: DataTransferFormat.json,
            friends: [alice, bob],
            transactions: [txAlicePending, txBobSettled],
          ),
          friendsRepo: friendsRepo,
          transactionsRepo: txRepo,
          targetFriendId: 'f_alice',
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Mismatched friend -> ValidationFailure and store untouched
      await expectLater(
        () => importService.mergeBundle(
          bundle: ParsedImportBundle(
            detectedFormat: DataTransferFormat.json,
            friends: [bob],
            transactions: [txBobSettled],
          ),
          friendsRepo: friendsRepo,
          transactionsRepo: txRepo,
          targetFriendId: 'f_alice',
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(await txRepo.getTransactions(null), isEmpty);

      // Flat CSV with blank Friend column succeeds when scoped to targetFriendId
      const scopedBlankCsv =
          'ID,Date,Friend,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes\n'
          'tx_scoped,2026-04-06,,Book,General,Owed to you,Pending,USD,999,\$9.99,\n';
      final summary = await importService.importPayloads(
        files: const [
          ImportedFilePayload(fileName: 'scoped.csv', content: scopedBlankCsv),
        ],
        friendsRepo: friendsRepo,
        transactionsRepo: txRepo,
        targetFriendId: 'f_alice',
      );
      expect(summary.transactionsAdded, equals(1));
      final saved = (await txRepo.getTransactions(null)).single;
      expect(saved.friendId, equals('f_alice'));
    });

    test('pre-flight validation leaves store untouched and rolls back friends when transactionsRepo.replaceAll fails (even if rollback throws)', () async {
      final mockFriendsRepo = _MockFriendsRepo();
      final mockTxRepo = _MockTransactionsRepo();

      when(() => mockFriendsRepo.getFriends()).thenAnswer((_) async => [alice]);
      when(() => mockTxRepo.getTransactions(null))
          .thenAnswer((_) async => [txAlicePending]);

      // Pre-flight failure (unknown friend ID on tx without inferred name) never calls replaceAll
      await expectLater(
        () => importService.mergeBundle(
          bundle: ParsedImportBundle(
            detectedFormat: DataTransferFormat.json,
            friends: const [],
            transactions: [txBobSettled.copyWith(friendId: 'unknown_friend')],
          ),
          friendsRepo: mockFriendsRepo,
          transactionsRepo: mockTxRepo,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      verifyNever(() => mockFriendsRepo.replaceAll(any()));
      verifyNever(() => mockTxRepo.replaceAll(any()));

      // Cross-repo rollback when transactionsRepo.replaceAll throws StorageFailure
      var replaceFriendsCount = 0;
      when(() => mockFriendsRepo.replaceAll(any())).thenAnswer((_) async {
        replaceFriendsCount++;
      });
      when(() => mockTxRepo.replaceAll(any()))
          .thenThrow(const StorageFailure('Transactions write failed'));

      await expectLater(
        () => importService.mergeBundle(
          bundle: ParsedImportBundle(
            detectedFormat: DataTransferFormat.json,
            friends: [bob],
            transactions: [txBobSettled],
          ),
          friendsRepo: mockFriendsRepo,
          transactionsRepo: mockTxRepo,
        ),
        throwsA(
          isA<StorageFailure>().having(
            (e) => e.message,
            'message',
            equals('Transactions write failed'),
          ),
        ),
      );
      expect(replaceFriendsCount, equals(2));
      verify(() => mockFriendsRepo.replaceAll([alice])).called(1);

      // Even if rollback itself throws, primary StorageFailure is NOT masked
      var callNum = 0;
      when(() => mockFriendsRepo.replaceAll(any())).thenAnswer((_) async {
        callNum++;
        if (callNum == 2) {
          throw const StorageFailure('Rollback also failed');
        }
      });

      await expectLater(
        () => importService.mergeBundle(
          bundle: ParsedImportBundle(
            detectedFormat: DataTransferFormat.json,
            friends: [bob],
            transactions: [txBobSettled],
          ),
          friendsRepo: mockFriendsRepo,
          transactionsRepo: mockTxRepo,
        ),
        throwsA(
          isA<StorageFailure>().having(
            (e) => e.message,
            'message',
            equals('Transactions write failed'),
          ),
        ),
      );
    });
  });
}
