import 'package:bookkeeping_app/domain/entities/transaction.dart';

enum DateRangeFilter { allTime, thisMonth, last30Days, custom }

enum DirectionFilter { all, owedToUser, owes, settled }

enum TransactionSortOption { newest, oldest, highestAmount, lowestAmount }

class FilterCriteria {
  final String searchQuery;
  final DirectionFilter directionFilter;
  final DateRangeFilter dateRangeFilter;
  final DateTime? customStartDate;
  final DateTime? customEndDate;
  final String? friendId;
  final String? category;
  final TransactionSortOption sortOption;

  const FilterCriteria({
    this.searchQuery = '',
    this.directionFilter = DirectionFilter.all,
    this.dateRangeFilter = DateRangeFilter.allTime,
    this.customStartDate,
    this.customEndDate,
    this.friendId,
    this.category,
    this.sortOption = TransactionSortOption.newest,
  });

  bool matches(Transaction tx, {Map<String, String>? friendNames}) {
    if (friendId != null && tx.friendId != friendId) {
      return false;
    }

    if (category != null &&
        tx.category.toLowerCase() != category!.toLowerCase()) {
      return false;
    }

    // Direction filter
    switch (directionFilter) {
      case DirectionFilter.all:
        break;
      case DirectionFilter.owedToUser:
        if (tx.isSettled || tx.direction != TransactionDirection.owedToUser) {
          return false;
        }
        break;
      case DirectionFilter.owes:
        if (tx.isSettled || tx.direction != TransactionDirection.owes) {
          return false;
        }
        break;
      case DirectionFilter.settled:
        if (!tx.isSettled) {
          return false;
        }
        break;
    }

    // Date range filter
    final now = DateTime.now();
    switch (dateRangeFilter) {
      case DateRangeFilter.allTime:
        break;
      case DateRangeFilter.thisMonth:
        if (tx.date.year != now.year || tx.date.month != now.month) {
          return false;
        }
        break;
      case DateRangeFilter.last30Days:
        final thirtyDaysAgo = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 30));
        final endOfToday = DateTime(
          now.year,
          now.month,
          now.day,
          23,
          59,
          59,
          999,
        );
        if (tx.date.isBefore(thirtyDaysAgo) || tx.date.isAfter(endOfToday)) {
          return false;
        }
        break;
      case DateRangeFilter.custom:
        if (customStartDate != null) {
          final startBound = DateTime(
            customStartDate!.year,
            customStartDate!.month,
            customStartDate!.day,
          );
          if (tx.date.isBefore(startBound)) {
            return false;
          }
        }
        if (customEndDate != null) {
          final endBound = DateTime(
            customEndDate!.year,
            customEndDate!.month,
            customEndDate!.day,
            23,
            59,
            59,
            999,
          );
          if (tx.date.isAfter(endBound)) {
            return false;
          }
        }
        break;
    }

    // Search query
    if (searchQuery.trim().isNotEmpty) {
      final q = searchQuery.trim().toLowerCase();
      final matchDesc = tx.description.toLowerCase().contains(q);
      final matchCat = tx.category.toLowerCase().contains(q);
      final matchNotes = tx.notes?.toLowerCase().contains(q) == true;
      final matchFriend =
          friendNames != null &&
          friendNames[tx.friendId]?.toLowerCase().contains(q) == true;
      if (!matchDesc && !matchCat && !matchNotes && !matchFriend) {
        return false;
      }
    }

    return true;
  }

  List<Transaction> applySort(Iterable<Transaction> items) {
    final sorted = List<Transaction>.from(items);
    sorted.sort((a, b) {
      switch (sortOption) {
        case TransactionSortOption.newest:
          final cmp = b.date.compareTo(a.date);
          return cmp != 0 ? cmp : b.createdAt.compareTo(a.createdAt);
        case TransactionSortOption.oldest:
          final cmp = a.date.compareTo(b.date);
          return cmp != 0 ? cmp : a.createdAt.compareTo(b.createdAt);
        case TransactionSortOption.highestAmount:
          final cmp = b.amountMinor.compareTo(a.amountMinor);
          return cmp != 0 ? cmp : b.date.compareTo(a.date);
        case TransactionSortOption.lowestAmount:
          final cmp = a.amountMinor.compareTo(b.amountMinor);
          return cmp != 0 ? cmp : b.date.compareTo(a.date);
      }
    });
    return sorted;
  }

  FilterCriteria copyWith({
    String? searchQuery,
    DirectionFilter? directionFilter,
    DateRangeFilter? dateRangeFilter,
    DateTime? customStartDate,
    DateTime? customEndDate,
    String? friendId,
    String? category,
    TransactionSortOption? sortOption,
    bool clearFriendId = false,
    bool clearCategory = false,
    bool clearCustomDates = false,
    bool clearCustomStartDate = false,
    bool clearCustomEndDate = false,
  }) {
    return FilterCriteria(
      searchQuery: searchQuery ?? this.searchQuery,
      directionFilter: directionFilter ?? this.directionFilter,
      dateRangeFilter: dateRangeFilter ?? this.dateRangeFilter,
      customStartDate: (clearCustomDates || clearCustomStartDate)
          ? null
          : (customStartDate ?? this.customStartDate),
      customEndDate: (clearCustomDates || clearCustomEndDate)
          ? null
          : (customEndDate ?? this.customEndDate),
      friendId: clearFriendId ? null : (friendId ?? this.friendId),
      category: clearCategory ? null : (category ?? this.category),
      sortOption: sortOption ?? this.sortOption,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FilterCriteria &&
          runtimeType == other.runtimeType &&
          searchQuery == other.searchQuery &&
          directionFilter == other.directionFilter &&
          dateRangeFilter == other.dateRangeFilter &&
          customStartDate == other.customStartDate &&
          customEndDate == other.customEndDate &&
          friendId == other.friendId &&
          category == other.category &&
          sortOption == other.sortOption;

  @override
  int get hashCode =>
      searchQuery.hashCode ^
      directionFilter.hashCode ^
      dateRangeFilter.hashCode ^
      customStartDate.hashCode ^
      customEndDate.hashCode ^
      friendId.hashCode ^
      category.hashCode ^
      sortOption.hashCode;
}
