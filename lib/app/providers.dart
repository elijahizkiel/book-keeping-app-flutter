import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_transactions_repository.dart';
import 'package:bookkeeping_app/data/services/data_export_service.dart';
import 'package:bookkeeping_app/data/services/data_import_service.dart';
import 'package:bookkeeping_app/data/services/export_opener_factory.dart';
import 'package:bookkeeping_app/data/services/export_writer_factory.dart';
import 'package:bookkeeping_app/data/services/import_reader_factory.dart';
import 'package:bookkeeping_app/domain/entities/balance_summary.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/domain/repositories/friends_repository.dart';
import 'package:bookkeeping_app/domain/repositories/preferences_repository.dart';
import 'package:bookkeeping_app/domain/repositories/transactions_repository.dart';
import 'package:bookkeeping_app/domain/services/export_opener.dart';
import 'package:bookkeeping_app/domain/services/export_writer.dart';
import 'package:bookkeeping_app/domain/services/import_reader.dart';

// Repository Providers
final friendsRepositoryProvider = Provider<FriendsRepository>((ref) {
  return InMemoryFriendsRepository();
});

final transactionsRepositoryProvider = Provider<TransactionsRepository>((ref) {
  return InMemoryTransactionsRepository();
});

final preferencesRepositoryProvider = Provider<PreferencesRepository>((ref) {
  throw UnimplementedError(
    'Initialize preferencesRepositoryProvider in bootstrap',
  );
});

// Export & Import Service Providers
final exportWriterProvider = Provider<ExportWriter>((ref) {
  return createExportWriter();
});

final dataExportServiceProvider = Provider<DataExportService>((ref) {
  return DataExportService(ref.watch(exportWriterProvider));
});

final importReaderProvider = Provider<ImportReader>((ref) {
  return createImportReader();
});

final dataImportServiceProvider = Provider<DataImportService>((ref) {
  return const DataImportService();
});

final exportOpenerProvider = Provider<ExportOpener>((ref) {
  return createExportOpener();
});

// Preferences Readiness & Router Refresh
final preferencesReadyProvider =
    NotifierProvider<PreferencesReadyNotifier, bool>(
      PreferencesReadyNotifier.new,
    );

class PreferencesReadyNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setReady(bool ready) {
    if (state != ready) {
      state = ready;
    }
  }
}

class RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

final routerRefreshProvider = Provider<RouterRefreshNotifier>((ref) {
  final notifier = RouterRefreshNotifier();
  ref.listen<UserPreferences>(preferencesStateProvider, (prev, next) {
    if (prev?.hasCompletedOnboarding != next.hasCompletedOnboarding) {
      notifier.notify();
    }
  });
  ref.listen<bool>(preferencesReadyProvider, (prev, next) {
    if (prev != next) {
      notifier.notify();
    }
  });
  ref.onDispose(notifier.dispose);
  return notifier;
});

// App State Providers
final preferencesStateProvider =
    NotifierProvider<PreferencesNotifier, UserPreferences>(
      PreferencesNotifier.new,
    );

class PreferencesNotifier extends Notifier<UserPreferences> {
  Future<void>? _loadFuture;
  int _mutationEpoch = 0;

  @override
  UserPreferences build() {
    final repo = ref.watch(preferencesRepositoryProvider);
    _loadFuture = null;
    Future.microtask(() {
      if (!ref.mounted) return;
      ensureLoaded(repo: repo);
    });
    return const UserPreferences();
  }

  Future<void> ensureLoaded({PreferencesRepository? repo}) {
    final PreferencesRepository targetRepo =
        repo ?? ref.read(preferencesRepositoryProvider);
    return _loadFuture ??= _performLoad(targetRepo);
  }

  Future<void> _performLoad(PreferencesRepository repo) async {
    final startEpoch = _mutationEpoch;
    try {
      final loaded = await repo.getPreferences();
      if (!ref.mounted) return;
      if (_mutationEpoch == startEpoch) {
        state = loaded;
      }
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    } catch (_) {
      if (ref.mounted) {
        ref.read(preferencesReadyProvider.notifier).setReady(true);
      }
    }
  }

