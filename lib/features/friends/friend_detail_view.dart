import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/core/widgets/activity_tile.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/bank_accounts_section.dart';
import 'package:bookkeeping_app/core/widgets/confirm_dialog.dart';
import 'package:bookkeeping_app/core/widgets/data_transfer_dialogs.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/balance_summary.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/features/transactions/widgets/transaction_category_utils.dart';

class FriendDetailView extends ConsumerStatefulWidget {
  final String friendId;

  const FriendDetailView({super.key, required this.friendId});

  @override
  ConsumerState<FriendDetailView> createState() => _FriendDetailViewState();
}

class _FriendDetailViewState extends ConsumerState<FriendDetailView> {
  bool _isMutating = false;

  void _navigate(BuildContext context, String location) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(location);
    }
  }

  void _goBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (router != null) {
      router.go('/friends');
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(friendsListProvider);
    ref.invalidate(allTransactionsProvider);
    await Future.wait([
      ref.read(friendsListProvider.future).catchError((_) => <Friend>[]),
      ref
          .read(allTransactionsProvider.future)
          .catchError((_) => <Transaction>[]),
    ]);
  }

  Future<void> _confirmAndSettleAll(
    Friend friend,
    MultiCurrencyBalanceSummary multiBalance,
  ) async {
    if (_isMutating) return;

    final hasAnyDebt = multiBalance.entries.any((e) => e.summary.isNegative);
    bool confirmed;

    if (hasAnyDebt && friend.bankAccounts.isNotEmpty) {
      confirmed =
          await showDialog<bool>(
            context: context,
            builder: (dialogContext) {
              return AlertDialog(
                icon: const Icon(
                  Icons.done_all_rounded,
                  color: AppColors.primary,
                  size: 30,
                ),
                title: const Text('Settle All Balances?'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mark all pending transactions with ${friend.name} as settled?',
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${friend.name}\'s Bank Accounts:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary(dialogContext),
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final account in friend.bankAccounts)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${account.bankName}: ${account.accountNumber}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip:
                                    'Copy ${account.bankName} account number',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: account.accountNumber),
                                  );
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Copied ${account.bankName} account number',
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text(AppStrings.cancel),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('Settle All'),
                  ),
                ],
              );
            },
          ) ??
          false;
    } else {
      confirmed = await showConfirmDialog(
        context,
        title: 'Settle All Balances?',
        message:
            'Mark all pending transactions with ${friend.name} as settled?',
        confirmLabel: 'Settle All',
        icon: Icons.done_all_rounded,
      );
    }

    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref
          .read(allTransactionsProvider.notifier)
          .settleAllForFriend(friend.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('All balances with ${friend.name} settled')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to settle balances: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _confirmAndDeleteFriend(Friend friend) async {
    if (_isMutating) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Friend?',
      message:
          'Are you sure you want to delete ${friend.name}? This will also permanently delete all associated transactions.',
      confirmLabel: AppStrings.delete,
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref.read(friendsListProvider.notifier).deleteFriend(friend.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('${friend.name} deleted')));
        _goBack(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to delete friend: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _openFriendExportSheet(Friend friend) async {
    await showFriendExportSheet(context, friend: friend);
  }

  Future<void> _openFriendImportDialog(Friend friend) async {
    final summary = await showImportDataDialog(context, targetFriend: friend);
    if (summary == null || !mounted) return;

    ref.invalidate(friendsListProvider);
    ref.invalidate(allTransactionsProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(formatImportSummaryMessage(summary))),
    );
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

  List<_HistoryEntry> _buildGroupedHistory(List<Transaction> txs) {
    final sorted = List<Transaction>.from(txs)
      ..sort((a, b) => b.date.compareTo(a.date));

    final entries = <_HistoryEntry>[];
    String? lastHeader;
    for (final tx in sorted) {
      final header = _groupHeaderLabel(tx.date);
      if (header != lastHeader) {
        entries.add(_HistoryEntry.header(header));
        lastHeader = header;
      }
      entries.add(_HistoryEntry.transaction(tx));
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(friendsListProvider);
    final transactionsAsync = ref.watch(allTransactionsProvider);
    final multiBalance = ref.watch(
      multiCurrencyFriendBalanceProvider(widget.friendId),
    );
    final prefs = ref.watch(preferencesStateProvider);

    final currentFriend = friendsAsync.maybeWhen(
      data: (friends) {
        for (final candidate in friends) {
          if (candidate.id == widget.friendId) return candidate;
        }
        return null;
      },
      orElse: () => null,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Friend Profile'),
        actions: [
          if (currentFriend != null)
            PopupMenuButton<String>(
              key: const Key('friend_detail_menu_button'),
              tooltip: 'Friend options',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) {
                if (action == 'edit') {
                  _navigate(context, '/friends/edit/${currentFriend.id}');
                } else if (action == 'export') {
                  _openFriendExportSheet(currentFriend);
                } else if (action == 'import') {
                  _openFriendImportDialog(currentFriend);
                } else if (action == 'delete') {
                  _confirmAndDeleteFriend(currentFriend);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 20),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Edit Friend',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  key: Key('friend_detail_export_menu_item'),
                  value: 'export',
                  child: Row(
                    children: [
                      Icon(Icons.file_upload_outlined, size: 20),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          AppStrings.exportFriendData,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  key: Key('friend_detail_import_menu_item'),
                  value: 'import',
                  child: Row(
                    children: [
                      Icon(Icons.file_download_outlined, size: 20),
                      SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          AppStrings.importFriendData,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: AppColors.debtForeground(context),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Delete Friend',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.debtForeground(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: friendsAsync.when(
          loading: () => const LoadingState(message: 'Loading profile...'),
          error: (err, _) => ErrorState(
            message: 'Could not load friend profile: $err',
            onRetry: () => ref.invalidate(friendsListProvider),
          ),
          data: (friends) {
            Friend? friend;
            for (final candidate in friends) {
              if (candidate.id == widget.friendId) {
                friend = candidate;
                break;
              }
            }

            if (friend == null) {
              return EmptyStateView(
                icon: Icons.person_off_outlined,
                title: 'Friend not found',
                message:
                    'This friend may have been deleted or the link is invalid.',
                actionLabel: AppStrings.goBack,
                onAction: () => _goBack(context),
              );
            }

            final resolvedFriend = friend;
            final primaryEntry = multiBalance.primary;
            final balance = primaryEntry.summary;
            final extraEntries = multiBalance.entries
                .skip(1)
                .where((e) => !e.summary.isZero)
                .toList();

            final cardBg = multiBalance.isAllZero
                ? AppColors.neutralSurface(context)
                : (balance.isNegative
                      ? AppColors.debtSurface(context)
                      : AppColors.creditSurface(context));
            final cardFg = multiBalance.isAllZero
                ? AppColors.textSecondary(context)
                : (balance.isNegative
                      ? AppColors.debtForeground(context)
                      : AppColors.creditForeground(context));
            final balanceLabel = balance.isZero
                ? 'All Settled Up'
                : (balance.isNegative
                      ? 'You owe ${resolvedFriend.name}'
                      : '${resolvedFriend.name} owes you');

            final email = resolvedFriend.email?.trim();
            final phone = resolvedFriend.phone?.trim();

            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                children: [
                  // Friend Header Profile
                  Center(
                    child: Column(
                      children: [
                        AvatarBadge(
                          initials: resolvedFriend.initials,
                          imageUrl: resolvedFriend.avatarUrl,
                          radius: 36,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          resolvedFriend.name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        if (email != null && email.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.email_outlined,
                                size: 15,
                                color: AppColors.textSecondary(context),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  email,
                                  style: TextStyle(
                                    color: AppColors.textSecondary(context),
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (phone != null && phone.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.phone_outlined,
                                size: 15,
                                color: AppColors.textSecondary(context),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  phone,
                                  style: TextStyle(
                                    color: AppColors.textSecondary(context),
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),

                        // Per-Friend Net Balance Card (theme-aware & multi-currency)
                        SizedBox(
                          width: double.infinity,
                          child: AppCard(
                            key: const Key('friend_detail_balance_card'),
                            backgroundColor: cardBg,
                            borderSide: BorderSide(
                              color: cardFg.withValues(alpha: 0.25),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
                            semanticLabel:
                                '$balanceLabel ${MoneyFormatter.format(balance.netBalanceMinor.abs(), currencyCode: primaryEntry.currencyCode, symbol: primaryEntry.currencySymbol)}',
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      balance.isZero
                                          ? Icons.check_circle_outline_rounded
                                          : (balance.isNegative
                                                ? Icons.arrow_downward_rounded
                                                : Icons.arrow_upward_rounded),
                                      size: 16,
                                      color: cardFg,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        balanceLabel,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: cardFg,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    MoneyFormatter.format(
                                      balance.netBalanceMinor.abs(),
                                      currencyCode: primaryEntry.currencyCode,
                                      symbol: primaryEntry.currencySymbol,
                                    ),
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: cardFg,
                                    ),
                                  ),
                                ),
                                if (extraEntries.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    alignment: WrapAlignment.center,
                                    children: extraEntries.map((currEntry) {
                                      final cNet =
                                          currEntry.summary.netBalanceMinor;
                                      final cIsDebt = cNet < 0;
                                      final formatted = MoneyFormatter.format(
                                        cNet.abs(),
                                        currencyCode: currEntry.currencyCode,
                                        symbol: currEntry.currencySymbol,
                                      );
                                      final label = cIsDebt
                                          ? '${AppStrings.youOwe} $formatted'
                                          : '${AppStrings.owedToYou} $formatted';
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cardFg.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Text(
                                          label,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: cardFg,
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (resolvedFriend.bankAccounts.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    BankAccountsCard(
                      accounts: resolvedFriend.bankAccounts,
                      title: 'Bank Accounts',
                      subtitle:
                          'Use these account numbers when settling amounts you owe ${resolvedFriend.name}.',
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          key: const Key('friend_detail_add_expense_button'),
                          label: 'Add Expense',
                          icon: Icons.add_rounded,
                          onPressed: _isMutating
                              ? null
                              : () => _navigate(
                                  context,
                                  '/transactions/new?friendId=${resolvedFriend.id}',
                                ),
                        ),
                      ),
                      if (!multiBalance.isAllZero) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: AppButton(
                            key: const Key('friend_detail_settle_all_button'),
                            label: 'Settle All',
                            variant: AppButtonVariant.secondary,
                            icon: Icons.done_all_rounded,
                            isLoading: _isMutating,
                            onPressed: () => _confirmAndSettleAll(
                              resolvedFriend,
                              multiBalance,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          key: const Key('friend_detail_export_button'),
                          label: 'Export',
                          icon: Icons.file_upload_outlined,
                          variant: AppButtonVariant.outline,
                          onPressed: _isMutating
                              ? null
                              : () => _openFriendExportSheet(resolvedFriend),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppButton(
                          key: const Key('friend_detail_import_button'),
                          label: 'Import',
                          icon: Icons.file_download_outlined,
                          variant: AppButtonVariant.outline,
                          onPressed: _isMutating
                              ? null
                              : () => _openFriendImportDialog(resolvedFriend),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // Transaction History Ledger (from unfiltered allTransactionsProvider)
                  Text(
                    'Transaction History',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 10),

                  transactionsAsync.when(
                    loading: () =>
                        const LoadingState(message: 'Loading transactions...'),
                    error: (err, _) => ErrorState(
                      message: 'Could not load transactions: $err',
                      onRetry: () => ref.invalidate(allTransactionsProvider),
                    ),
                    data: (allTxs) {
                      final friendTxs = allTxs
                          .where((t) => t.friendId == widget.friendId)
                          .toList();

                      if (friendTxs.isEmpty) {
                        return const EmptyStateView(
                          icon: Icons.receipt_long_outlined,
                          title: 'No Shared Transactions',
                          message:
                              'No transactions logged with this friend yet.',
                        );
                      }

                      final historyEntries = _buildGroupedHistory(friendTxs);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: historyEntries.map((entry) {
                          if (entry.header != null) {
                            return Semantics(
                              header: true,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: 10,
                                  bottom: 8,
                                  left: 2,
                                ),
                                child: Text(
                                  entry.header!,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                    color: AppColors.textSecondary(context),
                                  ),
                                ),
                              ),
                            );
                          }

                          final tx = entry.transaction!;
                          final txCurrencyCode = tx.resolveCurrencyCode(
                            prefs.currencyCode,
                          );
                          final txCurrencySymbol = tx.resolveCurrencySymbol(
                            txCurrencyCode == prefs.currencyCode
                                ? prefs.currencySymbol
                                : AppStrings.currencyForCode(txCurrencyCode)
                                      .symbol,
                          );

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: ActivityTile(
                              title: tx.description,
                              subtitle: tx.category,
                              initials: resolvedFriend.initials,
                              amountMinor: tx.amountMinor,
                              isDebt: tx.isDebt,
                              isSettled: tx.isSettled,
                              categoryIcon: TransactionCategoryUtils.iconFor(
                                tx.category,
                              ),
                              dateLabel: DateFormatter.formatFull(
                                tx.date,
                                format: prefs.dateFormatPreference,
                              ),
                              currencyCode: txCurrencyCode,
                              currencySymbol: txCurrencySymbol,
                              onTap: () => _navigate(
                                context,
                                '/transactions/detail/${tx.id}',
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HistoryEntry {
  final String? header;
  final Transaction? transaction;

  const _HistoryEntry.header(this.header) : transaction = null;
  const _HistoryEntry.transaction(this.transaction) : header = null;
}
