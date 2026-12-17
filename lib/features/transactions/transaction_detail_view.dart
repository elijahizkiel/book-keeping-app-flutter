import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/bank_accounts_section.dart';
import 'package:bookkeeping_app/core/widgets/confirm_dialog.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/features/transactions/widgets/transaction_category_utils.dart';

class TransactionDetailView extends ConsumerStatefulWidget {
  final String transactionId;

  const TransactionDetailView({super.key, required this.transactionId});

  @override
  ConsumerState<TransactionDetailView> createState() =>
      _TransactionDetailViewState();
}

class _TransactionDetailViewState extends ConsumerState<TransactionDetailView> {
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
      router.go('/transactions');
    }
  }

  Future<void> _toggleSettled(Transaction tx) async {
    if (_isMutating) return;
    setState(() => _isMutating = true);
    try {
      final notifier = ref.read(allTransactionsProvider.notifier);
      if (tx.isSettled) {
        await notifier.unsettleTransaction(tx.id);
      } else {
        await notifier.settleTransaction(tx.id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tx.isSettled
                  ? 'Transaction marked as active'
                  : 'Transaction marked as settled',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to update status: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _deleteTransaction(Transaction tx) async {
    if (_isMutating) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete Transaction',
      message:
          'Are you sure you want to delete "${tx.description}"? This action cannot be undone.',
      confirmLabel: AppStrings.delete,
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isMutating = true);
    try {
      await ref.read(allTransactionsProvider.notifier).deleteTransaction(tx.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Transaction deleted')));
        _goBack(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete transaction: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final transactionsAsync = ref.watch(allTransactionsProvider);
    final friendsAsync = ref.watch(friendsListProvider);
    final prefs = ref.watch(preferencesStateProvider);

    final currentTx = transactionsAsync.maybeWhen(
      data: (txs) {
        for (final tx in txs) {
          if (tx.id == widget.transactionId) return tx;
        }
        return null;
      },
      orElse: () => null,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaction Details'),
        actions: [
          if (currentTx != null)
            IconButton(
              key: const Key('tx_detail_edit_icon'),
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit Transaction',
              onPressed: () =>
                  _navigate(context, '/transactions/edit/${currentTx.id}'),
            ),
        ],
      ),
      body: SafeArea(
        child: transactionsAsync.when(
          loading: () => const LoadingState(message: 'Loading transaction...'),
          error: (err, _) => ErrorState(
            message: 'Could not load transaction details: $err',
            onRetry: () => ref.invalidate(allTransactionsProvider),
          ),
          data: (txs) {
            Transaction? tx;
            for (final candidate in txs) {
              if (candidate.id == widget.transactionId) {
                tx = candidate;
                break;
              }
            }

            if (tx == null) {
              return EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: 'Transaction not found',
                message: 'This transaction may have been deleted or the link is invalid.',
                actionLabel: AppStrings.goBack,
                onAction: () => _goBack(context),
              );
            }

            final resolvedTx = tx;
            Friend? friend;
            final friendsList = friendsAsync.value;
            if (friendsList != null) {
              for (final candidate in friendsList) {
                if (candidate.id == resolvedTx.friendId) {
                  friend = candidate;
                  break;
                }
              }
            }

            final friendName = friend?.name ?? 'Unknown Friend';
            final initials =
                friend?.initials ??
                (friendName.isNotEmpty ? friendName[0] : '?');
            final statusColor = resolvedTx.isSettled
                ? AppColors.textSecondary(context)
                : (resolvedTx.isDebt
                      ? AppColors.debtForeground(context)
                      : AppColors.creditForeground(context));
            final statusBg = resolvedTx.isSettled
                ? AppColors.neutralSurface(context)
                : (resolvedTx.isDebt
                      ? AppColors.debtSurface(context)
                      : AppColors.creditSurface(context));
            final statusText = resolvedTx.isSettled
                ? 'Settled'
                : (resolvedTx.isDebt
                      ? 'You owe $friendName'
                      : '$friendName owes you');

            final txCurrencyCode = resolvedTx.resolveCurrencyCode(
              prefs.currencyCode,
            );
            final txCurrencySymbol = resolvedTx.resolveCurrencySymbol(
              txCurrencyCode == prefs.currencyCode
                  ? prefs.currencySymbol
                  : AppStrings.currencyForCode(txCurrencyCode).symbol,
            );

            final formattedAmount = MoneyFormatter.format(
              resolvedTx.amountMinor,
              currencyCode: txCurrencyCode,
              symbol: txCurrencySymbol,
            );

            final showSettlementAccounts =
                resolvedTx.isDebt &&
                !resolvedTx.isSettled &&
                (friend?.bankAccounts.isNotEmpty ?? false);

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Amount Hero Card
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Column(
                      children: [
                        AvatarBadge(initials: initials, radius: 26),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formattedAmount,
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              color: statusColor,
                              decoration: resolvedTx.isSettled
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                resolvedTx.isSettled
                                    ? Icons.check_circle_outline_rounded
                                    : (resolvedTx.isDebt
                                          ? Icons.arrow_downward_rounded
                                          : Icons.arrow_upward_rounded),
                                size: 16,
                                color: statusColor,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  statusText,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Details Card
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        _DetailRow(
                          key: const Key('tx_detail_friend_row'),
                          icon: Icons.person_outline_rounded,
                          label: 'Friend',
                          value: friendName,
                          onTap: () => _navigate(
                            context,
                            '/friends/detail/${resolvedTx.friendId}',
                          ),
                        ),
                        const Divider(),
                        _DetailRow(
                          icon: Icons.description_outlined,
                          label: 'Description',
                          value: resolvedTx.description,
                        ),
                        const Divider(),
                        _DetailRow(
                          icon: TransactionCategoryUtils.iconFor(
                            resolvedTx.category,
                          ),
                          iconColor: TransactionCategoryUtils.colorFor(
                            resolvedTx.category,
                            context,
                          ),
                          label: 'Category',
                          value: resolvedTx.category,
                        ),
                        const Divider(),
                        _DetailRow(
                          icon: Icons.currency_exchange_rounded,
                          label: 'Currency',
                          value: '$txCurrencyCode ($txCurrencySymbol)',
                        ),
                        const Divider(),
                        _DetailRow(
                          icon: Icons.calendar_today_outlined,
                          label: 'Date & Time',
                          value: DateFormatter.formatDateTime(
                            resolvedTx.date,
                            format: prefs.dateFormatPreference,
                          ),
                        ),
                        if (resolvedTx.notes != null &&
                            resolvedTx.notes!.trim().isNotEmpty) ...[
                          const Divider(),
                          _DetailRow(
                            icon: Icons.sticky_note_2_outlined,
                            label: 'Notes',
                            value: resolvedTx.notes!,
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (showSettlementAccounts) ...[
                    const SizedBox(height: 12),
                    BankAccountsCard(
                      accounts: friend!.bankAccounts,
                      title: 'Pay $friendName to Settle',
                      subtitle: 'Copy a bank account number below to settle what you owe.',
                    ),
                  ],

                  const SizedBox(height: 14),

                  // Action Buttons
                  if (!resolvedTx.isSettled)
                    AppButton(
                      key: const Key('tx_detail_settle_button'),
                      label: 'Mark as Settled',
                      icon: Icons.check_circle_outline_rounded,
                      isLoading: _isMutating,
                      onPressed: () => _toggleSettled(resolvedTx),
                    )
                  else
                    AppButton(
                      key: const Key('tx_detail_unsettle_button'),
                      label: 'Mark as Active',
                      icon: Icons.undo_rounded,
                      variant: AppButtonVariant.secondary,
                      isLoading: _isMutating,
                      onPressed: () => _toggleSettled(resolvedTx),
                    ),
                  const SizedBox(height: 12),
                  AppButton(
                    key: const Key('tx_detail_edit_button'),
                    label: 'Edit Transaction',
                    icon: Icons.edit_outlined,
                    variant: AppButtonVariant.outline,
                    onPressed: _isMutating
                        ? null
                        : () => _navigate(
                            context,
                            '/transactions/edit/${resolvedTx.id}',
                          ),
                  ),
                  const SizedBox(height: 12),
                  AppButton(
                    key: const Key('tx_detail_delete_button'),
                    label: 'Delete Transaction',
                    icon: Icons.delete_outline_rounded,
                    variant: AppButtonVariant.danger,
                    isLoading: _isMutating,
                    onPressed: () => _deleteTransaction(resolvedTx),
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

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _DetailRow({
    super.key,
    required this.icon,
    this.iconColor,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveIconColor =
        iconColor ??
        (AppColors.isDark(context)
            ? AppColors.primaryLight
            : AppColors.primaryDark);

    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: effectiveIconColor.withValues(
                  alpha: AppColors.isDark(context) ? 0.2 : 0.12,
                ),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 18, color: effectiveIconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary(context),
              ),
          ],
        ),
      ),
    );

    if (onTap == null) return content;

    return Semantics(
      button: true,
      label: '$label: $value',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: content,
      ),
    );
  }
}
