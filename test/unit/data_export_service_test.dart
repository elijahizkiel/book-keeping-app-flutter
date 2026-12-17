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
}
