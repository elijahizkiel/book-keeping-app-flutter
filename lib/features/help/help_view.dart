import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';

class HelpView extends StatefulWidget {
  const HelpView({super.key});

  @override
  State<HelpView> createState() => _HelpViewState();
}

class _HelpViewState extends State<HelpView> {
  static const String _allCategory = 'All';

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = _allCategory;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> get _categories {
    final seen = <String>{};
    final result = <String>[_allCategory];
    for (final faq in AppStrings.faqs) {
      if (seen.add(faq.category)) {
        result.add(faq.category);
      }
    }
    return result;
  }

  List<FaqEntry> get _filteredFaqs {
    final q = _searchQuery.trim().toLowerCase();
    return AppStrings.faqs.where((faq) {
      if (_selectedCategory != _allCategory &&
          faq.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return faq.question.toLowerCase().contains(q) ||
          faq.answer.toLowerCase().contains(q) ||
          faq.category.toLowerCase().contains(q);
    }).toList();
  }

  void _openOnboarding() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/onboarding');
    }
  }

  Future<void> _copyDiagnosticsSummary() async {
    var currency = 'USD (\$)';
    var dateFormat = 'medium';
    var friendsCount = 'N/A';
    var txCount = 'N/A';

    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final prefs = container.read(preferencesStateProvider);
      currency = '${prefs.currencyCode} (${prefs.currencySymbol})';
      dateFormat = prefs.dateFormatPreference.name;
      try {
        final friends =
            container.read(friendsListProvider).value ??
            await container.read(friendsListProvider.future);
        if (friends != null) {
          friendsCount = '${friends.length}';
        }
      } catch (_) {}
      try {
        final txs =
            container.read(allTransactionsProvider).value ??
            await container.read(allTransactionsProvider.future);
        if (txs != null) {
          txCount = '${txs.length}';
        }
      } catch (_) {}
    } catch (_) {
      // Standalone usage outside ProviderScope
    }

    final summary =
        '${AppStrings.appName} v${AppStrings.appVersion}\n'
        'Storage: Offline-First (Local Device)\n'
        'Currency: $currency\n'
        'Date Format: $dateFormat\n'
        'Friends: $friendsCount\n'
        'Transactions: $txCount';

    await Clipboard.setData(ClipboardData(text: summary));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('App summary copied to clipboard')),
      );
    }
  }

  void _showPrivacySummaryDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.creditSurface(dialogContext),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.verified_user_outlined,
            color: AppColors.creditForeground(dialogContext),
            size: 28,
          ),
        ),
        title: const Text('Privacy & Offline Storage'),
        content: Text(
          'BookKeeping is 100% offline-first. Your friends, transactions, balances, and preferences are stored strictly on your device—no cloud servers, no tracking, and no accounts required.\n\n'
          'You can export your ledger anytime as CSV or JSON from Settings > Data Management, or permanently clear all stored data using Reset All Data.',
          style: TextStyle(
            color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
            fontSize: 14,
            height: 1.45,
          ),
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

  @override
  Widget build(BuildContext context) {
    final categories = _categories;
    final filtered = _filteredFaqs;
    final grouped = <String, List<FaqEntry>>{};
    for (final faq in filtered) {
      grouped.putIfAbsent(faq.category, () => []).add(faq);
    }

    final variantColor = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(title: const Text('Help & FAQs')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Search Input
                  TextField(
                    key: const Key('help_search_field'),
                    controller: _searchController,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      hintText: 'Search help articles & FAQs...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              key: const Key('help_search_clear_button'),
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                  const SizedBox(height: 10),

                  // Category Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: categories.map((category) {
                        final selected = _selectedCategory == category;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(category),
                            selected: selected,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = category),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Grouped FAQ Sections
                  if (grouped.isEmpty)
                    EmptyStateView(
                      icon: Icons.search_off_rounded,
                      title: 'No Matching Help Articles',
                      message: 'Try clearing your search or selecting All categories.',
                      actionLabel: 'Reset Filters',
                      onAction: () {
                        _searchController.clear();
                        setState(() {
                          _searchQuery = '';
                          _selectedCategory = _allCategory;
                        });
                      },
                    )
                  else
                    for (final entry in grouped.entries) ...[
                      Semantics(
                        header: true,
                        child: Padding(
                          padding: const EdgeInsets.only(
                            bottom: 8,
                            top: 4,
                            left: 2,
                          ),
                          child: Text(
                            entry.key,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              color: variantColor,
                            ),
                          ),
                        ),
                      ),
                      for (final faq in entry.value)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            padding: EdgeInsets.zero,
                            child: Theme(
                              data: Theme.of(context)
                                  .copyWith(dividerColor: Colors.transparent),
                              child: ExpansionTile(
                                tilePadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 4,
                                ),
                                childrenPadding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  16,
                                ),
                                title: Text(
                                  faq.question,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: AppColors.textPrimary(context),
                                  ),
                                ),
                                iconColor: AppColors.primary,
                                collapsedIconColor: variantColor,
                                children: [
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      faq.answer,
                                      style: TextStyle(
                                        color: variantColor,
                                        height: 1.45,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                    ],

                  const SizedBox(height: 12),

                  // "Need More Help?" Offline Support Card
                  AppCard(
                    key: const Key('help_more_help_card'),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Need More Help?',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Explore quick offline guides and device storage info below.',
                          style: TextStyle(fontSize: 13, color: variantColor),
                        ),
                        const SizedBox(height: 12),
                        _SupportActionRow(
                          key: const Key('help_replay_onboarding_tile'),
                          icon: Icons.school_outlined,
                          label: 'Replay Onboarding Guide',
                          onTap: _openOnboarding,
                        ),
                        const Divider(),
                        _SupportActionRow(
                          key: const Key('help_copy_diagnostics_tile'),
                          icon: Icons.copy_all_outlined,
                          label: 'Copy App & Diagnostics Summary',
                          onTap: _copyDiagnosticsSummary,
                        ),
                        const Divider(),
                        _SupportActionRow(
                          key: const Key('help_privacy_summary_tile'),
                          icon: Icons.verified_user_outlined,
                          label: 'View Privacy & Offline Storage Summary',
                          onTap: _showPrivacySummaryDialog,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SupportActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(
                      alpha: isDark ? 0.2 : 0.12,
                    ),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: 18,
                    color: isDark
                        ? AppColors.primaryLight
                        : AppColors.primaryDark,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
