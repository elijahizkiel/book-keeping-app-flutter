import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/models/friend_model.dart';
import 'package:bookkeeping_app/data/models/transaction_model.dart';
import 'package:bookkeeping_app/data/repositories/local_preferences_repository.dart';
import 'package:bookkeeping_app/data/repositories/persistent_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/persistent_transactions_repository.dart';
import 'package:bookkeeping_app/data/services/export_writer_io.dart';
import 'package:bookkeeping_app/data/services/import_reader_io.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

class MockSharedPreferences extends Mock implements SharedPreferences {}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Offline-First Persistence Tests (Data Survives Restarts)', () {
    test('PersistentFriendsRepository persists and reloads data across app restarts', () async {
      final prefs = await SharedPreferences.getInstance();

      // Session 1: Add a friend
      final repo1 = PersistentFriendsRepository(prefs);
      final friend = Friend(
        id: 'f_persist_1',
        name: 'Sarah Connor',
        email: 'sarah@sky.net',
        phone: '+1 555-9000',
        createdAt: DateTime(2026, 3, 1),
      );
      await repo1.addFriend(friend);

      // Session 2: Instantiate new repository instance referencing the same shared preferences
      final repo2 = PersistentFriendsRepository(prefs);
      final friends = await repo2.getFriends();

      expect(friends.length, equals(1));
      expect(friends.first.id, equals('f_persist_1'));
      expect(friends.first.name, equals('Sarah Connor'));
      expect(friends.first.email, equals('sarah@sky.net'));
      expect(friends.first.phone, equals('+1 555-9000'));
    });

    test('PersistentFriendsRepository enforces normalized duplicate checks and supports clearAll', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = PersistentFriendsRepository(prefs);

      final sarah = Friend(
        id: 'f1',
        name: 'Sarah Connor',
        email: 'sarah@sky.net',
        phone: '+1 555-9000',
        createdAt: DateTime(2026, 3, 1),
      );
      final john = Friend(
        id: 'f2',
        name: 'John Connor',
        email: 'john@sky.net',
        phone: '+1 555-9001',
        createdAt: DateTime(2026, 3, 2),
      );
      await repo.addFriend(sarah);
      await repo.addFriend(john);

      // Duplicate name, email, phone on add
      await expectLater(
        () => repo.addFriend(
          Friend(
            id: 'f3',
            name: ' sarah connor ',
            createdAt: DateTime(2026, 3, 3),
          ),
        ),
        throwsA(isA<DuplicateFailure>()),
      );
      await expectLater(
        () => repo.addFriend(
          Friend(
            id: 'f3',
            name: 'Kyle Reese',
            email: 'SARAH@SKY.NET',
            createdAt: DateTime(2026, 3, 3),
          ),
        ),
        throwsA(isA<DuplicateFailure>()),
      );
      await expectLater(
        () => repo.addFriend(
          Friend(
            id: 'f3',
            name: 'Kyle Reese',
            phone: '15559000',
            createdAt: DateTime(2026, 3, 3),
          ),
        ),
        throwsA(isA<DuplicateFailure>()),
      );

      // Update self succeeds, update to another friend's phone fails
      await repo.updateFriend(sarah.copyWith(name: 'Sarah J. Connor'));
      expect((await repo.getFriendById('f1'))?.name, equals('Sarah J. Connor'));
      await expectLater(
        () => repo.updateFriend(sarah.copyWith(phone: '1-555-9001')),
        throwsA(isA<DuplicateFailure>()),
      );

      // clearAll persists across restart
      await repo.clearAll();
      expect(await repo.getFriends(), isEmpty);
      final reloaded = PersistentFriendsRepository(prefs);
      expect(await reloaded.getFriends(), isEmpty);
    });

    test('PersistentFriendsRepository recovers valid items when one stored JSON item is corrupt', () async {
      final validFriend = Friend(
        id: 'f_ok',
        name: 'Valid Friend',
        createdAt: DateTime(2026, 3, 1),
      );
      SharedPreferences.setMockInitialValues({
        'bookkeeping_friends_store_v1': jsonEncode([
          FriendModel.toJson(validFriend),
          {'id': 'corrupt', 'name': null, 'createdAt': 'not-a-date'},
          'not-even-a-map',
        ]),
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = PersistentFriendsRepository(prefs);

      final friends = await repo.getFriends();
      expect(friends.length, equals(1));
      expect(friends.first.id, equals('f_ok'));
      expect(friends.first.name, equals('Valid Friend'));
    });

    test('PersistentFriendsRepository rolls back cache if SharedPreferences write fails', () async {
      final mockPrefs = MockSharedPreferences();
      final initialFriend = Friend(
        id: 'f1',
        name: 'Alice',
        createdAt: DateTime(2026, 1, 1),
      );
      when(() => mockPrefs.getString('bookkeeping_friends_store_v1'))
          .thenReturn(jsonEncode([FriendModel.toJson(initialFriend)]));
      when(() => mockPrefs.setString('bookkeeping_friends_store_v1', any()))
          .thenAnswer((_) async => false);

      final repo = PersistentFriendsRepository(mockPrefs);
      expect((await repo.getFriends()).length, equals(1));

      await expectLater(
        () => repo.addFriend(
          Friend(id: 'f2', name: 'Bob', createdAt: DateTime(2026, 1, 2)),
        ),
        throwsA(isA<StorageFailure>()),
      );
      expect((await repo.getFriends()).map((f) => f.id), equals(['f1']));

      await expectLater(
        () => repo.updateFriend(initialFriend.copyWith(name: 'Alice Updated')),
        throwsA(isA<StorageFailure>()),
      );
      expect((await repo.getFriendById('f1'))?.name, equals('Alice'));

      await expectLater(
        () => repo.deleteFriend('f1'),
        throwsA(isA<StorageFailure>()),
      );
      expect((await repo.getFriends()).map((f) => f.id), equals(['f1']));
    });

    test('PersistentTransactionsRepository persists, updates, unsettles, and reloads data across restarts', () async {
      final prefs = await SharedPreferences.getInstance();

      // Session 1: Add transactions, settle and unsettle, delete by friend
      final repo1 = PersistentTransactionsRepository(prefs);
      final tx1 = Transaction(
        id: 'tx_p1',
        friendId: 'f_persist_1',
        description: 'Team Lunch',
        amountMinor: 3250,
        direction: TransactionDirection.owedToUser,
        date: DateTime(2026, 3, 2),
        notes: 'Sushi place',
        createdAt: DateTime(2026, 3, 2),
      );
      final tx2 = Transaction(
        id: 'tx_p2',
        friendId: 'f_persist_1',
        description: 'Taxi ride',
        amountMinor: 1200,
        direction: TransactionDirection.owes,
        date: DateTime(2026, 3, 3),
        createdAt: DateTime(2026, 3, 3),
      );
      final tx3 = Transaction(
        id: 'tx_p3',
        friendId: 'f_other',
        description: 'Concert',
        amountMinor: 5000,
        direction: TransactionDirection.owes,
        date: DateTime(2026, 3, 4),
        createdAt: DateTime(2026, 3, 4),
      );

      await repo1.addTransaction(tx1);
      await repo1.addTransaction(tx2);
      await repo1.addTransaction(tx3);
      await repo1.settleTransaction('tx_p2');
      await repo1.settleTransaction('tx_p1');
      await repo1.unsettleTransaction('tx_p1');

      // Session 2: Fresh instance (simulating app restart)
      final repo2 = PersistentTransactionsRepository(prefs);
      final list = await repo2.getTransactions(
        const FilterCriteria(
          searchQuery: 'sarah',
          sortOption: TransactionSortOption.highestAmount,
        ),
        const {'f_persist_1': 'Sarah Connor', 'f_other': 'Kyle Reese'},
      );
      expect(list.map((t) => t.id), equals(['tx_p1', 'tx_p2']));

      final loadedTx1 = await repo2.getTransactionById('tx_p1');
      final loadedTx2 = await repo2.getTransactionById('tx_p2');

      expect(loadedTx1?.amountMinor, equals(3250));
      expect(loadedTx1?.isSettled, isFalse);
      expect(loadedTx1?.updatedAt, isNotNull);

      expect(loadedTx2?.amountMinor, equals(1200));
      expect(loadedTx2?.isSettled, isTrue);
      expect(loadedTx2?.updatedAt, isNotNull);

      await repo2.deleteTransactionsByFriend('f_persist_1');
      final repo3 = PersistentTransactionsRepository(prefs);
      expect(
        (await repo3.getTransactions()).map((t) => t.id),
        equals(['tx_p3']),
      );

      await repo3.clearAll();
      final repo4 = PersistentTransactionsRepository(prefs);
      expect(await repo4.getTransactions(), isEmpty);
    });

    test('PersistentTransactionsRepository recovers valid items and clamps enum indexes on corrupt store', () async {
      final validTx = Transaction(
        id: 'tx_valid',
        friendId: 'f1',
        description: 'Valid Tx',
        amountMinor: 1000,
        direction: TransactionDirection.owes,
        date: DateTime(2026, 3, 1),
        createdAt: DateTime(2026, 3, 1),
      );
      final clampedEnumJson =
          TransactionModel.toJson(validTx.copyWith(id: 'tx_clamped'))
            ..['direction'] = 42
            ..['status'] = -10;

      SharedPreferences.setMockInitialValues({
        'bookkeeping_transactions_store_v1': jsonEncode([
          TransactionModel.toJson(validTx),
          {'id': 'bad', 'amountMinor': 'not-an-int'},
          12345,
          clampedEnumJson,
        ]),
      });

      final prefs = await SharedPreferences.getInstance();
      final repo = PersistentTransactionsRepository(prefs);
      final loaded = await repo.getTransactions();

      expect(loaded.length, equals(2));
      final clamped = await repo.getTransactionById('tx_clamped');
      expect(clamped?.direction, equals(TransactionDirection.owedToUser));
      expect(clamped?.status, equals(SettlementStatus.pending));
    });

    test('PersistentTransactionsRepository rolls back cache if SharedPreferences write fails', () async {
      final mockPrefs = MockSharedPreferences();
      final initialTx = Transaction(
        id: 'tx1',
        friendId: 'f1',
        description: 'Coffee',
        amountMinor: 500,
        direction: TransactionDirection.owes,
        date: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
      );
      when(() => mockPrefs.getString('bookkeeping_transactions_store_v1'))
          .thenReturn(jsonEncode([TransactionModel.toJson(initialTx)]));
      when(
        () => mockPrefs.setString('bookkeeping_transactions_store_v1', any()),
      ).thenThrow(Exception('Write error'));

      final repo = PersistentTransactionsRepository(mockPrefs);
      expect((await repo.getTransactions()).length, equals(1));

      await expectLater(
        () => repo.addTransaction(initialTx.copyWith(id: 'tx2')),
        throwsA(isA<StorageFailure>()),
      );
      expect((await repo.getTransactions()).map((t) => t.id), equals(['tx1']));

      await expectLater(
        () => repo.settleTransaction('tx1'),
        throwsA(isA<StorageFailure>()),
      );
      expect((await repo.getTransactionById('tx1'))?.isSettled, isFalse);

      await expectLater(
        () => repo.deleteTransactionsByFriend('f1'),
        throwsA(isA<StorageFailure>()),
      );
      expect((await repo.getTransactions()).length, equals(1));
    });

    test('LocalPreferencesRepository persists all UserPreferences fields and schema version across restarts', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo1 = LocalPreferencesRepository(prefs);

      const updated = UserPreferences(
        hasCompletedOnboarding: true,
        themePreference: AppThemePreference.dark,
        currencyCode: 'EUR',
        currencySymbol: '€',
        userName: 'Elena',
        dateFormatPreference: AppDateFormatPreference.iso,
        localeCode: 'en',
        localStoragePermissionAcknowledged: true,
      );
      await repo1.savePreferences(updated);

      // Simulate restart with new LocalPreferencesRepository
      final repo2 = LocalPreferencesRepository(prefs);
      final reloaded = await repo2.getPreferences();
      expect(reloaded, equals(updated));
      expect(
        prefs.getInt(LocalPreferencesRepository.keySchemaVersion),
        equals(1),
      );

      // Individual field setters
      await repo2.setDateFormat(AppDateFormatPreference.ddmmyyyy);
      await repo2.setUserName('Marcus');
      await repo2.setLocaleCode('en_GB');
      await repo2.setStoragePermissionAcknowledged(false);

      final repo3 = LocalPreferencesRepository(prefs);
      final reloadedAgain = await repo3.getPreferences();
      expect(
        reloadedAgain.dateFormatPreference,
        equals(AppDateFormatPreference.ddmmyyyy),
      );
      expect(reloadedAgain.userName, equals('Marcus'));
      expect(reloadedAgain.localeCode, equals('en_GB'));
      expect(reloadedAgain.localStoragePermissionAcknowledged, isFalse);

      // clearAllData resets to defaults while keeping schema version
      await repo3.clearAllData();
      expect(await repo3.getPreferences(), equals(const UserPreferences()));
      expect(
        prefs.getInt(LocalPreferencesRepository.keySchemaVersion),
        equals(1),
      );
    });

    test('PersistentFriendsRepository and PersistentTransactionsRepository clearAll throw StorageFailure and preserve cache when SharedPreferences.remove returns false', () async {
      final mockPrefs = MockSharedPreferences();
      final initialFriend = Friend(
        id: 'f1',
        name: 'Alice',
        createdAt: DateTime(2026, 1, 1),
      );
      final initialTx = Transaction(
        id: 'tx1',
        friendId: 'f1',
        description: 'Coffee',
        amountMinor: 500,
        direction: TransactionDirection.owes,
        date: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
      );

      when(() => mockPrefs.getString('bookkeeping_friends_store_v1'))
          .thenReturn(jsonEncode([FriendModel.toJson(initialFriend)]));
      when(() => mockPrefs.getString('bookkeeping_transactions_store_v1'))
          .thenReturn(jsonEncode([TransactionModel.toJson(initialTx)]));
      when(() => mockPrefs.remove('bookkeeping_friends_store_v1'))
          .thenAnswer((_) async => false);
      when(() => mockPrefs.remove('bookkeeping_transactions_store_v1'))
          .thenAnswer((_) async => false);

      final friendsRepo = PersistentFriendsRepository(mockPrefs);
      final txRepo = PersistentTransactionsRepository(mockPrefs);

      await expectLater(
        () => friendsRepo.clearAll(),
        throwsA(isA<StorageFailure>()),
      );
      expect((await friendsRepo.getFriends()).map((f) => f.id), equals(['f1']));

      await expectLater(
        () => txRepo.clearAll(),
        throwsA(isA<StorageFailure>()),
      );
      expect(
        (await txRepo.getTransactions()).map((t) => t.id),
        equals(['tx1']),
      );
    });

    test('persists Friend bankAccounts, Transaction currency, and UserPreferences profile & balance visibility across restarts', () async {
      final prefs = await SharedPreferences.getInstance();

      final friendsRepo1 = PersistentFriendsRepository(prefs);
      final txRepo1 = PersistentTransactionsRepository(prefs);
      final prefRepo1 = LocalPreferencesRepository(prefs);

      await friendsRepo1.addFriend(
        Friend(
          id: 'f_bank_1',
          name: 'Liam Bank',
          bankAccounts: const [
            BankAccount(id: 'b1', bankName: 'CBE', accountNumber: '10001234'),
            BankAccount(id: 'b2', bankName: 'Awash', accountNumber: '20005678'),
          ],
          createdAt: DateTime(2026, 4, 1),
        ),
      );
      await txRepo1.addTransaction(
        Transaction(
          id: 'tx_curr_1',
          friendId: 'f_bank_1',
          description: 'Flight',
          amountMinor: 15000,
          direction: TransactionDirection.owes,
          currencyCode: 'ETB',
          currencySymbol: 'Br',
          date: DateTime(2026, 4, 2),
          createdAt: DateTime(2026, 4, 2),
        ),
      );
      await prefRepo1.setUserProfile(
        userName: 'Noah',
        email: 'noah@example.com',
        phone: '555-7777',
        bankAccounts: const [
          BankAccount(id: 'ub1', bankName: 'Monzo', accountNumber: '44556677'),
        ],
      );
      await prefRepo1.setBalanceVisibility(
        hideNetBalance: true,
        hideCreditBalance: true,
        hideDebtBalance: false,
      );

      final friendsRepo2 = PersistentFriendsRepository(prefs);
      final txRepo2 = PersistentTransactionsRepository(prefs);
      final prefRepo2 = LocalPreferencesRepository(prefs);

      final loadedFriend = await friendsRepo2.getFriendById('f_bank_1');
      expect(loadedFriend?.bankAccounts, hasLength(2));
      expect(loadedFriend?.bankAccounts[0].bankName, equals('CBE'));
      expect(loadedFriend?.bankAccounts[1].accountNumber, equals('20005678'));

      final loadedTx = await txRepo2.getTransactionById('tx_curr_1');
      expect(loadedTx?.currencyCode, equals('ETB'));
      expect(loadedTx?.currencySymbol, equals('Br'));

      final loadedPrefs = await prefRepo2.getPreferences();
      expect(loadedPrefs.userName, equals('Noah'));
      expect(loadedPrefs.userEmail, equals('noah@example.com'));
      expect(loadedPrefs.userPhone, equals('555-7777'));
      expect(loadedPrefs.userBankAccounts, hasLength(1));
      expect(loadedPrefs.userBankAccounts.first.bankName, equals('Monzo'));
      expect(loadedPrefs.hideNetBalance, isTrue);
      expect(loadedPrefs.hideCreditBalance, isTrue);
      expect(loadedPrefs.hideDebtBalance, isFalse);
    });

    test('PersistentFriendsRepository.replaceAll persists across restart, rejects batch duplicates, and rolls back on StorageFailure', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = PersistentFriendsRepository(prefs);

      final alice = Friend(
        id: 'f1',
        name: 'Alice',
        email: 'alice@example.com',
        phone: '+1 555-0001',
        createdAt: DateTime(2026, 1, 1),
      );
      final bob = Friend(
        id: 'f2',
        name: 'Bob',
        email: 'bob@example.com',
        phone: '+1 555-0002',
        createdAt: DateTime(2026, 1, 2),
      );
      await repo.addFriend(alice);

      final emitted = <List<Friend>>[];
      final sub = repo.watchFriends().listen(emitted.add);

      await repo.replaceAll([alice, bob]);
      await Future<void>.delayed(Duration.zero);
      expect(emitted.last.map((f) => f.id), equals(['f1', 'f2']));

      final reloaded = PersistentFriendsRepository(prefs);
      expect(
        (await reloaded.getFriends()).map((f) => f.id),
        equals(['f1', 'f2']),
      );

      // Duplicate ID, normalized name, email, or phone in batch throws DuplicateFailure without mutating cache
      final duplicateBatches = <List<Friend>>[
        [alice, bob.copyWith(id: 'f1')],
        [alice, bob.copyWith(name: ' alice ')],
        [alice, bob.copyWith(email: 'ALICE@EXAMPLE.COM')],
        [alice, bob.copyWith(phone: '15550001')],
      ];
      for (final batch in duplicateBatches) {
        await expectLater(
          () => repo.replaceAll(batch),
          throwsA(isA<DuplicateFailure>()),
        );
      }
      expect((await repo.getFriends()).map((f) => f.id), equals(['f1', 'f2']));
      await sub.cancel();

      // StorageFailure rollback on replaceAll
      final mockPrefs = MockSharedPreferences();
      when(() => mockPrefs.getString('bookkeeping_friends_store_v1'))
          .thenReturn(jsonEncode([FriendModel.toJson(alice)]));
      when(() => mockPrefs.setString('bookkeeping_friends_store_v1', any()))
          .thenAnswer((_) async => false);

      final mockRepo = PersistentFriendsRepository(mockPrefs);
      await expectLater(
        () => mockRepo.replaceAll([bob]),
        throwsA(isA<StorageFailure>()),
      );
      expect((await mockRepo.getFriends()).map((f) => f.id), equals(['f1']));
    });

    test('PersistentTransactionsRepository.replaceAll persists across restart and rolls back on StorageFailure', () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = PersistentTransactionsRepository(prefs);

      final tx1 = Transaction(
        id: 'tx1',
        friendId: 'f1',
        description: 'Lunch',
        amountMinor: 1500,
        direction: TransactionDirection.owes,
        date: DateTime(2026, 2, 1),
        createdAt: DateTime(2026, 2, 1),
      );
      final tx2 = Transaction(
        id: 'tx2',
        friendId: 'f1',
        description: 'Dinner',
        amountMinor: 2500,
        direction: TransactionDirection.owedToUser,
        date: DateTime(2026, 2, 2),
        createdAt: DateTime(2026, 2, 2),
      );
      await repo.addTransaction(tx1);

      final emitted = <List<Transaction>>[];
      final sub = repo.watchTransactions().listen(emitted.add);

      await repo.replaceAll([tx1, tx2]);
      await Future<void>.delayed(Duration.zero);
      expect(emitted.last.map((t) => t.id), equals(['tx2', 'tx1']));

      final reloaded = PersistentTransactionsRepository(prefs);
      expect(
        (await reloaded.getTransactions()).map((t) => t.id),
        equals(['tx2', 'tx1']),
      );
      await sub.cancel();

      // StorageFailure rollback on replaceAll
      final mockPrefs = MockSharedPreferences();
      when(() => mockPrefs.getString('bookkeeping_transactions_store_v1'))
          .thenReturn(jsonEncode([TransactionModel.toJson(tx1)]));
      when(
        () => mockPrefs.setString('bookkeeping_transactions_store_v1', any()),
      ).thenThrow(Exception('Disk write error'));

      final mockRepo = PersistentTransactionsRepository(mockPrefs);
      await expectLater(
        () => mockRepo.replaceAll([tx2]),
        throwsA(isA<StorageFailure>()),
      );
      expect(
        (await mockRepo.getTransactions()).map((t) => t.id),
        equals(['tx1']),
      );
    });
  });

  group('IoImportReader Tests', () {
    test('listSavedExportFiles matches extensions case-insensitively, skips non-files and unreadable/non-UTF-8 files, and pickImportFiles respects allowMultiple', () async {
      final tempDir = await Directory.systemTemp.createTemp('io_import_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      await File('${tempDir.path}/backup.JSON').writeAsString('{"a":1}');
      await File('${tempDir.path}/alice.csv').writeAsString('ID,Name\n');
      await File('${tempDir.path}/notes.Md').writeAsString('# Title\n');
      await File('${tempDir.path}/ignored.txt').writeAsString('ignore');
      await File('${tempDir.path}/corrupt.json')
          .writeAsBytes([0xFF, 0xFE, 0xFD]);
      await Directory('${tempDir.path}/subdir.json').create();

      final reader = IoImportReader(directoryResolver: () async => tempDir);

      final listed = await reader.listSavedExportFiles(
        allowedExtensions: ['.json', 'CSV', 'md'],
      );
      expect(
        listed.map((f) => f.fileName),
        equals(['alice.csv', 'backup.JSON', 'notes.Md']),
      );
      expect(listed[0].content, equals('ID,Name\n'));
      expect(listed[1].content, equals('{"a":1}'));

      expect(
        await reader.listSavedExportFiles(allowedExtensions: const []),
        isEmpty,
      );

      final pickedMulti = await reader.pickImportFiles(
        allowedExtensions: ['json', 'csv'],
        allowMultiple: true,
      );
      expect(pickedMulti, hasLength(2));

      final pickedSingle = await reader.pickImportFiles(
        allowedExtensions: ['json', 'csv'],
        allowMultiple: false,
      );
      expect(pickedSingle, hasLength(1));

      final emptyReader = IoImportReader(
        directoryResolver: () async => Directory('${tempDir.path}/nonexistent'),
      );
      expect(
        await emptyReader.listSavedExportFiles(allowedExtensions: ['json']),
        isEmpty,
      );
      expect(
        await emptyReader.pickImportFiles(allowedExtensions: ['json']),
        isNull,
      );
    });

    test('readFilesFromPaths reads valid files and throws ValidationFailure on invalid paths or non-UTF-8 content', () async {
      final tempDir = await Directory.systemTemp.createTemp('io_paths_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final validFile = File('${tempDir.path}/valid.csv');
      await validFile.writeAsString('ID,Date\n1,2026-04-01\n');
      final binaryFile = File('${tempDir.path}/binary.json');
      await binaryFile.writeAsBytes([0xFF, 0xFE, 0x00]);

      const reader = IoImportReader();
      final payloads = await reader.readFilesFromPaths([validFile.path]);
      expect(payloads, hasLength(1));
      expect(payloads.single.fileName, equals('valid.csv'));
      expect(payloads.single.content, equals('ID,Date\n1,2026-04-01\n'));

      await expectLater(
        () => reader.readFilesFromPaths(const []),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        () => reader.readFilesFromPaths(const ['   ']),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        () => reader.readFilesFromPaths(['${tempDir.path}/missing.json']),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        () => reader.readFilesFromPaths([tempDir.path]),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        () => reader.readFilesFromPaths([binaryFile.path]),
        throwsA(anyOf(isA<ValidationFailure>(), isA<StorageFailure>())),
      );
    });

    test('IoExportWriter writes to Book-keep subfolder and IoImportReader discovers files in Book-keep first', () async {
      final tempDir = await Directory.systemTemp.createTemp('book_keep_dir_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final writer = IoExportWriter(directoryResolver: () async => tempDir);
      final res = await writer.writeExport(
        fileName: 'sub/Alice:Summary?.md',
        content: '# Alice Summary\n',
        mimeType: 'text/markdown',
      );

      expect(res.success, isTrue);
      expect(res.filePath, isNotNull);
      expect(res.filePath!, contains('/Book-keep/'));
      expect(
        res.message,
        equals('Exported to Book-keep/sub_Alice_Summary_.md'),
      );
      expect(await Directory('${tempDir.path}/Book-keep').exists(), isTrue);
      expect(await File(res.filePath!).exists(), isTrue);

      // Legacy root file alongside Book-keep file -> both Book-keep and root exports are discovered
      await File('${tempDir.path}/legacy.csv').writeAsString('legacy');

      final reader = IoImportReader(directoryResolver: () async => tempDir);
      final discovered = await reader.listSavedExportFiles(
        allowedExtensions: const ['md', 'csv'],
      );
      expect(
        discovered.map((f) => f.fileName),
        equals(['legacy.csv', 'sub_Alice_Summary_.md']),
      );
      expect(discovered.last.content, equals('# Alice Summary\n'));
    });
  });
}
