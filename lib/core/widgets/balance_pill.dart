import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';

class BalancePill extends StatelessWidget {
  final int amountMinor;
  final bool isDebt;
  final bool isSettled;
  final String? currencyCode;
  final String? currencySymbol;

  const BalancePill({
    super.key,
    required this.amountMinor,
    required this.isDebt,
    this.isSettled = false,
    this.currencyCode,
    this.currencySymbol,
  });

  @override
  Widget build(BuildContext context) {
    if (isSettled) {
      return _buildSettledPill(context);
    }

    if (currencyCode == null || currencySymbol == null) {
      try {
        final container = ProviderScope.containerOf(context, listen: false);
        container.read(preferencesStateProvider);
        return Consumer(
          builder: (context, ref, _) {
            final prefs = ref.watch(preferencesStateProvider);
            return _buildActivePill(
              context,
              currencyCode: currencyCode ?? prefs.currencyCode,
              currencySymbol: currencySymbol ?? prefs.currencySymbol,
            );
          },
        );
      } catch (_) {
        // Standalone usage outside ProviderScope or without repository override.
      }
    }

    return _buildActivePill(
      context,
      currencyCode: currencyCode ?? 'USD',
      currencySymbol: currencySymbol ?? '\$',
    );
  }

  Widget _buildSettledPill(BuildContext context) {
    final bgColor = AppColors.neutralSurface(context);
    final fgColor = AppColors.textSecondary(context);

    return Semantics(
      label: 'Settled',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          'Settled',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: fgColor,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildActivePill(
    BuildContext context, {
    required String currencyCode,
    required String currencySymbol,
  }) {
    final color = isDebt
        ? AppColors.debtForeground(context)
        : AppColors.creditForeground(context);
    final bgColor = isDebt
        ? AppColors.debtSurface(context)
        : AppColors.creditSurface(context);
    final prefix = isDebt
        ? '${AppStrings.youOwe} '
        : '${AppStrings.owedToYou} ';
    final formattedAmount = MoneyFormatter.format(
      amountMinor,
      currencyCode: currencyCode,
      symbol: currencySymbol,
    );
    final fullText = '$prefix$formattedAmount';

    return Semantics(
      label: fullText,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isDebt ? Icons.arrow_downward : Icons.arrow_upward,
              size: 13,
              color: color,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                fullText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
