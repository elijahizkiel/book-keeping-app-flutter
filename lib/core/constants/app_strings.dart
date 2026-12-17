class FaqEntry {
  final String category;
  final String question;
  final String answer;

  const FaqEntry({
    required this.category,
    required this.question,
    required this.answer,
  });
}

class CurrencyOption {
  final String code;
  final String symbol;
  final String label;

  const CurrencyOption({
    required this.code,
    required this.symbol,
    required this.label,
  });
}

class AppStrings {
  AppStrings._();

  static const String appName = 'BookKeeping';
  static const String appTagline = 'Track debts & split expenses easily';
  static const String appVersion = '1.0.0';

  // Navigation
  static const String navHome = 'Home';
  static const String navTransactions = 'Transactions';
  static const String navFriends = 'Friends';
  static const String navSettings = 'Settings';

  // Balance & Direction Semantics
  static const String youOwe = 'You owe';
  static const String owedToYou = 'Owed to you';
  static const String settledUp = 'Settled Up';
  static const String totalNetBalance = 'Total Net Balance';

  // Common Actions
  static const String save = 'Save';
  static const String cancel = 'Cancel';
  static const String delete = 'Delete';
  static const String edit = 'Edit';
  static const String confirm = 'Confirm';
  static const String goBack = 'Go Back';

  // Export & Reset Feedback
  static const String exportSuccess = 'Data exported successfully!';
  static const String exportFailure = 'Export failed. Please try again.';
  static const String resetSuccess = 'All data has been reset';
  static const String exportFolderName = 'Book-keep';
  static const String openFileAction = 'Open';
  static const String openFirstFileAction = 'Open First';
  static const String showInFolderAction = 'Show in Folder';
  static const String openFileNotFound = 'Exported file not found';
  static const String openFileUnsupported =
      'Opening local files or folders is not supported on this platform';
  static const String openFileWebUnsupported =
      'Opening local folders is not supported in the browser; check your browser downloads.';

  // Multi-Format Export & Import
  static const String exportPerIndividualCsvTitle =
      'Export Per-Individual CSVs';
  static const String exportPerIndividualCsvSubtitle =
      'Separate CSV file per friend with profile & ledger';
  static const String exportMarkdownTitle = 'Export Ledger (Markdown)';
  static const String exportMarkdownSubtitle =
      'Tabulated Markdown tables to copy or save';
  static const String importDataTitle = 'Import Data (JSON / Markdown / CSV)';
  static const String importDataSubtitle =
      'Merge friends & transactions without overwriting existing data';
  static const String exportFriendData = 'Export Friend Data';
  static const String importFriendData = 'Import Friend Data';
  static const String noDataToExport = 'No data available to export';
  static const String importFailure = 'Import failed. Please check your input.';

  // Supported Currencies
  static const List<CurrencyOption> supportedCurrencies = [
    CurrencyOption(code: 'USD', symbol: '\$', label: 'USD (\$)'),
    CurrencyOption(code: 'EUR', symbol: '€', label: 'EUR (€)'),
    CurrencyOption(code: 'GBP', symbol: '£', label: 'GBP (£)'),
    CurrencyOption(code: 'ETB', symbol: 'Br', label: 'ETB (Br)'),
  ];

  static CurrencyOption currencyForCode(String code, {String? fallbackSymbol}) {
    final normalized = code.trim().toUpperCase();
    for (final option in supportedCurrencies) {
      if (option.code == normalized) return option;
    }
    return CurrencyOption(
      code: normalized.isEmpty ? 'USD' : normalized,
      symbol: (fallbackSymbol != null && fallbackSymbol.trim().isNotEmpty)
          ? fallbackSymbol.trim()
          : (normalized == 'USD' ? '\$' : normalized),
      label: normalized.isEmpty ? 'USD (\$)' : normalized,
    );
  }

  // Supported Languages (localization-ready)
  static const Map<String, String> supportedLanguages = {'en': 'English'};

  // FAQs (grouped by category, preserving core onboarding/help wording)
  static const List<FaqEntry> faqs = [
    FaqEntry(
      category: 'Getting Started',
      question: 'How does debt & credit balance tracking work?',
      answer: 'When you pay for a friend, select "Owed to me (+)" (Credit). When a friend pays for you, select "I owe (-)" (Debt). The net balance shows whether you are owed money overall or owe money.',
    ),
    FaqEntry(
      category: 'Transactions & Settlements',
      question: 'How do I settle a balance with a friend?',
      answer: 'You can settle individual transactions by opening the transaction and tapping "Mark as Settled". Or open the friend\'s profile and tap "Settle All" to clear the entire running balance.',
    ),
    FaqEntry(
      category: 'Transactions & Settlements',
      question: 'Can I mark a settled transaction as active again?',
      answer: 'Yes. Open the settled transaction detail screen and tap "Mark as Active" to return it to pending status and recalculate balances.',
    ),
    FaqEntry(
      category: 'Privacy & Offline Storage',
      question: 'Is my financial data stored online?',
      answer: 'No. BookKeeping is strictly offline-first. All your records, transactions, and friend balances are stored locally and privately on your device.',
    ),
    FaqEntry(
      category: 'Settings & Export',
      question: 'How do I change currency symbol?',
      answer: 'Go to Settings > Currency and choose between USD (\$), EUR (€), GBP (£), or ETB (Br) as your default currency, or select a specific currency when adding a transaction.',
    ),
    FaqEntry(
      category: 'Settings & Export',
      question: 'How can I back up or export my transactions?',
      answer: 'You can export transactions as a CSV spreadsheet from the Transactions screen or Settings, or export a complete JSON backup from Settings > Export Data.',
    ),
  ];
}