  Future<void> completeOnboarding({String? userName}) async {
    _mutationEpoch++;
    final repo = ref.read(preferencesRepositoryProvider);
    if (userName != null && userName.trim().isNotEmpty) {
      final trimmed = userName.trim();
      await repo.setUserName(trimmed);
      state = state.copyWith(userName: trimmed);
    }
    await repo.setOnboardingCompleted(true);
    state = state.copyWith(hasCompletedOnboarding: true);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> setTheme(AppThemePreference theme) async {
    _mutationEpoch++;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setThemePreference(theme);
    state = state.copyWith(themePreference: theme);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> setCurrency(String code, String symbol) async {
    _mutationEpoch++;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setCurrency(code, symbol);
    state = state.copyWith(currencyCode: code, currencySymbol: symbol);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> setUserName(String name) async {
    _mutationEpoch++;
    final trimmed = name.trim().isEmpty ? 'User' : name.trim();
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setUserName(trimmed);
    state = state.copyWith(userName: trimmed);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> updateUserProfile({
    required String userName,
    String? email,
    String? phone,
    List<BankAccount> bankAccounts = const [],
  }) async {
    _mutationEpoch++;
    final trimmedName = userName.trim().isEmpty ? 'User' : userName.trim();
    final trimmedEmail = email?.trim();
    final trimmedPhone = phone?.trim();
    final normalizedEmail = (trimmedEmail == null || trimmedEmail.isEmpty)
        ? null
        : trimmedEmail;
    final normalizedPhone = (trimmedPhone == null || trimmedPhone.isEmpty)
        ? null
        : trimmedPhone;
    final immutableAccounts = List<BankAccount>.unmodifiable(bankAccounts);

    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setUserProfile(
      userName: trimmedName,
      email: normalizedEmail,
      phone: normalizedPhone,
      bankAccounts: immutableAccounts,
    );
    state = state.copyWith(
      userName: trimmedName,
      userEmail: normalizedEmail,
      clearUserEmail: normalizedEmail == null,
      userPhone: normalizedPhone,
      clearUserPhone: normalizedPhone == null,
      userBankAccounts: immutableAccounts,
    );
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> setDateFormat(AppDateFormatPreference format) async {
    _mutationEpoch++;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setDateFormat(format);
    state = state.copyWith(dateFormatPreference: format);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> setLocaleCode(String code) async {
    _mutationEpoch++;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setLocaleCode(code);
    state = state.copyWith(localeCode: code);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> setStoragePermissionAcknowledged(bool acknowledged) async {
    _mutationEpoch++;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setStoragePermissionAcknowledged(acknowledged);
    state = state.copyWith(localStoragePermissionAcknowledged: acknowledged);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> toggleNetBalanceVisibility() async {
    _mutationEpoch++;
    final next = !state.hideNetBalance;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setBalanceVisibility(hideNetBalance: next);
    state = state.copyWith(hideNetBalance: next);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> toggleCreditBalanceVisibility() async {
    _mutationEpoch++;
    final next = !state.hideCreditBalance;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setBalanceVisibility(hideCreditBalance: next);
    state = state.copyWith(hideCreditBalance: next);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> toggleDebtBalanceVisibility() async {
    _mutationEpoch++;
    final next = !state.hideDebtBalance;
    final repo = ref.read(preferencesRepositoryProvider);
    await repo.setBalanceVisibility(hideDebtBalance: next);
    state = state.copyWith(hideDebtBalance: next);
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }

  Future<void> resetAll() async {
    _mutationEpoch++;
    final repo = ref.read(preferencesRepositoryProvider);
    final friendsRepo = ref.read(friendsRepositoryProvider);
    final txRepo = ref.read(transactionsRepositoryProvider);

    await repo.clearAllData();
    await friendsRepo.clearAll();
    await txRepo.clearAll();

    ref.invalidate(friendsListProvider);
    ref.invalidate(allTransactionsProvider);
    ref.invalidate(transactionFilterProvider);
    state = const UserPreferences();
    if (ref.mounted) {
      ref.read(preferencesReadyProvider.notifier).setReady(true);
    }
  }
}

// Friends List Provider
final friendsListProvider =
    AsyncNotifierProvider<FriendsListNotifier, List<Friend>>(
      FriendsListNotifier.new,
    );

class FriendsListNotifier extends AsyncNotifier<List<Friend>> {
  @override
  Future<List<Friend>> build() async {
    return ref.watch(friendsRepositoryProvider).getFriends();
  }

  Future<void> addFriend(Friend friend) async {
    await ref.read(friendsRepositoryProvider).addFriend(friend);
    ref.invalidateSelf();
  }

  Future<void> updateFriend(Friend friend) async {
    await ref.read(friendsRepositoryProvider).updateFriend(friend);
    ref.invalidateSelf();
  }

  Future<void> deleteFriend(String id) async {
    await ref
        .read(transactionsRepositoryProvider)
        .deleteTransactionsByFriend(id);
    await ref.read(friendsRepositoryProvider).deleteFriend(id);
    ref.invalidateSelf();
    ref.invalidate(allTransactionsProvider);
  }
}

// Transactions Filter Provider
final transactionFilterProvider =
    NotifierProvider<TransactionFilterNotifier, FilterCriteria>(
      TransactionFilterNotifier.new,
    );

class TransactionFilterNotifier extends Notifier<FilterCriteria> {
  @override
  FilterCriteria build() => const FilterCriteria();

  void update(FilterCriteria filter) {
    state = filter;
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setDirectionFilter(DirectionFilter direction) {
    state = state.copyWith(directionFilter: direction);
  }

  void setDateRangeFilter(DateRangeFilter dateRange) {
    state = state.copyWith(
      dateRangeFilter: dateRange,
      clearCustomDates: dateRange != DateRangeFilter.custom,
    );
  }

  void setCustomDateRange(DateTime? start, DateTime? end) {
    state = state.copyWith(
      dateRangeFilter: DateRangeFilter.custom,
      customStartDate: start,
      customEndDate: end,
      clearCustomStartDate: start == null,
      clearCustomEndDate: end == null,
    );
  }

  void setSortOption(TransactionSortOption sortOption) {
    state = state.copyWith(sortOption: sortOption);
  }

  void setFriendId(String? friendId) {
    state = state.copyWith(friendId: friendId, clearFriendId: friendId == null);
  }

  void setCategory(String? category) {
    state = state.copyWith(category: category, clearCategory: category == null);
  }

  void clearFilters() {
    state = const FilterCriteria();
  }
}

// Unfiltered Transactions Source-of-Truth Provider
final allTransactionsProvider =
    AsyncNotifierProvider<AllTransactionsNotifier, List<Transaction>>(
      AllTransactionsNotifier.new,
    );

class AllTransactionsNotifier extends AsyncNotifier<List<Transaction>> {
  @override
  Future<List<Transaction>> build() async {
    return ref.watch(transactionsRepositoryProvider).getTransactions(null);
  }

  Future<void> addTransaction(Transaction tx) async {
    await ref.read(transactionsRepositoryProvider).addTransaction(tx);
    ref.invalidateSelf();
  }

  Future<void> updateTransaction(Transaction tx) async {
    await ref.read(transactionsRepositoryProvider).updateTransaction(tx);
    ref.invalidateSelf();
  }

  Future<void> deleteTransaction(String id) async {
    await ref.read(transactionsRepositoryProvider).deleteTransaction(id);
    ref.invalidateSelf();
  }

  Future<void> settleTransaction(String id) async {
    await ref.read(transactionsRepositoryProvider).settleTransaction(id);
    ref.invalidateSelf();
  }

  Future<void> unsettleTransaction(String id) async {
    await ref.read(transactionsRepositoryProvider).unsettleTransaction(id);
    ref.invalidateSelf();
  }

  Future<void> settleAllForFriend(String friendId) async {
    await ref.read(transactionsRepositoryProvider).settleAllForFriend(friendId);
    ref.invalidateSelf();
  }
}

// Filtered & Sorted Transactions List Provider
final transactionsListProvider =
    AsyncNotifierProvider<TransactionsListNotifier, List<Transaction>>(
      TransactionsListNotifier.new,
    );

class TransactionsListNotifier extends AsyncNotifier<List<Transaction>> {
  @override
  Future<List<Transaction>> build() async {
    final allTxs = await ref.watch(allTransactionsProvider.future);
    final filter = ref.watch(transactionFilterProvider);
    final friendsAsync = ref.watch(friendsListProvider);
    final friendNames = friendsAsync.maybeWhen(
      data: (friends) => {for (final f in friends) f.id: f.name},
      orElse: () => const <String, String>{},
    );

    final filtered = allTxs.where(
      (tx) => filter.matches(tx, friendNames: friendNames),
    );
    return List.unmodifiable(filter.applySort(filtered));
  }

  Future<void> addTransaction(Transaction tx) async {
    await ref.read(transactionsRepositoryProvider).addTransaction(tx);
    ref.invalidate(allTransactionsProvider);
  }

  Future<void> updateTransaction(Transaction tx) async {
    await ref.read(transactionsRepositoryProvider).updateTransaction(tx);
    ref.invalidate(allTransactionsProvider);
  }

  Future<void> deleteTransaction(String id) async {
    await ref.read(transactionsRepositoryProvider).deleteTransaction(id);
    ref.invalidate(allTransactionsProvider);
  }

  Future<void> settleTransaction(String id) async {
    await ref.read(transactionsRepositoryProvider).settleTransaction(id);
    ref.invalidate(allTransactionsProvider);
  }

  Future<void> unsettleTransaction(String id) async {
    await ref.read(transactionsRepositoryProvider).unsettleTransaction(id);
    ref.invalidate(allTransactionsProvider);
  }

  Future<void> settleAllForFriend(String friendId) async {
    await ref.read(transactionsRepositoryProvider).settleAllForFriend(friendId);
    ref.invalidate(allTransactionsProvider);
  }
}

// Balance Summary Provider (Calculated strictly from unfiltered pending transactions)
final balanceSummaryProvider = Provider<BalanceSummary>((ref) {
  final transactionsAsync = ref.watch(allTransactionsProvider);
  return transactionsAsync.maybeWhen(
    data: (txs) => BalanceSummary.fromTransactions(txs),
    orElse: () => BalanceSummary.zero,
  );
});

// Multi-Currency Balance Summary Provider (Grouped separately per currency)
final multiCurrencyBalanceSummaryProvider =
    Provider<MultiCurrencyBalanceSummary>((ref) {
      final transactionsAsync = ref.watch(allTransactionsProvider);
      final prefs = ref.watch(preferencesStateProvider);
      return transactionsAsync.maybeWhen(
        data: (txs) => MultiCurrencyBalanceSummary.fromTransactions(
          txs,
          defaultCurrencyCode: prefs.currencyCode,
          defaultCurrencySymbol: prefs.currencySymbol,
        ),
        orElse: () => MultiCurrencyBalanceSummary(
          entries: [
            CurrencyBalanceEntry(
              currencyCode: prefs.currencyCode,
              currencySymbol: prefs.currencySymbol,
              summary: BalanceSummary.zero,
            ),
          ],
        ),
      );
    });

// Per-Friend Balance Provider (Calculated strictly from unfiltered pending transactions)
final friendBalanceProvider = Provider.family<BalanceSummary, String>((
  ref,
  friendId,
) {
  final transactionsAsync = ref.watch(allTransactionsProvider);
  return transactionsAsync.maybeWhen(
    data: (txs) {
      final friendTxs = txs.where((t) => t.friendId == friendId);
      return BalanceSummary.fromTransactions(friendTxs);
    },
    orElse: () => BalanceSummary.zero,
  );
});

// Per-Friend Multi-Currency Balance Provider
final multiCurrencyFriendBalanceProvider =
    Provider.family<MultiCurrencyBalanceSummary, String>((ref, friendId) {
      final transactionsAsync = ref.watch(allTransactionsProvider);
      final prefs = ref.watch(preferencesStateProvider);
      return transactionsAsync.maybeWhen(
        data: (txs) {
          final friendTxs = txs.where((t) => t.friendId == friendId);
          return MultiCurrencyBalanceSummary.fromTransactions(
            friendTxs,
            defaultCurrencyCode: prefs.currencyCode,
            defaultCurrencySymbol: prefs.currencySymbol,
          );
        },
        orElse: () => MultiCurrencyBalanceSummary(
          entries: [
            CurrencyBalanceEntry(
              currencyCode: prefs.currencyCode,
              currencySymbol: prefs.currencySymbol,
              summary: BalanceSummary.zero,
            ),
          ],
        ),
      );
    });
