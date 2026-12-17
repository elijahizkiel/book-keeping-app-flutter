import 'package:flutter/material.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';

enum BalanceCardVariant { hero, metric }

class BalanceCard extends StatelessWidget {
  final BalanceCardVariant variant;
  final int amountMinor;
  final String currencyCode;
  final String currencySymbol;
  final String title;
  final String? subtitle;
  final bool isDebt;
  final VoidCallback? onTap;

  const BalanceCard.hero({
    super.key,
    required this.amountMinor,
    this.currencyCode = 'USD',
    this.currencySymbol = '\$',
    this.title = AppStrings.totalNetBalance,
    this.subtitle,
    this.onTap,
  }) : variant = BalanceCardVariant.hero,
       isDebt = amountMinor < 0;

  const BalanceCard.metric({
    super.key,
    required this.amountMinor,
    required this.isDebt,
    required this.title,
    this.currencyCode = 'USD',
    this.currencySymbol = '\$',
    this.subtitle,
    this.onTap,
  }) : variant = BalanceCardVariant.metric;

  @override
  Widget build(BuildContext context) {
    if (variant == BalanceCardVariant.hero) {
      return _buildHero(context);
    }
    return _buildMetric(context);
  }

  Widget _buildHero(BuildContext context) {
    final isNegative = amountMinor < 0;
    final isPositive = amountMinor > 0;
    final formatted = MoneyFormatter.format(
      amountMinor,
      currencyCode: currencyCode,
      symbol: currencySymbol,
      showSign: true,
    );

    final statusLabel = isNegative
        ? 'You Owe Net'
        : (isPositive ? 'You Are Owed Net' : AppStrings.settledUp);
    final helperSentence =
        subtitle ??
        (isNegative
            ? 'You owe more than you are owed.'
            : (isPositive
                  ? 'You are in a positive balance.'
                  : 'You are all settled up.'));

    final bgColor = isNegative ? AppColors.debt : AppColors.primary;

    return AppCard(
      onTap: onTap,
      backgroundColor: bgColor,
      borderSide: BorderSide.none,
      padding: const EdgeInsets.all(20),
      semanticLabel: '$title, $statusLabel, $formatted. $helperSentence',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isNegative
                          ? Icons.trending_down_rounded
                          : (isPositive
                                ? Icons.trending_up_rounded
                                : Icons.check_circle_outline_rounded),
                      size: 18,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatted,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            helperSentence,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetric(BuildContext context) {
    final formatted = MoneyFormatter.format(
      amountMinor,
      currencyCode: currencyCode,
      symbol: currencySymbol,
    );
    final fgColor = isDebt
        ? AppColors.debtForeground(context)
        : AppColors.creditForeground(context);
    final bgColor = isDebt
        ? AppColors.debtSurface(context)
        : AppColors.creditSurface(context);

    return AppCard(
      onTap: onTap,
      backgroundColor: bgColor,
      borderSide: BorderSide(color: fgColor.withValues(alpha: 0.2), width: 1),
      padding: const EdgeInsets.all(16),
      semanticLabel: '$title: $formatted',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isDebt ? Icons.arrow_downward : Icons.arrow_upward,
                size: 16,
                color: fgColor,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fgColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatted,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: fgColor,
              ),
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary(context),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
