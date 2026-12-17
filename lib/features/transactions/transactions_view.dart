import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/core/widgets/activity_tile.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/confirm_dialog.dart';
import 'package:bookkeeping_app/core/widgets/data_transfer_dialogs.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/balance_summary.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/features/transactions/widgets/transaction_category_utils.dart';

enum TransactionsViewMode { list, grid, table }

class TransactionsView extends ConsumerStatefulWidget {
  const TransactionsView({super.key});

  @override
  ConsumerState<TransactionsView> createState() => _TransactionsViewState();
}

class _TransactionsViewState extends ConsumerState<TransactionsView> {
  final TextEditingController _searchController = TextEditingController();
  TransactionsViewMode _viewMode = TransactionsViewMode.list;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    final existingQuery = ref.read(transactionFilterProvider).searchQuery;
    if (existingQuery.isNotEmpty) {
      _searchController.text = existingQuery;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _navigate(BuildContext context, String location) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(location);
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(allTransactionsProvider);
    ref.invalidate(friendsListProvider);
    await Future.wait([
      ref
          .read(allTransactionsProvider.future)
          .catchError((_) => <Transaction>[]),
      ref.read(friendsListProvider.future).catchError((_) => <Friend>[]),
    ]);
  }

  String _txCurrencyCode(Transaction tx, UserPreferences prefs) =>
      tx.resolveCurrencyCode(prefs.currencyCode);

  String _txCurrencySymbol(Transaction tx, UserPreferences prefs) {
    final code = _txCurrencyCode(tx, prefs);
    final fallback = code == prefs.currencyCode
        ? prefs.currencySymbol
        : AppStrings.currencyForCode(code).symbol;
    return tx.resolveCurrencySymbol(fallback);
  }

  Future<void> _selectDateRange(DateRangeFilter range) async {
    final notifier = ref.read(transactionFilterProvider.notifier);
    if (range != DateRangeFilter.custom) {
      notifier.setDateRangeFilter(range);
      return;
    }

    final current = ref.read(transactionFilterProvider);
    final now = DateTime.now();
    final initialRange =
        (current.customStartDate != null && current.customEndDate != null)
        ? DateTimeRange(
            start: current.customStartDate!,
            end: current.customEndDate!,
          )
        : DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialDateRange: initialRange,
    );

