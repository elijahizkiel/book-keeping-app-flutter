import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/core/widgets/activity_tile.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/balance_card.dart';
import 'package:bookkeeping_app/core/widgets/confirm_dialog.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/balance_summary.dart';
import 'package:bookkeeping_app/domain/entities/filter_criteria.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/features/transactions/widgets/transaction_category_utils.dart';

class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key});

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  DateRangeFilter _dateRangeFilter = DateRangeFilter.allTime;

  void _navigate(BuildContext context, String location, {bool isTab = false}) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    if (isTab) {
      router.go(location);
    } else {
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

  Future<void> _openSettleUpSheet(BuildContext context) async {
    final friends = ref.read(friendsListProvider).value ?? const <Friend>[];
    final allTxs =
        ref.read(allTransactionsProvider).value ?? const <Transaction>[];
    final prefs = ref.read(preferencesStateProvider);

    final unsettledFriends =
        <({Friend friend, MultiCurrencyBalanceSummary summary})>[];
    for (final friend in friends) {
      final summary = MultiCurrencyBalanceSummary.fromTransactions(
        allTxs.where((tx) => tx.friendId == friend.id),
        defaultCurrencyCode: prefs.currencyCode,
        defaultCurrencySymbol: prefs.currencySymbol,
      );
      if (!summary.isAllZero) {
        unsettledFriends.add((friend: friend, summary: summary));
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Settle Up',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose a friend with an active balance to settle all pending transactions.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary(sheetContext),
                  ),
                ),
                const SizedBox(height: 16),
                if (friends.isEmpty)
                  EmptyStateView(
                    icon: Icons.people_outline_rounded,
                    title: 'No Friends Added',
                    message: 'Add a friend first to start tracking balances.',
                    actionLabel: 'Add Friend',
                    onAction: () {
                      Navigator.of(sheetContext).pop();
                      _navigate(context, '/friends/new');
                    },
                  )
                else if (unsettledFriends.isEmpty)
                  const EmptyStateView(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'All Settled Up',
                    message: 'You have no unsettled balances with any friend.',
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: unsettledFriends.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (itemContext, index) {
                        final entry = unsettledFriends[index];
                        final nonZeroEntries = entry.summary.entries
                            .where((e) => !e.summary.isZero)
                            .toList();
                        final primary = nonZeroEntries.first;
                        final net = primary.summary.netBalanceMinor;
                        final isDebt = net < 0;
                        final hasAnyDebt = nonZeroEntries.any(
                          (e) => e.summary.isNegative,
                        );
                        final fgColor = isDebt
                            ? AppColors.debtForeground(itemContext)
                            : AppColors.creditForeground(itemContext);
                        final directionLabel = nonZeroEntries
                            .map((currEntry) {
                              final cNet = currEntry.summary.netBalanceMinor;
                              final cIsDebt = cNet < 0;
                              final formatted = MoneyFormatter.format(
                                cNet.abs(),
                                currencyCode: currEntry.currencyCode,
                                symbol: currEntry.currencySymbol,
                              );
                              return cIsDebt
                                  ? '${AppStrings.youOwe} $formatted'
                                  : '${AppStrings.owedToYou} $formatted';
                            })
                            .join(' • ');

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          minVerticalPadding: 10,
                          leading: AvatarBadge(
                            initials: entry.friend.initials,
                            radius: 20,
                          ),
                          title: Text(
                            entry.friend.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary(itemContext),
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                directionLabel,
                                style: TextStyle(
                                  color: fgColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              if (hasAnyDebt &&
                                  entry.friend.bankAccounts.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: entry.friend.bankAccounts.map((
                                    account,
                                  ) {
                                    return ActionChip(
                                      avatar: const Icon(
                                        Icons.copy_rounded,
                                        size: 14,
                                      ),
                                      label: Text(
                                        '${account.bankName}: ${account.accountNumber}',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      onPressed: () async {
                                        await Clipboard.setData(
                                          ClipboardData(
                                            text: account.accountNumber,
                                          ),
                                        );
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Copied ${account.bankName} account number',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: () async {
                              final confirmed = await showConfirmDialog(
                                itemContext,
                                title: 'Settle All Balances?',
                                message:
                                    'Mark all pending transactions with ${entry.friend.name} ($directionLabel) as settled?',
                                confirmLabel: 'Settle All',
                                icon: Icons.check_circle_outline_rounded,
                              );
                              if (!confirmed) return;

                              try {
                                await ref
                                    .read(allTransactionsProvider.notifier)
                                    .settleAllForFriend(entry.friend.id);
                                if (sheetContext.mounted) {
                                  Navigator.of(sheetContext).pop();
                                }
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Settled all balances with ${entry.friend.name}',
                                      ),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Failed to settle balances: $e',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            child: const Text('Settle'),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final multiBalance = ref.watch(multiCurrencyBalanceSummaryProvider);
    final transactionsAsync = ref.watch(allTransactionsProvider);
    final friendsAsync = ref.watch(friendsListProvider);
    final prefs = ref.watch(preferencesStateProvider);
    final prefsNotifier = ref.read(preferencesStateProvider.notifier);

    final primaryEntry = multiBalance.primary;
    final extraEntries = multiBalance.entries.skip(1).toList();

    final extraNetLines = extraEntries
        .map(
          (e) =>
              '${e.currencyCode}: ${MoneyFormatter.format(e.summary.netBalanceMinor, currencyCode: e.currencyCode, symbol: e.currencySymbol, showSign: true)}',
        )
        .toList();
    final extraCreditLines = extraEntries
        .where((e) => e.summary.owedToUserMinor > 0)
        .map(
          (e) =>
              '${e.currencyCode}: ${MoneyFormatter.format(e.summary.owedToUserMinor, currencyCode: e.currencyCode, symbol: e.currencySymbol)}',
        )
        .toList();
    final extraDebtLines = extraEntries
        .where((e) => e.summary.owedByUserMinor > 0)
        .map(
          (e) =>
              '${e.currencyCode}: ${MoneyFormatter.format(e.summary.owedByUserMinor, currencyCode: e.currencyCode, symbol: e.currencySymbol)}',
        )
        .toList();

    final friendsById = friendsAsync.maybeWhen(
      data: (list) => {for (final f in list) f.id: f},
      orElse: () => <String, Friend>{},
    );

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leading: const Padding(
          padding: EdgeInsets.only(left: 12),
          child: ExcludeSemantics(
            child: Icon(
              Icons.account_balance_wallet_rounded,
              color: AppColors.primary,
              size: 26,
            ),
          ),
        ),
        title: const Text(
          'Financial Overview',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            key: const Key('dashboard_search_button'),
            icon: const Icon(Icons.search_rounded),
            tooltip: 'Search Transactions',
            onPressed: () => _navigate(context, '/transactions', isTab: true),
          ),
          IconButton(
            key: const Key('dashboard_help_button'),
            icon: const Icon(Icons.help_outline_rounded),
            tooltip: 'Help & FAQs',
            onPressed: () => _navigate(context, '/help'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('dashboard_add_fab'),
        heroTag: 'dashboard_add_fab',
        onPressed: () => _navigate(context, '/transactions/new'),
        tooltip: 'Add Expense',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add_rounded),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
          children: [
            if (prefs.userName.trim().isNotEmpty) ...[
              Text(
                'Hello, ${prefs.userName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary(context),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Net Balance Hero Card (with independent hide/show toggle)
            BalanceCard.hero(
              amountMinor: primaryEntry.summary.netBalanceMinor,
              currencyCode: primaryEntry.currencyCode,
              currencySymbol: primaryEntry.currencySymbol,
              title: AppStrings.totalNetBalance,
              isAmountHidden: prefs.hideNetBalance,
              visibilityButtonKey: const Key('dashboard_toggle_net_visibility'),
              onToggleVisibility: () =>
                  prefsNotifier.toggleNetBalanceVisibility(),
              extraCurrencyLines: extraNetLines,
              onTap: () => _navigate(context, '/transactions', isTab: true),
            ),
            const SizedBox(height: 14),

            // Owed to you & You owe Breakdown Cards (each independently toggleable)
            Row(
              children: [
                Expanded(
                  child: BalanceCard.metric(
                    title: AppStrings.owedToYou,
                    amountMinor: primaryEntry.summary.owedToUserMinor,
                    isDebt: false,
                    currencyCode: primaryEntry.currencyCode,
                    currencySymbol: primaryEntry.currencySymbol,
                    isAmountHidden: prefs.hideCreditBalance,
                    visibilityButtonKey: const Key(
                      'dashboard_toggle_credit_visibility',
                    ),
                    onToggleVisibility: () =>
                        prefsNotifier.toggleCreditBalanceVisibility(),
                    extraCurrencyLines: extraCreditLines,
                    onTap: () =>
                        _navigate(context, '/transactions', isTab: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BalanceCard.metric(
                    title: AppStrings.youOwe,
                    amountMinor: primaryEntry.summary.owedByUserMinor,
                    isDebt: true,
                    currencyCode: primaryEntry.currencyCode,
                    currencySymbol: primaryEntry.currencySymbol,
                    isAmountHidden: prefs.hideDebtBalance,
                    visibilityButtonKey: const Key(
                      'dashboard_toggle_debt_visibility',
                    ),
                    onToggleVisibility: () =>
                        prefsNotifier.toggleDebtBalanceVisibility(),
                    extraCurrencyLines: extraDebtLines,
                    onTap: () =>
                        _navigate(context, '/transactions', isTab: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Horizontally Scrollable Quick Actions
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _QuickActionPill(
                    key: const Key('dashboard_add_expense_action'),
                    icon: Icons.add_rounded,
                    label: 'Add Expense',
                    isPrimary: true,
                    onTap: () => _navigate(context, '/transactions/new'),
                  ),
                  const SizedBox(width: 10),
                  _QuickActionPill(
                    key: const Key('dashboard_add_friend_action'),
                    icon: Icons.person_add_alt_1_rounded,
                    label: 'Add Friend',
                    onTap: () => _navigate(context, '/friends/new'),
                  ),
                  const SizedBox(width: 10),
                  _QuickActionPill(
                    key: const Key('dashboard_settle_up_action'),
                    icon: Icons.payments_outlined,
                    label: 'Settle Up',
                    onTap: () => _openSettleUpSheet(context),
                  ),
                  const SizedBox(width: 10),
                  _QuickActionPill(
                    key: const Key('dashboard_view_friends_action'),
                    icon: Icons.people_outline_rounded,
                    label: 'View Friends',
                    onTap: () => _navigate(context, '/friends', isTab: true),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // Recent Activity Header + Local Date Range Filter
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Recent Activity',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary(context),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: DropdownButton<DateRangeFilter>(
                    key: const Key('dashboard_date_filter_dropdown'),
                    value: _dateRangeFilter,
                    isExpanded: true,
                    underline: const SizedBox(),
                    borderRadius: BorderRadius.circular(12),
                    selectedItemBuilder: (context) => const [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('All Time'),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('This Month'),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Last 30 Days'),
                        ),
                      ),
                    ],
                    items: const [
                      DropdownMenuItem(
                        value: DateRangeFilter.allTime,
                        child: Text(
                          'All Time',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: DateRangeFilter.thisMonth,
                        child: Text(
                          'This Month',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: DateRangeFilter.last30Days,
                        child: Text(
                          'Last 30 Days',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _dateRangeFilter = val);
                      }
                    },
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      _navigate(context, '/transactions', isTab: true),
                  child: const Text('See All'),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Recent Activity List
            transactionsAsync.when(
              loading: () => const LoadingState(message: 'Loading activity...'),
              error: (e, _) => ErrorState(
                message: 'Could not load recent activity: $e',
                onRetry: () => ref.invalidate(allTransactionsProvider),
              ),
              data: (allTxs) {
                if (allTxs.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'No Transactions Yet',
                    message: 'Add your first transaction with a friend to get started.',
                    actionLabel: 'Add Expense',
                    onAction: () => _navigate(context, '/transactions/new'),
                  );
                }

                final localFilter = FilterCriteria(
                  dateRangeFilter: _dateRangeFilter,
                  sortOption: TransactionSortOption.newest,
                );
                final filteredTxs = localFilter.applySort(
                  allTxs.where((tx) => localFilter.matches(tx)),
                );

                if (filteredTxs.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.date_range_outlined,
                    title: 'No Activity in This Period',
                    message: 'No transactions matched the selected date range.',
                    actionLabel: 'Show All Time',
                    onAction: () => setState(
                      () => _dateRangeFilter = DateRangeFilter.allTime,
                    ),
                  );
                }

                final visibleCount = filteredTxs.length.clamp(0, 10);
                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visibleCount,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final tx = filteredTxs[index];
                    final friend = friendsById[tx.friendId];
                    final friendName = friend?.name ?? 'Unknown Friend';
                    final initials =
                        friend?.initials ??
                        (friendName.isNotEmpty ? friendName[0] : '?');
                    final activityTitle = tx.isSettled
                        ? 'Settled with $friendName'
                        : (tx.isDebt
                              ? 'You owe $friendName'
                              : '$friendName owes you');
                    final txCurrencyCode = tx.resolveCurrencyCode(
                      prefs.currencyCode,
                    );
                    final txCurrencySymbol = tx.resolveCurrencySymbol(
                      txCurrencyCode == prefs.currencyCode
                          ? prefs.currencySymbol
                          : AppStrings.currencyForCode(txCurrencyCode).symbol,
                    );

                    return ActivityTile(
                      title: activityTitle,
                      subtitle: tx.description,
                      initials: initials,
                      amountMinor: tx.amountMinor,
                      isDebt: tx.isDebt,
                      isSettled: tx.isSettled,
                      categoryIcon: TransactionCategoryUtils.iconFor(
                        tx.category,
                      ),
                      dateLabel: DateFormatter.formatRelative(
                        tx.date,
                        format: prefs.dateFormatPreference,
                      ),
                      currencyCode: txCurrencyCode,
                      currencySymbol: txCurrencySymbol,
                      useCompactPill: false,
                      onTap: () =>
                          _navigate(context, '/transactions/detail/${tx.id}'),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isPrimary;

  const _QuickActionPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.isPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isPrimary
        ? AppColors.primary
        : AppColors.cardSurface(context);
    final fgColor = isPrimary ? Colors.white : AppColors.textPrimary(context);
    final borderSide = isPrimary
        ? BorderSide.none
        : BorderSide(color: AppColors.cardBorder(context));

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: borderSide,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: fgColor),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: fgColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
