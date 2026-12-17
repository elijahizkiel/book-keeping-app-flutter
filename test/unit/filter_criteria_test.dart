import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';

import '../fixtures/sample_data.dart';

void main() {
  group('FilterCriteria Unit Tests', () {
    test('filters by direction correctly', () {
      const owesFilter = FilterCriteria(directionFilter: DirectionFilter.owes);
      final owesList = SampleData.transactions
          .where((t) => owesFilter.matches(t))
          .toList();
      expect(owesList.length, equals(2));
      expect(
        owesList.every(
          (t) => t.direction == TransactionDirection.owes && !t.isSettled,
        ),
        isTrue,
      );

      const creditFilter = FilterCriteria(
        directionFilter: DirectionFilter.owedToUser,
      );
      final creditList = SampleData.transactions
          .where((t) => creditFilter.matches(t))
          .toList();
      expect(creditList.length, equals(1));
      expect(creditList.first.id, equals('tx1'));

      const settledFilter = FilterCriteria(
        directionFilter: DirectionFilter.settled,
      );
      final settledList = SampleData.transactions
          .where((t) => settledFilter.matches(t))
          .toList();
      expect(settledList.length, equals(1));
      expect(settledList.first.id, equals('tx3'));
    });

    test('filters by friendId correctly', () {
      const friendFilter = FilterCriteria(friendId: 'f2');
      final list = SampleData.transactions
          .where((t) => friendFilter.matches(t))
          .toList();
      expect(list.length, equals(1));
      expect(list.first.friendId, equals('f2'));
    });

    test('filters by search text across description, category, notes, and friend name', () {
      final names = {'f1': 'Alice Johnson', 'f2': 'Bob Smith'};
      final txWithNotes = SampleData.tx1Credit.copyWith(
        notes: 'Paid split bill via CashApp',
      );
      final txNoNotes = SampleData.tx2Debt.copyWith(notes: null);

      const searchBistro = FilterCriteria(searchQuery: 'Bistro');
      expect(searchBistro.matches(txWithNotes, friendNames: names), isTrue);
      expect(searchBistro.matches(txNoNotes, friendNames: names), isFalse);

      const searchCategory = FilterCriteria(searchQuery: 'travel');
      expect(searchCategory.matches(txNoNotes, friendNames: names), isTrue);

      const searchNotes = FilterCriteria(searchQuery: '  CASHAPP  ');
      expect(searchNotes.matches(txWithNotes, friendNames: names), isTrue);
      expect(searchNotes.matches(txNoNotes, friendNames: names), isFalse);

      const searchFriend = FilterCriteria(searchQuery: 'Alice');
      expect(searchFriend.matches(txWithNotes, friendNames: names), isTrue);
      expect(searchFriend.matches(txWithNotes, friendNames: null), isFalse);
      expect(
        searchFriend.matches(txWithNotes, friendNames: {'other': 'Alice'}),
        isFalse,
      );
    });

    test('includes same-day end-of-day transactions in last30Days and custom ranges', () {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day, 0, 0, 0);
      final todayLate = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
      final tomorrowStart = DateTime(
        now.year,
        now.month,
        now.day,
      ).add(const Duration(days: 1));
      final thirtyDaysAgo = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 30));
      final thirtyOneDaysAgo = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 31));

      Transaction makeTx(DateTime date) =>
          SampleData.tx1Credit.copyWith(date: date);

      const last30 = FilterCriteria(
        dateRangeFilter: DateRangeFilter.last30Days,
      );
      expect(last30.matches(makeTx(todayStart)), isTrue);
      expect(last30.matches(makeTx(todayLate)), isTrue);
      expect(last30.matches(makeTx(thirtyDaysAgo)), isTrue);
      expect(last30.matches(makeTx(thirtyOneDaysAgo)), isFalse);
      expect(last30.matches(makeTx(tomorrowStart)), isFalse);

      final customStart = DateTime(2026, 2, 10, 10, 0);
      final customEnd = DateTime(2026, 2, 12, 8, 0);
      final custom = FilterCriteria(
        dateRangeFilter: DateRangeFilter.custom,
        customStartDate: customStart,
        customEndDate: customEnd,
      );
      expect(custom.matches(makeTx(DateTime(2026, 2, 10, 0, 0, 0))), isTrue);
      expect(
        custom.matches(makeTx(DateTime(2026, 2, 12, 23, 59, 59, 999))),
        isTrue,
      );
      expect(
        custom.matches(makeTx(DateTime(2026, 2, 9, 23, 59, 59, 999))),
        isFalse,
      );
      expect(custom.matches(makeTx(DateTime(2026, 2, 13, 0, 0, 0))), isFalse);
    });

    test(
      'applySort orders by newest, oldest, highestAmount, and lowestAmount',
      () {
        final tEarlySmall = Transaction(
          id: 'a',
          friendId: 'f1',
          description: 'Early Small',
          amountMinor: 500,
          direction: TransactionDirection.owes,
          date: DateTime(2026, 1, 10),
          createdAt: DateTime(2026, 1, 10, 9, 0),
        );
        final tSameDateLaterCreate = Transaction(
          id: 'b',
          friendId: 'f1',
          description: 'Same Date Large',
          amountMinor: 9000,
          direction: TransactionDirection.owes,
          date: DateTime(2026, 1, 10),
          createdAt: DateTime(2026, 1, 10, 12, 0),
        );
        final tLatestMid = Transaction(
          id: 'c',
          friendId: 'f2',
          description: 'Latest Mid',
          amountMinor: 2500,
          direction: TransactionDirection.owedToUser,
          date: DateTime(2026, 2, 1),
          createdAt: DateTime(2026, 2, 1, 8, 0),
        );
        final tEqualAmountOlder = Transaction(
          id: 'd',
          friendId: 'f2',
          description: 'Equal Amount Older',
          amountMinor: 2500,
          direction: TransactionDirection.owedToUser,
          date: DateTime(2026, 1, 15),
          createdAt: DateTime(2026, 1, 15, 8, 0),
        );

        final items = [
          tEarlySmall,
          tSameDateLaterCreate,
          tLatestMid,
          tEqualAmountOlder,
        ];

        expect(
          const FilterCriteria(sortOption: TransactionSortOption.newest)
              .applySort(items)
              .map((t) => t.id),
          equals(['c', 'd', 'b', 'a']),
        );
        expect(
          const FilterCriteria(sortOption: TransactionSortOption.oldest)
              .applySort(items)
              .map((t) => t.id),
          equals(['a', 'b', 'd', 'c']),
        );
        expect(
          const FilterCriteria(sortOption: TransactionSortOption.highestAmount)
              .applySort(items)
              .map((t) => t.id),
          equals(['b', 'c', 'd', 'a']),
        );
        expect(
          const FilterCriteria(sortOption: TransactionSortOption.lowestAmount)
              .applySort(items)
              .map((t) => t.id),
          equals(['a', 'c', 'd', 'b']),
        );
      },
    );

    test('copyWith supports clearing nullable fields', () {
      final initial = FilterCriteria(
        friendId: 'f1',
        category: 'Food',
        dateRangeFilter: DateRangeFilter.custom,
        customStartDate: DateTime(2026, 1, 1),
        customEndDate: DateTime(2026, 1, 31),
        sortOption: TransactionSortOption.highestAmount,
      );

      final clearedFriend = initial.copyWith(clearFriendId: true);
      expect(clearedFriend.friendId, isNull);
      expect(clearedFriend.category, equals('Food'));

      final clearedCategory = clearedFriend.copyWith(clearCategory: true);
      expect(clearedCategory.category, isNull);
      expect(clearedCategory.customStartDate, isNotNull);

      final clearedDates = clearedCategory.copyWith(clearCustomDates: true);
      expect(clearedDates.customStartDate, isNull);
      expect(clearedDates.customEndDate, isNull);
      expect(
        clearedDates.sortOption,
        equals(TransactionSortOption.highestAmount),
      );
    });
  });
}
