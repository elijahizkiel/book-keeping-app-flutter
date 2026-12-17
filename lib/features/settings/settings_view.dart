import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/confirm_dialog.dart';
import 'package:bookkeeping_app/core/widgets/data_transfer_dialogs.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  bool _isExporting = false;
  bool _isResetting = false;

  void _navigate(BuildContext context, String location) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(location);
    }
  }

  Future<void> _showEditNameDialog(UserPreferences prefs) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) =>
          _EditDisplayNameDialog(initialName: prefs.userName),
    );

    if (newName != null && mounted) {
      await ref.read(preferencesStateProvider.notifier).setUserName(newName);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Display name updated')));
      }
    }
  }

  Future<void> _exportCsv(UserPreferences prefs) async {
    if (_isExporting) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Export Transactions (CSV)?',
      message: 'All recorded transactions will be exported to a CSV spreadsheet. Do you want to proceed?',
      confirmLabel: 'Export',
      icon: Icons.table_chart_outlined,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isExporting = true);
    try {
      final txs =
          ref.read(allTransactionsProvider).value ??
          await ref.read(transactionsRepositoryProvider).getTransactions(null);
      final friends =
          ref.read(friendsListProvider).value ??
          await ref.read(friendsRepositoryProvider).getFriends();
      final friendNames = {for (final f in friends) f.id: f.name};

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

  Future<void> _exportFullJson(UserPreferences prefs) async {
    if (_isExporting) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Export Full Backup (JSON)?',
      message: 'All friends, transactions, and settings will be exported as a JSON backup file. Do you want to proceed?',
      confirmLabel: 'Export',
      icon: Icons.data_object_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isExporting = true);
    try {
      final List<Friend> friends =
          ref.read(friendsListProvider).value ??
          await ref.read(friendsRepositoryProvider).getFriends();
      final List<Transaction> txs =
          ref.read(allTransactionsProvider).value ??
          await ref.read(transactionsRepositoryProvider).getTransactions(null);

      final result = await ref
          .read(dataExportServiceProvider)
          .exportFullBackupJson(
            friends: friends,
            transactions: txs,
            preferences: prefs,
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
          mimeType: 'application/json',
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

  Future<void> _exportPerIndividualCsvs(UserPreferences prefs) async {
    if (_isExporting) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Export Per-Individual CSVs?',
      message: 'Each friend will be exported to a separate CSV file with their profile and transactions. Do you want to proceed?',
      confirmLabel: 'Export',
      icon: Icons.folder_copy_outlined,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isExporting = true);
    try {
      final List<Friend> friends =
          ref.read(friendsListProvider).value ??
          await ref.read(friendsRepositoryProvider).getFriends();
      final List<Transaction> txs =
          ref.read(allTransactionsProvider).value ??
          await ref.read(transactionsRepositoryProvider).getTransactions(null);

      final result = await ref
          .read(dataExportServiceProvider)
          .exportPerIndividualCsvs(
            friends: friends,
            transactions: txs,
            currencyCode: prefs.currencyCode,
            currencySymbol: prefs.currencySymbol,
          );
      if (mounted) {
        showExportCompletionSnackBar(
          context,
          message: result.message.trim().isNotEmpty
              ? result.message
              : (result.success
                    ? AppStrings.exportSuccess
                    : AppStrings.exportFailure),
          filePath: result.success && result.files.isNotEmpty
              ? result.files.first.filePath
              : null,
          mimeType: 'text/csv',
          fileCount: result.files.length,
          opener: ref.read(exportOpenerProvider),
        );
      }
    } on Failure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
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

  Future<void> _exportMarkdownPreview(UserPreferences prefs) async {
    if (_isExporting) return;

    setState(() => _isExporting = true);
    late final String markdown;
    late final List<Friend> friends;
    late final List<Transaction> txs;
    try {
      friends =
          ref.read(friendsListProvider).value ??
          await ref.read(friendsRepositoryProvider).getFriends();
      txs =
          ref.read(allTransactionsProvider).value ??
          await ref.read(transactionsRepositoryProvider).getTransactions(null);

      markdown = ref
          .read(dataExportServiceProvider)
          .generateTabulatedMarkdown(
            friends: friends,
            transactions: txs,
            currencyCode: prefs.currencyCode,
            currencySymbol: prefs.currencySymbol,
          );
    } on Failure catch (e) {
      if (mounted) {
        setState(() => _isExporting = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() => _isExporting = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(AppStrings.exportFailure)));
      }
      return;
    }

    if (!mounted) return;
    setState(() => _isExporting = false);

    await showExportPreviewDialog(
      context,
      title: AppStrings.exportMarkdownTitle,
      subtitle: 'Tabulated Markdown tables',
      content: markdown,
      saveButtonLabel: 'Save File (.md)',
      onSaveFile: () => ref
          .read(dataExportServiceProvider)
          .exportTabulatedMarkdown(
            friends: friends,
            transactions: txs,
            currencyCode: prefs.currencyCode,
            currencySymbol: prefs.currencySymbol,
          ),
    );
  }

  Future<void> _openImportDialog() async {
    final summary = await showImportDataDialog(context);
    if (summary == null || !mounted) return;

    ref.invalidate(friendsListProvider);
    ref.invalidate(allTransactionsProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(formatImportSummaryMessage(summary))),
    );
  }

  Future<void> _confirmAndResetAll() async {
    if (_isResetting) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Reset All Data?',
      message: 'This will clear all transactions, friends, and reset preferences. This action cannot be undone.',
      confirmLabel: 'Reset Everything',
      isDestructive: true,
      icon: Icons.delete_forever_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isResetting = true);
    try {
      await ref.read(preferencesStateProvider.notifier).resetAll();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(AppStrings.resetSuccess)));
      }
    } finally {
      if (mounted) {
        setState(() => _isResetting = false);
      }
    }
  }

  void _showAboutDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(
              alpha: AppColors.isDark(dialogContext) ? 0.2 : 0.12,
            ),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.account_balance_wallet_rounded,
            color: AppColors.primary,
            size: 32,
          ),
        ),
        title: const Text(AppStrings.appName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Version ${AppStrings.appVersion}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary(dialogContext),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.appTagline,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary(dialogContext)),
            ),
            const SizedBox(height: 12),
            Text(
              '100% offline-first and private. All friends, transactions, and balances are stored locally on your device.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.textSecondary(dialogContext),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _dateFormatLabel(AppDateFormatPreference format) {
    switch (format) {
      case AppDateFormatPreference.medium:
        return 'MMM dd, yyyy';
      case AppDateFormatPreference.ddmmyyyy:
        return 'dd/MM/yyyy';
      case AppDateFormatPreference.iso:
        return 'yyyy-MM-dd';
    }
  }

  String _userInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  String _profileSubtitle(UserPreferences prefs) {
    final parts = <String>[];
    final email = prefs.userEmail?.trim();
    if (email != null && email.isNotEmpty) parts.add(email);
    final phone = prefs.userPhone?.trim();
    if (phone != null && phone.isNotEmpty) parts.add(phone);
    if (prefs.userBankAccounts.isNotEmpty) {
      final count = prefs.userBankAccounts.length;
      parts.add('$count bank ${count == 1 ? 'account' : 'accounts'}');
    }
    if (parts.isEmpty) {
      return 'Add email, phone, or bank accounts';
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesStateProvider);
    final isCurrentlyDark = Theme.of(context).brightness == Brightness.dark;

    final currencies = AppStrings.supportedCurrencies;
    final selectedCurrencyCode =
        currencies.any((c) => c.code == prefs.currencyCode)
        ? prefs.currencyCode
        : currencies.first.code;

    final selectedDateFormat =
        AppDateFormatPreference.values.contains(prefs.dateFormatPreference)
        ? prefs.dateFormatPreference
        : AppDateFormatPreference.medium;

    final languages = AppStrings.supportedLanguages;
    final selectedLocale = languages.containsKey(prefs.localeCode)
        ? prefs.localeCode
        : languages.keys.first;

    final selectedTheme =
        AppThemePreference.values.contains(prefs.themePreference)
        ? prefs.themePreference
        : AppThemePreference.system;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _SectionHeader(title: 'Profile'),
            const SizedBox(height: 8),
            AppCard(
              key: const Key('settings_profile_tile'),
              onTap: () => _navigate(context, '/settings/profile'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              semanticLabel:
                  'User Profile: ${prefs.userName}, ${_profileSubtitle(prefs)}',
              child: Row(
                children: [
                  AvatarBadge(
                    initials: _userInitials(prefs.userName),
                    radius: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'User Profile & Bank Accounts',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _profileSubtitle(prefs),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            AppCard(
              key: const Key('settings_user_name_tile'),
              onTap: () => _showEditNameDialog(prefs),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              semanticLabel: 'Display Name: ${prefs.userName}',
              child: Row(
                children: [
                  Icon(Icons.person_outline_rounded, color: AppColors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Display Name',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          prefs.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.edit_outlined,
                    size: 20,
                    color: AppColors.textSecondary(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            _SectionHeader(title: 'Preferences'),
            const SizedBox(height: 8),

            // Dark Mode Quick Toggle
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.dark_mode_outlined,
                    color: AppColors.textPrimary(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dark Mode',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          prefs.themePreference == AppThemePreference.system
                              ? 'Following system theme'
                              : (isCurrentlyDark
                                    ? 'Dark theme active'
                                    : 'Light theme active'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: const Key('settings_dark_mode_switch'),
                    value: isCurrentlyDark,
                    onChanged: (enabled) {
                      ref
                          .read(preferencesStateProvider.notifier)
                          .setTheme(
                            enabled
                                ? AppThemePreference.dark
                                : AppThemePreference.light,
                          );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Appearance Theme Selector
            _DropdownSettingCard<AppThemePreference>(
              icon: Icons.palette_outlined,
              label: 'Appearance Theme',
              dropdownKey: const Key('settings_theme_dropdown'),
              value: selectedTheme,
              items: const [
                DropdownMenuItem(
                  value: AppThemePreference.system,
                  child: Text('System'),
                ),
                DropdownMenuItem(
                  value: AppThemePreference.light,
                  child: Text('Light'),
                ),
                DropdownMenuItem(
                  value: AppThemePreference.dark,
                  child: Text('Dark'),
                ),
              ],
              onChanged: (val) {
                if (val != null) {
                  ref.read(preferencesStateProvider.notifier).setTheme(val);
                }
              },
            ),
            const SizedBox(height: 10),

            // Default Currency Selector (Guarded)
            _DropdownSettingCard<String>(
              icon: Icons.currency_exchange_rounded,
              label: 'Default Currency',
              dropdownKey: const Key('settings_currency_dropdown'),
              value: selectedCurrencyCode,
              items: currencies
                  .map(
                    (c) => DropdownMenuItem(
                      value: c.code,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(c.label),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  final match = currencies.firstWhere(
                    (c) => c.code == val,
                    orElse: () => currencies.first,
                  );
                  ref
                      .read(preferencesStateProvider.notifier)
                      .setCurrency(match.code, match.symbol);
                }
              },
            ),
            const SizedBox(height: 10),

            // Date Format Selector
            _DropdownSettingCard<AppDateFormatPreference>(
              icon: Icons.calendar_today_outlined,
              label: 'Date Format',
              dropdownKey: const Key('settings_date_format_dropdown'),
              value: selectedDateFormat,
              items: AppDateFormatPreference.values
                  .map(
                    (f) => DropdownMenuItem(
                      value: f,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(_dateFormatLabel(f)),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  ref
                      .read(preferencesStateProvider.notifier)
                      .setDateFormat(val);
                }
              },
            ),
            const SizedBox(height: 10),

            // Language Selector (localization-ready)
            _DropdownSettingCard<String>(
              icon: Icons.language_rounded,
              label: 'Language',
              dropdownKey: const Key('settings_language_dropdown'),
              value: selectedLocale,
              items: languages.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(entry.value),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  ref
                      .read(preferencesStateProvider.notifier)
                      .setLocaleCode(val);
                }
              },
            ),
            const SizedBox(height: 20),

            _SectionHeader(title: 'Data Management'),
            const SizedBox(height: 8),

            AppCard(
              key: const Key('settings_export_csv_tile'),
              onTap: _isExporting ? null : () => _exportCsv(prefs),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(
                    Icons.table_chart_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Export Transactions (CSV)',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          'Spreadsheet compatible ledger export',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isExporting)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary(context),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            AppCard(
              key: const Key('settings_export_json_tile'),
              onTap: _isExporting ? null : () => _exportFullJson(prefs),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(
                    Icons.data_object_rounded,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Export Full Backup (JSON)',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          'Includes friends, transactions, and settings',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isExporting)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary(context),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            AppCard(
              key: const Key('settings_export_individual_csv_tile'),
              onTap: _isExporting
                  ? null
                  : () => _exportPerIndividualCsvs(prefs),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(
                    Icons.folder_copy_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.exportPerIndividualCsvTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          AppStrings.exportPerIndividualCsvSubtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isExporting)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary(context),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            AppCard(
              key: const Key('settings_export_markdown_tile'),
              onTap: _isExporting ? null : () => _exportMarkdownPreview(prefs),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(
                    Icons.description_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.exportMarkdownTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          AppStrings.exportMarkdownSubtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isExporting)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textSecondary(context),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            AppCard(
              key: const Key('settings_import_data_tile'),
              onTap: _isExporting ? null : _openImportDialog,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(
                    Icons.file_download_outlined,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.importDataTitle,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          AppStrings.importDataSubtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            AppCard(
              key: const Key('settings_reset_all_tile'),
              onTap: _isResetting ? null : _confirmAndResetAll,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.delete_forever_outlined,
                    color: AppColors.debtForeground(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Reset All Data',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.debtForeground(context),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            _SectionHeader(title: 'Information & Support'),
            const SizedBox(height: 8),

            AppCard(
              key: const Key('settings_help_tile'),
              onTap: () => _navigate(context, '/help'),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.help_outline_rounded,
                    color: AppColors.textPrimary(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Help & FAQs',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            AppCard(
              key: const Key('settings_replay_onboarding_tile'),
              onTap: () => _navigate(context, '/onboarding'),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.school_outlined,
                    color: AppColors.textPrimary(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Replay Onboarding Guide',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            AppCard(
              key: const Key('settings_about_tile'),
              onTap: _showAboutDialog,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.textPrimary(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        Text(
                          '${AppStrings.appName} v${AppStrings.appVersion}',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _EditDisplayNameDialog extends StatefulWidget {
  final String initialName;

  const _EditDisplayNameDialog({required this.initialName});

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Display Name'),
      content: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: TextFormField(
          key: const Key('settings_user_name_input'),
          controller: _controller,
          textCapitalization: TextCapitalization.words,
          maxLength: 50,
          decoration: const InputDecoration(
            labelText: 'Your Name',
            hintText: 'e.g. Alex',
            prefixIcon: Icon(Icons.badge_outlined),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Display name cannot be empty';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(AppStrings.cancel),
        ),
        ElevatedButton(
          key: const Key('settings_user_name_save_button'),
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop(_controller.text.trim());
            }
          },
          child: const Text(AppStrings.save),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        title,
        style: TextStyle(
          color: AppColors.textSecondary(context),
          fontWeight: FontWeight.w700,
          fontSize: 13,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _DropdownSettingCard<T> extends StatelessWidget {
  final IconData icon;
  final String label;
  final Key dropdownKey;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _DropdownSettingCard({
    required this.icon,
    required this.label,
    required this.dropdownKey,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Icon(icon, color: AppColors.textPrimary(context)),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary(context),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 6,
              child: DropdownButtonHideUnderline(
                child: DropdownButton<T>(
                  key: dropdownKey,
                  value: value,
                  isExpanded: true,
                  items: items,
                  onChanged: onChanged,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
