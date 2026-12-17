import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/services/data_export_service.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';

class MockExportWriter extends Mock implements ExportWriter {}

void main() {
  late MockExportWriter mockWriter;
  late DataExportService service;

  setUp(() {
    mockWriter = MockExportWriter();
    service = DataExportService(mockWriter);
  });

  group('DataExportService Unit Tests', () {
    test(
      'escapeCsvField escapes commas, quotes, LF, and CRLF per RFC 4180',
      () {
        expect(DataExportService.escapeCsvField('plain'), equals('plain'));
        expect(
          DataExportService.escapeCsvField('Alice, Bob'),
          equals('"Alice, Bob"'),
        );
        expect(
          DataExportService.escapeCsvField('He said "hello"'),
          equals('"He said ""hello"""'),
        );
        expect(
          DataExportService.escapeCsvField('Line 1\nLine 2'),
          equals('"Line 1\nLine 2"'),
        );
        expect(
          DataExportService.escapeCsvField('Line 1\r\nLine 2'),
          equals('"Line 1\r\nLine 2"'),
        );
      },
    );

    test('generateTransactionsCsv formats rows and escapes special fields', () {
      final txs = [
        Transaction(
          id: 'tx_1',
          friendId: 'f1',
          description: 'Dinner, "Special"',
          amountMinor: 5025,
          direction: TransactionDirection.owedToUser,
          status: SettlementStatus.pending,
          category: 'Food',
          currencyCode: 'GBP',
          currencySymbol: '£',
          date: DateTime(2026, 4, 2, 18, 0),
          notes: 'Line1\nLine2',
          createdAt: DateTime(2026, 4, 2, 18, 0),
        ),
        Transaction(
          id: 'tx_2',
          friendId: 'missing_friend',
          description: 'Taxi',
          amountMinor: 1200,
          direction: TransactionDirection.owes,
          status: SettlementStatus.settled,
          category: 'Travel',
          date: DateTime(2026, 4, 3, 9, 0),
          createdAt: DateTime(2026, 4, 3, 9, 0),
        ),
      ];

      final csv = service.generateTransactionsCsv(
        txs,
        friendNames: const {'f1': 'Johnson, Alice'},
        dateFormat: AppDateFormatPreference.iso,
        currencyCode: 'EUR',
        currencySymbol: '€',
      );

      final lines = csv.trimRight().split('\n');
      expect(
        lines.first,
        equals(
          'ID,Date,Friend,Description,Category,Direction,Status,Currency,AmountMinor,AmountFormatted,Notes',
        ),
      );
      expect(
        csv,
        contains(
          'tx_1,2026-04-02,"Johnson, Alice","Dinner, ""Special""",Food,Owed to you,Pending,GBP,5025,£50.25,"Line1\nLine2"',
        ),
      );
      expect(
        csv,
        contains(
          'tx_2,2026-04-03,missing_friend,Taxi,Travel,You owe,Settled,EUR,1200,€12.00,',
        ),
      );
    });

    test('generateFullBackupJson emits valid schema v1 backup structure', () {
      final friend = Friend(
        id: 'f1',
        name: 'Alice Johnson',
        email: 'alice@example.com',
        phone: '555-0101',
        bankAccounts: const [
          BankAccount(id: 'ba1', bankName: 'Chase', accountNumber: '12345678'),
        ],
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final tx = Transaction(
        id: 'tx1',
        friendId: 'f1',
        description: 'Lunch',
        amountMinor: 1500,
        direction: TransactionDirection.owes,
        status: SettlementStatus.settled,
        category: 'Food',
        currencyCode: 'ETB',
        currencySymbol: 'Br',
        date: DateTime.utc(2026, 2, 1),
        notes: 'Note here',
        createdAt: DateTime.utc(2026, 2, 1),
        updatedAt: DateTime.utc(2026, 2, 2),
      );
      const prefs = UserPreferences(
        hasCompletedOnboarding: true,
        themePreference: AppThemePreference.dark,
        currencyCode: 'GBP',
        currencySymbol: '£',
        userName: 'Sam',
        userEmail: 'sam@example.com',
        userPhone: '555-0999',
        userBankAccounts: [
          BankAccount(id: 'uba1', bankName: 'Monzo', accountNumber: '99887766'),
        ],
        dateFormatPreference: AppDateFormatPreference.ddmmyyyy,
        localeCode: 'en',
        localStoragePermissionAcknowledged: true,
        hideNetBalance: true,
        hideCreditBalance: true,
        hideDebtBalance: false,
      );

      final raw = service.generateFullBackupJson(
        friends: [friend],
        transactions: [tx],
        preferences: prefs,
        exportedAt: DateTime.utc(2026, 5, 1, 12, 0),
      );

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], equals(1));
      expect(decoded['exportedAt'], equals('2026-05-01T12:00:00.000Z'));

      final prefMap = decoded['preferences'] as Map<String, dynamic>;
      expect(prefMap['hasCompletedOnboarding'], isTrue);
      expect(prefMap['themePreference'], equals('dark'));
      expect(prefMap['currencyCode'], equals('GBP'));
      expect(prefMap['currencySymbol'], equals('£'));
      expect(prefMap['userName'], equals('Sam'));
      expect(prefMap['userEmail'], equals('sam@example.com'));
      expect(prefMap['userPhone'], equals('555-0999'));
      expect((prefMap['userBankAccounts'] as List).length, equals(1));
      expect(prefMap['dateFormatPreference'], equals('ddmmyyyy'));
      expect(prefMap['localeCode'], equals('en'));
      expect(prefMap['localStoragePermissionAcknowledged'], isTrue);
      expect(prefMap['hideNetBalance'], isTrue);
      expect(prefMap['hideCreditBalance'], isTrue);
      expect(prefMap['hideDebtBalance'], isFalse);

      final friendsList = decoded['friends'] as List<dynamic>;
      expect(friendsList.length, equals(1));
      expect((friendsList.first as Map)['name'], equals('Alice Johnson'));
      expect(
        ((friendsList.first as Map)['bankAccounts'] as List).length,
        equals(1),
      );

      final txList = decoded['transactions'] as List<dynamic>;
      expect(txList.length, equals(1));
      expect(
        (txList.first as Map)['updatedAt'],
        equals('2026-02-02T00:00:00.000Z'),
      );
      expect((txList.first as Map)['currencyCode'], equals('ETB'));
    });

    test(
      'exportTransactionsCsv delegates to ExportWriter and returns result',
      () async {
        when(
          () => mockWriter.writeExport(
            fileName: any(named: 'fileName'),
            content: any(named: 'content'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenAnswer(
          (_) async => const ExportResult(
            success: true,
            filePath: '/tmp/export.csv',
            message: 'Exported',
          ),
        );

        final result = await service.exportTransactionsCsv(
          transactions: const [],
          fileName: 'export.csv',
        );

        expect(result.success, isTrue);
        expect(result.filePath, equals('/tmp/export.csv'));
        verify(
          () => mockWriter.writeExport(
            fileName: 'export.csv',
            content: any(named: 'content'),
            mimeType: 'text/csv',
          ),
        ).called(1);
      },
    );

    test(
      'exportFullBackupJson delegates to ExportWriter with application/json',
      () async {
        when(
          () => mockWriter.writeExport(
            fileName: any(named: 'fileName'),
            content: any(named: 'content'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenAnswer(
          (_) async => const ExportResult(
            success: true,
            filePath: '/tmp/backup.json',
            message: 'Exported JSON',
          ),
        );

        final result = await service.exportFullBackupJson(
          friends: const [],
          transactions: const [],
          preferences: const UserPreferences(),
          fileName: 'backup.json',
        );

        expect(result.success, isTrue);
        verify(
          () => mockWriter.writeExport(
            fileName: 'backup.json',
            content: any(named: 'content'),
            mimeType: 'application/json',
          ),
        ).called(1);
      },
    );

    test(
      'propagates StorageFailure and wraps generic errors in StorageFailure',
      () async {
        when(
          () => mockWriter.writeExport(
            fileName: any(named: 'fileName'),
            content: any(named: 'content'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenThrow(const StorageFailure('Disk full'));

        await expectLater(
          () => service.exportTransactionsCsv(transactions: const []),
          throwsA(
            isA<StorageFailure>().having(
              (e) => e.message,
              'message',
              equals('Disk full'),
            ),
          ),
        );

        when(
          () => mockWriter.writeExport(
            fileName: any(named: 'fileName'),
            content: any(named: 'content'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenThrow(Exception('IO error'));

        await expectLater(
          () => service.exportFullBackupJson(
            friends: const [],
            transactions: const [],
            preferences: const UserPreferences(),
          ),
          throwsA(isA<StorageFailure>()),
        );
      },
    );
  });

  group('DataExportService Multi-Format Export Tests', () {
    final alice = Friend(
      id: 'f_alice',
      name: 'Alice Johnson',
      email: 'alice@example.com',
      phone: '+1 555-0101',
      bankAccounts: const [
        BankAccount(
          id: 'ba1',
          bankName: 'Bank: One',
          accountNumber: '12345678',
        ),
        BankAccount(id: 'ba2', bankName: 'Chase', accountNumber: '98765432'),
      ],
      createdAt: DateTime.utc(2026, 1, 1, 8, 30),
    );
    final bob = Friend(
      id: 'f_bob',
      name: 'Bob Smith',
      createdAt: DateTime.utc(2026, 1, 5, 10, 0),
    );
    final txAlice1 = Transaction(
      id: 'tx_a1',
      friendId: 'f_alice',
      description: 'Pipe | Backslash \\ Lunch',
      amountMinor: 5025,
      direction: TransactionDirection.owedToUser,
      status: SettlementStatus.pending,
      category: 'Food',
      currencyCode: 'USD',
      currencySymbol: '\$',
      date: DateTime.utc(2026, 4, 2, 18, 0),
      notes: 'Line 1\nLine 2\r\nLine 3\rLine 4',
      createdAt: DateTime.utc(2026, 4, 2, 18, 0),
    );
    final txAlice2 = Transaction(
      id: 'tx_a2',
      friendId: 'f_alice',
      description: 'Coffee',
      amountMinor: 450,
      direction: TransactionDirection.owes,
      status: SettlementStatus.settled,
      category: 'Food',
      currencyCode: 'EUR',
      currencySymbol: '€',
      date: DateTime.utc(2026, 4, 5, 9, 0),
      createdAt: DateTime.utc(2026, 4, 5, 9, 0),
    );
    final txBob1 = Transaction(
      id: 'tx_b1',
      friendId: 'f_bob',
      description: 'Cab',
      amountMinor: 1200,
      direction: TransactionDirection.owes,
      status: SettlementStatus.pending,
      category: 'Travel',
      date: DateTime.utc(2026, 4, 4, 12, 0),
      createdAt: DateTime.utc(2026, 4, 4, 12, 0),
    );

    test('generateFriendBackupJson scopes to single friend and exportFriendBackupJson delegates to writer', () async {
      final raw = service.generateFriendBackupJson(
        friend: alice,
        transactions: [txAlice1, txBob1],
        exportedAt: DateTime.utc(2026, 5, 1, 12, 0),
      );
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], equals(1));
      expect(decoded['scope'], equals('friend'));
      expect(decoded['exportedAt'], equals('2026-05-01T12:00:00.000Z'));

      final friendsList = decoded['friends'] as List<dynamic>;
      expect(friendsList, hasLength(1));
      expect((friendsList.first as Map)['id'], equals('f_alice'));

      final txList = decoded['transactions'] as List<dynamic>;
      expect(txList, hasLength(1));
      expect((txList.first as Map)['id'], equals('tx_a1'));

      when(
        () => mockWriter.writeExport(
          fileName: any(named: 'fileName'),
          content: any(named: 'content'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer(
        (_) async => const ExportResult(
          success: true,
          filePath: '/tmp/alice.json',
          message: 'Exported friend JSON',
        ),
      );

      final res = await service.exportFriendBackupJson(
        friend: alice,
        transactions: [txAlice1, txBob1],
      );
      expect(res.success, isTrue);
      verify(
        () => mockWriter.writeExport(
          fileName: any(
            named: 'fileName',
            that: matches(
              r'^bookkeeping_friend_alice_johnson_f_alice_\d+\.json$',
            ),
          ),
          content: any(named: 'content'),
          mimeType: 'application/json',
        ),
      ).called(1);

      when(
        () => mockWriter.writeExport(
          fileName: any(named: 'fileName'),
          content: any(named: 'content'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenThrow(Exception('IO fail'));
      await expectLater(
        () => service.exportFriendBackupJson(
          friend: alice,
          transactions: [txAlice1],
        ),
        throwsA(isA<StorageFailure>()),
      );
    });

    test('generateTabulatedMarkdown aligns pipes vertically, escapes special chars, right-aligns numeric columns, and supports friend scope', () {
      final fullMd = service.generateTabulatedMarkdown(
        friends: [alice, bob],
        transactions: [txAlice1, txAlice2, txBob1],
        currencyCode: 'USD',
        currencySymbol: '\$',
        exportedAt: DateTime.utc(2026, 5, 1, 12, 0),
      );

      expect(fullMd, startsWith('# BookKeeping Export\n'));
      expect(fullMd, contains('- Format: BookKeeping-Markdown-v1'));
      expect(fullMd, contains('- Scope: full'));
      expect(fullMd, contains('- Exported: 2026-05-01T12:00:00.000Z'));
      expect(fullMd, contains('Bank: One: 12345678; Chase: 98765432'));
      expect(fullMd, contains(r'Pipe \| Backslash \\ Lunch'));
      expect(fullMd, contains('Line 1<br>Line 2<br>Line 3<br>Line 4'));

      // Verify every table line in ## Friends and ## Transactions has
      // identical vertical pipe positions and numeric columns are right-aligned.
      final lines = fullMd.trimRight().split('\n');
      final friendsHeaderIdx = lines.indexWhere(
        (l) => l.startsWith('| ID ') && l.contains('| Name '),
      );
      final txHeaderIdx = lines.indexWhere(
        (l) => l.startsWith('| ID ') && l.contains('| Amount Minor '),
      );
      expect(friendsHeaderIdx, greaterThan(0));
      expect(txHeaderIdx, greaterThan(friendsHeaderIdx));

      List<int> pipeIndices(String line) {
        final indices = <int>[];
        for (var i = 0; i < line.length; i++) {
          if (line[i] == '|' && (i == 0 || line[i - 1] != '\\')) {
            indices.add(i);
          }
        }
        return indices;
      }

      final friendTableLines = lines
          .sublist(friendsHeaderIdx)
          .takeWhile((l) => l.startsWith('|'))
          .toList();
      expect(friendTableLines, hasLength(4)); // header + sep + 2 rows
      final friendPipes = pipeIndices(friendTableLines.first);
      for (final row in friendTableLines) {
        expect(pipeIndices(row), equals(friendPipes));
      }

      final txTableLines = lines
          .sublist(txHeaderIdx)
          .takeWhile((l) => l.startsWith('|'))
          .toList();
      expect(txTableLines, hasLength(5)); // header + sep + 3 rows
      final txPipes = pipeIndices(txTableLines.first);
      for (final row in txTableLines) {
        expect(pipeIndices(row), equals(txPipes));
      }

      // Check right alignment on Amount Minor (col 9) & Amount (col 10)
      final txSepCells = txTableLines[1]
          .substring(1, txTableLines[1].length - 1)
          .split('|')
          .map((c) => c.trim())
          .toList();
      expect(txSepCells[9], endsWith(':'));
      expect(txSepCells[10], endsWith(':'));
      expect(txSepCells[0], isNot(endsWith(':')));

      // Check left padding on shorter numeric cell (450 vs 5025)
      final txRow2RawCells = txTableLines[3]
          .substring(1, txTableLines[3].length - 1)
          .split('|');
      expect(txRow2RawCells[9], startsWith('         ')); // padded on left

      // Friend scope
      final friendMd = service.generateTabulatedMarkdown(
        friends: [alice, bob],
        transactions: [txAlice1, txBob1],
        scopeFriend: alice,
      );
      expect(friendMd, startsWith('# BookKeeping Export — Alice Johnson\n'));
      expect(friendMd, contains('- Scope: friend'));
      expect(friendMd, contains('f_alice'));
      expect(friendMd, contains('tx_a1'));
      expect(friendMd, isNot(contains('f_bob')));
      expect(friendMd, isNot(contains('tx_b1')));
    });

    test(
      'exportTabulatedMarkdown delegates to writer with text/markdown',
      () async {
        when(
          () => mockWriter.writeExport(
            fileName: any(named: 'fileName'),
            content: any(named: 'content'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenAnswer(
          (_) async => const ExportResult(
            success: true,
            filePath: '/tmp/ledger.md',
            message: 'Exported Markdown',
          ),
        );

        final result = await service.exportTabulatedMarkdown(
          friends: [alice],
          transactions: [txAlice1],
          fileName: 'ledger.md',
        );
        expect(result.success, isTrue);
        verify(
          () => mockWriter.writeExport(
            fileName: 'ledger.md',
            content: any(named: 'content'),
            mimeType: 'text/markdown',
          ),
        ).called(1);
      },
    );

    test('buildIndividualCsvFileName avoids prefix/long-ID collisions and generatePerIndividualCsvs handles single, multi, orphan, and empty data', () {
      // Empty data fails
      expect(
        () => service.generatePerIndividualCsvs(
          friends: const [],
          transactions: const [],
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Shared ID prefix must not collide
      final g1 = Friend(
        id: 'friend_group_1',
        name: 'Alice',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final g2 = Friend(
        id: 'friend_group_2',
        name: 'Alice',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      expect(
        DataExportService.buildIndividualCsvFileName(g1),
        isNot(equals(DataExportService.buildIndividualCsvFileName(g2))),
      );

      // Long IDs (>48 chars) with shared 45-char prefix use FNV-1a hash suffix
      final long1 = Friend(
        id: '${'x' * 45}_alpha',
        name: 'Same Name',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final long2 = Friend(
        id: '${'x' * 45}_beta',
        name: 'Same Name',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final longName1 = DataExportService.buildIndividualCsvFileName(long1);
      final longName2 = DataExportService.buildIndividualCsvFileName(long2);
      expect(longName1, isNot(equals(longName2)));
      expect(
        longName1,
        equals(DataExportService.buildIndividualCsvFileName(long1)),
      );

      // Single friend -> 1 CSV file
      final single = service.generatePerIndividualCsvs(
        friends: [alice, bob],
        transactions: [txAlice1, txAlice2, txBob1],
        scopeFriend: alice,
      );
      expect(single, hasLength(1));
      expect(single.first.friendId, equals('f_alice'));
      expect(single.first.content, contains('FRIEND,f_alice,'));
      expect(single.first.content, contains('TRANSACTION,tx_a2,'));
      expect(single.first.content, contains('TRANSACTION,tx_a1,'));
      expect(single.first.content, isNot(contains('tx_b1')));
      // Sorted newest first: tx_a2 (Apr 5) before tx_a1 (Apr 2)
      expect(
        single.first.content.indexOf('tx_a2'),
        lessThan(single.first.content.indexOf('tx_a1')),
      );

      // >=2 friends + case/punctuation collision + orphan transaction -> separate files
      final punct1 = Friend(
        id: 'f:1',
        name: 'Sam',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final punct2 = Friend(
        id: 'F/1',
        name: 'sam',
        createdAt: DateTime.utc(2026, 1, 1),
      );
      final orphanTx = Transaction(
        id: 'tx_orphan',
        friendId: 'orphan_99',
        description: 'Mystery',
        amountMinor: 700,
        direction: TransactionDirection.owes,
        date: DateTime.utc(2026, 4, 1),
        createdAt: DateTime.utc(2026, 4, 1),
      );

      final multi = service.generatePerIndividualCsvs(
        friends: [alice, bob, punct1, punct2],
        transactions: [txAlice1, txBob1, orphanTx],
      );
      expect(multi, hasLength(5));
      final lowerNames = multi.map((f) => f.fileName.toLowerCase()).toSet();
      expect(lowerNames, hasLength(5)); // strictly case-insensitive unique
      expect(multi.any((f) => f.fileName.endsWith('_2.csv')), isTrue);
      final orphanFile = multi.firstWhere((f) => f.friendId == 'orphan_99');
      expect(orphanFile.content, contains('TRANSACTION,tx_orphan,'));
      expect(orphanFile.content, isNot(contains('FRIEND,')));
    });

    test('exportPerIndividualCsvs writes each file in order and summarizes batch result', () async {
      when(
        () => mockWriter.writeExport(
          fileName: any(named: 'fileName'),
          content: any(named: 'content'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer(
        (invocation) async => ExportResult(
          success: true,
          filePath: '/tmp/${invocation.namedArguments[#fileName]}',
          message: 'ok',
        ),
      );

      final batch = await service.exportPerIndividualCsvs(
        friends: [alice, bob],
        transactions: [txAlice1, txBob1],
      );
      expect(batch.success, isTrue);
      expect(batch.files, hasLength(2));
      expect(batch.message, equals('Exported 2 individual CSV files!'));
      verify(
        () => mockWriter.writeExport(
          fileName: any(named: 'fileName'),
          content: any(named: 'content'),
          mimeType: 'text/csv',
        ),
      ).called(2);
    });
  });
}
