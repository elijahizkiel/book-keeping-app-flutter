import 'package:flutter/material.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/balance_pill.dart';

class ActivityTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String initials;
  final int amountMinor;
  final bool isDebt;
  final bool isSettled;
  final VoidCallback? onTap;
  final IconData? categoryIcon;
  final String? dateLabel;
  final String? currencyCode;
  final String? currencySymbol;
  final bool useCompactPill;

  const ActivityTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.initials,
    required this.amountMinor,
    required this.isDebt,
    this.isSettled = false,
    this.onTap,
    this.categoryIcon,
    this.dateLabel,
    this.currencyCode,
    this.currencySymbol,
    this.useCompactPill = true,
  });

  @override
  Widget build(BuildContext context) {
    final secondaryColor = AppColors.textSecondary(context);
    final semanticDirection = isSettled
        ? 'Settled'
        : (isDebt ? AppStrings.youOwe : AppStrings.owedToYou);
    final semanticAmount = MoneyFormatter.format(
      amountMinor,
      currencyCode: currencyCode ?? 'USD',
      symbol: currencySymbol ?? '\$',
    );
    final semanticDate = dateLabel != null ? ', $dateLabel' : '';

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      semanticLabel:
          '$title, $subtitle, $semanticDirection $semanticAmount$semanticDate',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AvatarBadge(initials: initials, radius: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (categoryIcon != null) ...[
                      Icon(categoryIcon, size: 15, color: secondaryColor),
                      const SizedBox(width: 5),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: AppColors.textPrimary(context),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: secondaryColor),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 136),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (useCompactPill)
                  BalancePill(
                    amountMinor: amountMinor,
                    isDebt: isDebt,
                    isSettled: isSettled,
                    currencyCode: currencyCode,
                    currencySymbol: currencySymbol,
                  )
                else
                  _buildCompactAmount(context),
                if (dateLabel != null && dateLabel!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    dateLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: secondaryColor),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactAmount(BuildContext context) {
    if (isSettled) {
      return Text(
        'Settled',
        style: TextStyle(
          color: AppColors.textSecondary(context),
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      );
    }

    final fgColor = isDebt
        ? AppColors.debtForeground(context)
        : AppColors.creditForeground(context);
    final signed = MoneyFormatter.format(
      isDebt ? -amountMinor : amountMinor,
      currencyCode: currencyCode ?? 'USD',
      symbol: currencySymbol ?? '\$',
      showSign: true,
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isDebt ? Icons.arrow_downward : Icons.arrow_upward,
          size: 14,
          color: fgColor,
        ),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            signed,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fgColor,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}
