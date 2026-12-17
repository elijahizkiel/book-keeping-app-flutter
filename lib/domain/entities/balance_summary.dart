import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';

class BalanceSummary {
  /// Total amount other people owe you (credit, positive)
  final int owedToUserMinor;

  /// Total amount you owe other people (debt, positive representation of debt sum)
  final int owedByUserMinor;

  const BalanceSummary({
    required this.owedToUserMinor,
    required this.owedByUserMinor,
  });

  static const BalanceSummary zero = BalanceSummary(
    owedToUserMinor: 0,
    owedByUserMinor: 0,
  );

  /// Net balance in cents.
  /// Positive: user is owed money overall.
  /// Negative: user owes money overall.
  int get netBalanceMinor => owedToUserMinor - owedByUserMinor;

  bool get isPositive => netBalanceMinor > 0;
  bool get isNegative => netBalanceMinor < 0;
  bool get isZero => netBalanceMinor == 0;

  /// Aggregate balance summary strictly from a list of transactions.
  /// Only pending transactions contribute to current balance.
  factory BalanceSummary.fromTransactions(Iterable<Transaction> transactions) {
    int owedToUser = 0;
    int owedByUser = 0;

    for (final tx in transactions) {
      if (tx.isSettled) continue;
      if (tx.direction == TransactionDirection.owedToUser) {
        owedToUser += tx.amountMinor;
      } else {
        owedByUser += tx.amountMinor;
      }
    }

    return BalanceSummary(
      owedToUserMinor: owedToUser,
      owedByUserMinor: owedByUser,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BalanceSummary &&
          runtimeType == other.runtimeType &&
          owedToUserMinor == other.owedToUserMinor &&
          owedByUserMinor == other.owedByUserMinor;

  @override
  int get hashCode => owedToUserMinor.hashCode ^ owedByUserMinor.hashCode;
}

class CurrencyBalanceEntry {
  final String currencyCode;
  final String currencySymbol;
  final BalanceSummary summary;

  const CurrencyBalanceEntry({
    required this.currencyCode,
    required this.currencySymbol,
    required this.summary,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencyBalanceEntry &&
          runtimeType == other.runtimeType &&
          currencyCode == other.currencyCode &&
          currencySymbol == other.currencySymbol &&
          summary == other.summary;

  @override
  int get hashCode =>
      currencyCode.hashCode ^ currencySymbol.hashCode ^ summary.hashCode;
}

class MultiCurrencyBalanceSummary {
  final List<CurrencyBalanceEntry> entries;

  const MultiCurrencyBalanceSummary({required this.entries});

  bool get isMultiCurrency => entries.length > 1;
  bool get isEmpty => entries.isEmpty;
  bool get isAllZero => entries.every((e) => e.summary.isZero);
  CurrencyBalanceEntry get primary => entries.first;

  factory MultiCurrencyBalanceSummary.fromTransactions(
    Iterable<Transaction> transactions, {
    required String defaultCurrencyCode,
    required String defaultCurrencySymbol,
  }) {
    final grouped = <String, List<Transaction>>{};
    final symbols = <String, String>{};

    for (final tx in transactions) {
      if (tx.isSettled) continue;
      final code = tx.resolveCurrencyCode(defaultCurrencyCode);
      final resolvedSymbol = tx.currencySymbol?.trim();
      symbols[code] = (resolvedSymbol != null && resolvedSymbol.isNotEmpty)
          ? resolvedSymbol
          : (code == defaultCurrencyCode
                ? defaultCurrencySymbol
                : AppStrings.currencyForCode(code).symbol);
      grouped.putIfAbsent(code, () => <Transaction>[]).add(tx);
    }

    if (grouped.isEmpty) {
      return MultiCurrencyBalanceSummary(
        entries: [
          CurrencyBalanceEntry(
            currencyCode: defaultCurrencyCode,
            currencySymbol: defaultCurrencySymbol,
            summary: BalanceSummary.zero,
          ),
        ],
      );
    }

    final orderedCodes = grouped.keys.toList()
      ..sort((a, b) {
        if (a == defaultCurrencyCode) return -1;
        if (b == defaultCurrencyCode) return 1;
        return a.compareTo(b);
      });

    return MultiCurrencyBalanceSummary(
      entries: [
        for (final code in orderedCodes)
          CurrencyBalanceEntry(
            currencyCode: code,
            currencySymbol: symbols[code] ?? defaultCurrencySymbol,
            summary: BalanceSummary.fromTransactions(grouped[code]!),
          ),
      ],
    );
  }
}