    if (picked != null && mounted) {
      notifier.setCustomDateRange(picked.start, picked.end);
    }
  }

  Future<void> _exportCsv(
    List<Transaction> txs,
    Map<String, String> friendNames,
    UserPreferences prefs,
  ) async {
    if (_isExporting) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Confirm Export?',
      message: 'Your transaction data will be exported as CSV. Do you want to proceed?',
      confirmLabel: 'Export',
      icon: Icons.file_download_outlined,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isExporting = true);
    try {
      final result = await ref
          .read(dataExportServiceProvider)
          .exportTransactionsCsv(
            transactions: txs,
            friendNames: friendNames,
            dateFormat: prefs.dateFormatPreference,
            currencyCode: prefs.currencyCode,
            currencySymbol: prefs.currencySymbol,
          );
      if (mounted) {
        showExportCompletionSnackBar(
          context,
          message: result.success
              ? AppStrings.exportSuccess
              : (result.message.trim().isNotEmpty
                    ? result.message
                    : AppStrings.exportFailure),
          filePath: result.success ? result.filePath : null,
          mimeType: 'text/csv',
          opener: ref.read(exportOpenerProvider),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(AppStrings.exportFailure)));
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  String _sortLabel(TransactionSortOption option) {
    switch (option) {
      case TransactionSortOption.newest:
        return 'Newest';
      case TransactionSortOption.oldest:
        return 'Oldest';
      case TransactionSortOption.highestAmount:
        return 'Highest';
      case TransactionSortOption.lowestAmount:
        return 'Lowest';
    }
  }

  String _dateRangeLabel(FilterCriteria filter, UserPreferences prefs) {
    switch (filter.dateRangeFilter) {
      case DateRangeFilter.allTime:
        return 'All Time';
      case DateRangeFilter.thisMonth:
        return 'This Month';
      case DateRangeFilter.last30Days:
        return 'Last 30 Days';
      case DateRangeFilter.custom:
        if (filter.customStartDate != null && filter.customEndDate != null) {
          final start = DateFormatter.formatShort(filter.customStartDate!);
          final end = DateFormatter.formatShort(filter.customEndDate!);
          return '$start - $end';
        }
        return 'Custom';
    }
  }

  String _groupHeaderLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMMM yyyy').format(date);
  }

  List<_GroupedListEntry> _buildGroupedEntries(
    List<Transaction> txs,
    TransactionSortOption sortOption,
  ) {
    if (sortOption == TransactionSortOption.highestAmount ||
        sortOption == TransactionSortOption.lowestAmount) {
      return [for (final tx in txs) _GroupedListEntry.item(tx)];
    }

    final entries = <_GroupedListEntry>[];
    String? lastHeader;
    for (final tx in txs) {
      final header = _groupHeaderLabel(tx.date);
      if (header != lastHeader) {
        entries.add(_GroupedListEntry.header(header));
        lastHeader = header;
      }
      entries.add(_GroupedListEntry.item(tx));
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(transactionsListProvider);
    final friendsAsync = ref.watch(friendsListProvider);
    final filter = ref.watch(transactionFilterProvider);
    final prefs = ref.watch(preferencesStateProvider);

    final friendsById = friendsAsync.maybeWhen(
      data: (list) => {for (final f in list) f.id: f},
      orElse: () => <String, Friend>{},
    );
    final friendNames = {
      for (final entry in friendsById.entries) entry.key: entry.value.name,
    };

    final currentTxs = transactionsAsync.value ?? const <Transaction>[];
    final filteredMultiSummary = MultiCurrencyBalanceSummary.fromTransactions(
      currentTxs,
      defaultCurrencyCode: prefs.currencyCode,
      defaultCurrencySymbol: prefs.currencySymbol,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Transactions',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            key: const Key('tx_export_csv_button'),
            icon: _isExporting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.file_download_outlined),
            tooltip: 'Export CSV',
            onPressed: _isExporting
                ? null
                : () => _exportCsv(currentTxs, friendNames, prefs),
          ),
          IconButton(
            key: const Key('tx_add_button'),
            icon: const Icon(
              Icons.add_circle,
              color: AppColors.primary,
              size: 28,
            ),
            tooltip: 'Add Transaction',
            onPressed: () => _navigate(context, '/transactions/new'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('tx_add_fab'),
        heroTag: 'transactions_add_fab',
        onPressed: () => _navigate(context, '/transactions/new'),
        tooltip: 'Add Transaction',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add_rounded),
      ),
      bottomNavigationBar: _TotalsFooterBar(summary: filteredMultiSummary),
      body: Column(
        children: [
          // Inline Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: TextField(
              key: const Key('tx_search_field'),
              controller: _searchController,
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                hintText: 'Search description, friend, or notes...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          ref
                              .read(transactionFilterProvider.notifier)
                              .setSearchQuery('');
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (val) {
                ref
                    .read(transactionFilterProvider.notifier)
                    .setSearchQuery(val);
                setState(() {});
              },
            ),
          ),

          // Direction Filter Chips + Sort & Date Range Controls
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _buildFilterChip(
                  'All',
                  DirectionFilter.all,
                  filter.directionFilter,
                ),
                const SizedBox(width: 6),
                _buildFilterChip(
                  'Owed to me',
                  DirectionFilter.owedToUser,
                  filter.directionFilter,
                ),
                const SizedBox(width: 6),
                _buildFilterChip(
                  'I owe',
                  DirectionFilter.owes,
                  filter.directionFilter,
                ),
                const SizedBox(width: 6),
                _buildFilterChip(
                  'Settled',
                  DirectionFilter.settled,
                  filter.directionFilter,
                ),
                const SizedBox(width: 8),
                PopupMenuButton<TransactionSortOption>(
                  key: const Key('tx_sort_button'),
                  tooltip: 'Sort transactions',
                  initialValue: filter.sortOption,
                  onSelected: (option) {
                    ref
                        .read(transactionFilterProvider.notifier)
                        .setSortOption(option);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: TransactionSortOption.newest,
                      child: Text('Newest'),
                    ),
                    PopupMenuItem(
                      value: TransactionSortOption.oldest,
                      child: Text('Oldest'),
                    ),
                    PopupMenuItem(
                      value: TransactionSortOption.highestAmount,
                      child: Text('Highest'),
                    ),
                    PopupMenuItem(
                      value: TransactionSortOption.lowestAmount,
                      child: Text('Lowest'),
                    ),
                  ],
                  child: _ControlPill(
                    icon: Icons.swap_vert_rounded,
                    label: 'Sort: ${_sortLabel(filter.sortOption)}',
                    isActive: filter.sortOption != TransactionSortOption.newest,
                  ),
                ),
                const SizedBox(width: 6),
                PopupMenuButton<DateRangeFilter>(
                  key: const Key('tx_date_range_button'),
                  tooltip: 'Filter by date range',
                  initialValue: filter.dateRangeFilter,
                  onSelected: _selectDateRange,
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: DateRangeFilter.allTime,
                      child: Text('All Time'),
                    ),
                    PopupMenuItem(
                      value: DateRangeFilter.thisMonth,
                      child: Text('This Month'),
                    ),
                    PopupMenuItem(
                      value: DateRangeFilter.last30Days,
                      child: Text('Last 30 Days'),
                    ),
                    PopupMenuItem(
                      value: DateRangeFilter.custom,
                      child: Text('Custom'),
                    ),
                  ],
                  child: _ControlPill(
                    icon: Icons.calendar_today_outlined,
                    label: _dateRangeLabel(filter, prefs),
                    isActive: filter.dateRangeFilter != DateRangeFilter.allTime,
                  ),
                ),
                if (filter.dateRangeFilter != DateRangeFilter.allTime) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    key: const Key('tx_clear_date_filter_button'),
                    tooltip: 'Clear date filter',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      ref
                          .read(transactionFilterProvider.notifier)
                          .setDateRangeFilter(DateRangeFilter.allTime);
                    },
                  ),
                ],
              ],
            ),
          ),

          // View Mode Switcher
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: _ViewModeSwitcher(
              mode: _viewMode,
              onChanged: (mode) => setState(() => _viewMode = mode),
            ),
          ),

          // Transactions Content
          Expanded(
            child: transactionsAsync.when(
              loading: () =>
                  const LoadingState(message: 'Loading transactions...'),
              error: (err, _) => ErrorState(
                message: 'Could not load transactions: $err',
                onRetry: () => ref.invalidate(allTransactionsProvider),
              ),
              data: (txs) {
                if (txs.isEmpty) {
                  final hasFilters =
                      filter.searchQuery.trim().isNotEmpty ||
                      filter.directionFilter != DirectionFilter.all ||
                      filter.dateRangeFilter != DateRangeFilter.allTime;

                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: EmptyStateView(
                              icon: hasFilters
                                  ? Icons.search_off_rounded
                                  : Icons.receipt_long_outlined,
                              title: hasFilters
                                  ? 'No Matching Transactions'
                                  : 'No Transactions Yet',
                              message: hasFilters
                                  ? 'Try clearing your search or changing active filters.'
                                  : 'Start by adding your first transaction to see it here.',
                              actionLabel: hasFilters
                                  ? 'Clear Filters'
                                  : 'Add Transaction',
                              onAction: hasFilters
                                  ? () {
                                      _searchController.clear();
                                      ref
                                          .read(
                                            transactionFilterProvider.notifier,
                                          )
                                          .clearFilters();
                                      setState(() {});
                                    }
                                  : () =>
                                        _navigate(context, '/transactions/new'),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: switch (_viewMode) {
                    TransactionsViewMode.list => _buildListView(
                      context,
                      txs,
                      friendsById,
                      prefs,
                      filter.sortOption,
                    ),
                    TransactionsViewMode.grid => _buildGridView(
                      context,
                      txs,
                      friendsById,
                      prefs,
                    ),
                    TransactionsViewMode.table => _buildTableView(
                      context,
                      txs,
                      friendsById,
                      prefs,
                    ),
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListView(
    BuildContext context,
    List<Transaction> txs,
    Map<String, Friend> friendsById,
    UserPreferences prefs,
    TransactionSortOption sortOption,
  ) {
    final entries = _buildGroupedEntries(txs, sortOption);

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        if (entry.header != null) {
          return Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8, left: 2),
            child: Text(
              entry.header!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: AppColors.textSecondary(context),
              ),
            ),
          );
        }

        final tx = entry.transaction!;
        final friend = friendsById[tx.friendId];
        final friendName = friend?.name ?? 'Friend';
        final initials =
            friend?.initials ?? (friendName.isNotEmpty ? friendName[0] : '?');
        final txCurrencyCode = _txCurrencyCode(tx, prefs);
        final txCurrencySymbol = _txCurrencySymbol(tx, prefs);

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Dismissible(
            key: ValueKey('tx_dismiss_${tx.id}'),
            background: Container(
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_outlined, color: Colors.white),
                  SizedBox(width: 8),
                  Text(
                    'Edit',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            secondaryBackground: Container(
              decoration: BoxDecoration(
                color: AppColors.debt,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Delete',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(width: 8),
                  Icon(Icons.delete_outline, color: Colors.white),
                ],
              ),
            ),
            confirmDismiss: (direction) async {
              if (direction == DismissDirection.startToEnd) {
                _navigate(context, '/transactions/edit/${tx.id}');
                return false;
              }
              final confirmed = await showConfirmDialog(
                context,
                title: 'Delete Transaction',
                message:
                    'Delete "${tx.description}"? This action cannot be undone.',
                confirmLabel: AppStrings.delete,
                isDestructive: true,
                icon: Icons.delete_outline_rounded,
              );
              if (!confirmed) return false;

              try {
                await ref
                    .read(transactionsListProvider.notifier)
                    .deleteTransaction(tx.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Transaction deleted')),
                  );
                }
                return true;
              } catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Failed to delete transaction: $error'),
                    ),
                  );
                }
                return false;
              }
            },
            onDismissed: (_) {},
            child: ActivityTile(
              title: tx.description,
              subtitle: friendName,
              initials: initials,
              amountMinor: tx.amountMinor,
              isDebt: tx.isDebt,
              isSettled: tx.isSettled,
              categoryIcon: TransactionCategoryUtils.iconFor(tx.category),
              dateLabel: DateFormatter.formatFull(
                tx.date,
                format: prefs.dateFormatPreference,
              ),
              currencyCode: txCurrencyCode,
              currencySymbol: txCurrencySymbol,
              onTap: () => _navigate(context, '/transactions/detail/${tx.id}'),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGridView(
    BuildContext context,
    List<Transaction> txs,
    Map<String, Friend> friendsById,
    UserPreferences prefs,
  ) {
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final crossAxisCount = width >= 640 ? 3 : 2;
    final tileHeight = (textScale > 1.25) ? 188.0 : 158.0;

    return GridView.builder(
      key: const Key('tx_grid_view'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        mainAxisExtent: tileHeight,
      ),
      itemCount: txs.length,
      itemBuilder: (context, index) {
        final tx = txs[index];
        final friendName = friendsById[tx.friendId]?.name ?? 'Friend';
        final fgColor = tx.isSettled
            ? AppColors.textSecondary(context)
            : (tx.isDebt
                  ? AppColors.debtForeground(context)
                  : AppColors.creditForeground(context));
        final signed = MoneyFormatter.format(
          tx.isDebt ? -tx.amountMinor : tx.amountMinor,
          currencyCode: _txCurrencyCode(tx, prefs),
          symbol: _txCurrencySymbol(tx, prefs),
          showSign: true,
        );
        final statusText = tx.isSettled
            ? 'Settled'
            : (tx.isDebt ? AppStrings.youOwe : AppStrings.owedToYou);

        return AppCard(
          padding: const EdgeInsets.all(12),
          onTap: () => _navigate(context, '/transactions/detail/${tx.id}'),
          semanticLabel: '${tx.description}, $friendName, $statusText $signed',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(
                    TransactionCategoryUtils.iconFor(tx.category),
                    size: 16,
                    color: TransactionCategoryUtils.colorFor(
                      tx.category,
                      context,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      signed,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: fgColor,
                      ),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    friendName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: fgColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    DateFormatter.formatShort(tx.date),
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTableView(
    BuildContext context,
    List<Transaction> txs,
    Map<String, Friend> friendsById,
    UserPreferences prefs,
  ) {
    final secondaryColor = AppColors.textSecondary(context);

    return ListView.separated(
      key: const Key('tx_table_view'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      itemCount: txs.length + 1,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    'Date',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secondaryColor,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Friend',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secondaryColor,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Description',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secondaryColor,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Amount',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secondaryColor,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final tx = txs[index - 1];
        final friendName = friendsById[tx.friendId]?.name ?? 'Friend';
        final fgColor = tx.isSettled
            ? secondaryColor
            : (tx.isDebt
                  ? AppColors.debtForeground(context)
                  : AppColors.creditForeground(context));
        final signed = MoneyFormatter.format(
          tx.isDebt ? -tx.amountMinor : tx.amountMinor,
          currencyCode: _txCurrencyCode(tx, prefs),
          symbol: _txCurrencySymbol(tx, prefs),
          showSign: true,
        );
        final statusText = tx.isSettled
            ? 'Settled'
            : (tx.isDebt ? AppStrings.youOwe : AppStrings.owedToYou);

        return InkWell(
          onTap: () => _navigate(context, '/transactions/detail/${tx.id}'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      DateFormatter.formatShort(tx.date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: secondaryColor),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 2,
                    child: Text(
                      friendName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: Row(
                      children: [
                        Icon(
                          TransactionCategoryUtils.iconFor(tx.category),
                          size: 14,
                          color: TransactionCategoryUtils.colorFor(
                            tx.category,
                            context,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            tx.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textPrimary(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          signed,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: fgColor,
                          ),
                        ),
                        Text(
                          statusText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: secondaryColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(
    String label,
    DirectionFilter value,
    DirectionFilter current,
  ) {
    final isSelected = value == current;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) {
        ref.read(transactionFilterProvider.notifier).setDirectionFilter(value);
      },
    );
  }
}

class _GroupedListEntry {
  final String? header;
  final Transaction? transaction;

  const _GroupedListEntry.header(this.header) : transaction = null;
  const _GroupedListEntry.item(this.transaction) : header = null;
}

class _ControlPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;

  const _ControlPill({
    required this.icon,
    required this.label,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final fgColor = isActive
        ? (AppColors.isDark(context)
              ? AppColors.primaryLight
              : AppColors.primaryDark)
        : AppColors.textPrimary(context);
    final bgColor = isActive
        ? AppColors.primary.withValues(alpha: 0.14)
        : AppColors.neutralSurface(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isActive ? AppColors.primary : AppColors.cardBorder(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fgColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fgColor,
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.arrow_drop_down_rounded, size: 18, color: fgColor),
          ],
        ),
      ),
    );
  }
}

class _ViewModeSwitcher extends StatelessWidget {
  final TransactionsViewMode mode;
  final ValueChanged<TransactionsViewMode> onChanged;

  const _ViewModeSwitcher({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.neutralSurface(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.cardBorder(context)),
      ),
      child: Row(
        children: [
          _segment(
            context,
            key: const Key('tx_view_mode_list'),
            label: 'List',
            icon: Icons.view_list_rounded,
            selected: mode == TransactionsViewMode.list,
            onTap: () => onChanged(TransactionsViewMode.list),
          ),
          _segment(
            context,
            key: const Key('tx_view_mode_grid'),
            label: 'Grid',
            icon: Icons.grid_view_rounded,
            selected: mode == TransactionsViewMode.grid,
            onTap: () => onChanged(TransactionsViewMode.grid),
          ),
          _segment(
            context,
            key: const Key('tx_view_mode_table'),
            label: 'Table',
            icon: Icons.table_rows_rounded,
            selected: mode == TransactionsViewMode.table,
            onTap: () => onChanged(TransactionsViewMode.table),
          ),
        ],
      ),
    );
  }

  Widget _segment(
    BuildContext context, {
    required Key key,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final bgColor = selected
        ? AppColors.cardSurface(context)
        : Colors.transparent;
    final fgColor = selected
        ? AppColors.textPrimary(context)
        : AppColors.textSecondary(context);

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: '$label view',
        child: Material(
          key: key,
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 16, color: fgColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: fgColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TotalsFooterBar extends StatelessWidget {
  final MultiCurrencyBalanceSummary summary;

  const _TotalsFooterBar({required this.summary});

  String _formatTotals({required bool isDebt}) {
    final entries = summary.entries;
    if (!summary.isMultiCurrency) {
      final single = entries.first;
      return MoneyFormatter.format(
        isDebt
            ? single.summary.owedByUserMinor
            : single.summary.owedToUserMinor,
        currencyCode: single.currencyCode,
        symbol: single.currencySymbol,
      );
    }

    final nonZero = entries
        .where(
          (e) =>
              (isDebt ? e.summary.owedByUserMinor : e.summary.owedToUserMinor) >
              0,
        )
        .toList();
    if (nonZero.isEmpty) {
      final first = entries.first;
      return MoneyFormatter.format(
        0,
        currencyCode: first.currencyCode,
        symbol: first.currencySymbol,
      );
    }
    return nonZero
        .map(
          (e) => MoneyFormatter.format(
            isDebt ? e.summary.owedByUserMinor : e.summary.owedToUserMinor,
            currencyCode: e.currencyCode,
            symbol: e.currencySymbol,
          ),
        )
        .join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final debtText = _formatTotals(isDebt: true);
    final creditText = _formatTotals(isDebt: false);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardSurface(context),
        border: Border(top: BorderSide(color: AppColors.cardBorder(context))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Total You Owe',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    debtText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.debtForeground(context),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 1,
              height: 30,
              color: AppColors.cardBorder(context),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Total Owed to You',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    creditText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.creditForeground(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
