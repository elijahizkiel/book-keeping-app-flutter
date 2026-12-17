import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/formatting/money_formatter.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/balance_pill.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';

class FriendsView extends ConsumerStatefulWidget {
  const FriendsView({super.key});

  @override
  ConsumerState<FriendsView> createState() => _FriendsViewState();
}

class _FriendsViewState extends ConsumerState<FriendsView> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _navigate(BuildContext context, String location) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(location);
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

  bool _matchesQuery(Friend friend, String rawQuery) {
    final query = rawQuery.trim().toLowerCase();
    if (query.isEmpty) return true;
    if (friend.name.toLowerCase().contains(query)) return true;
    if (friend.email != null && friend.email!.toLowerCase().contains(query)) {
      return true;
    }
    if (friend.phone != null && friend.phone!.toLowerCase().contains(query)) {
      return true;
    }
    final digitsQuery = query.replaceAll(RegExp(r'\D'), '');
    if (digitsQuery.isNotEmpty &&
        friend.normalizedPhone != null &&
        friend.normalizedPhone!.contains(digitsQuery)) {
      return true;
    }
    return false;
  }

  String _sectionHeaderFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '#';
    final first = trimmed[0].toUpperCase();
    return RegExp(r'^[A-Z]$').hasMatch(first) ? first : '#';
  }

  List<_FriendListEntry> _buildGroupedEntries(List<Friend> friends) {
    final sorted = List<Friend>.from(friends)
      ..sort(
        (a, b) =>
            a.name.trim().toLowerCase().compareTo(b.name.trim().toLowerCase()),
      );

    final entries = <_FriendListEntry>[];
    String? currentHeader;
    for (final friend in sorted) {
      final header = _sectionHeaderFor(friend.name);
      if (header != currentHeader) {
        entries.add(_FriendListEntry.header(header));
        currentHeader = header;
      }
      entries.add(_FriendListEntry.friend(friend));
    }
    return entries;
  }

  String? _secondaryContact(Friend friend) {
    final email = friend.email?.trim();
    if (email != null && email.isNotEmpty) return email;
    final phone = friend.phone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    if (friend.bankAccounts.isNotEmpty) {
      final count = friend.bankAccounts.length;
      return '$count bank ${count == 1 ? 'account' : 'accounts'}';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(friendsListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Friends',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            key: const Key('friends_appbar_add_button'),
            icon: const Icon(
              Icons.person_add_outlined,
              color: AppColors.primary,
              size: 26,
            ),
            tooltip: 'Add Friend',
            onPressed: () => _navigate(context, '/friends/new'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('friends_add_fab'),
        heroTag: 'friends_add_fab',
        tooltip: 'Add Friend',
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: () => _navigate(context, '/friends/new'),
        child: const Icon(Icons.person_add_rounded),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search Friends
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
              child: TextField(
                key: const Key('friends_search_field'),
                controller: _searchController,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  hintText: 'Search by name, email, or phone...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          key: const Key('friends_search_clear_button'),
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                ),
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
              ),
            ),

            // Friends List
            Expanded(
              child: friendsAsync.when(
                loading: () =>
                    const LoadingState(message: 'Loading friends...'),
                error: (err, _) => ErrorState(
                  message: 'Error loading friends: $err',
                  onRetry: () => ref.invalidate(friendsListProvider),
                ),
                data: (friends) {
                  final filtered = friends
                      .where((f) => _matchesQuery(f, _searchQuery))
                      .toList();

                  if (filtered.isEmpty) {
                    final hasQuery = _searchQuery.isNotEmpty;
                    return RefreshIndicator(
                      onRefresh: _refresh,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          return SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: constraints.maxHeight,
                              ),
                              child: EmptyStateView(
                                icon: hasQuery
                                    ? Icons.search_off_rounded
                                    : Icons.people_outline_rounded,
                                title: hasQuery
                                    ? 'No Friends Found'
                                    : 'No Friends Added',
                                message: hasQuery
                                    ? 'Try searching for a different name, email, or phone number.'
                                    : 'Add friends to start sharing expenses and tracking balances.',
                                actionLabel: hasQuery
                                    ? 'Clear Search'
                                    : 'Add Friend',
                                onAction: hasQuery
                                    ? () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      }
                                    : () => _navigate(context, '/friends/new'),
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  }

                  final entries = _buildGroupedEntries(filtered);

                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        if (entry.header != null) {
                          return Semantics(
                            header: true,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: 12,
                                bottom: 6,
                                left: 4,
                              ),
                              child: Text(
                                entry.header!,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: AppColors.textSecondary(context),
                                ),
                              ),
                            ),
                          );
                        }

                        final friend = entry.friend!;
                        final multiBalance = ref.watch(
                          multiCurrencyFriendBalanceProvider(friend.id),
                        );
                        final primaryEntry = multiBalance.primary;
                        final extraEntries = multiBalance.entries
                            .skip(1)
                            .where((e) => !e.summary.isZero)
                            .toList();

                        final secondary = _secondaryContact(friend);
                        final semanticBalance = multiBalance.isAllZero
                            ? 'Settled'
                            : multiBalance.entries
                                  .where((e) => !e.summary.isZero)
                                  .map(
                                    (e) =>
                                        '${e.summary.isNegative ? AppStrings.youOwe : AppStrings.owedToYou} '
                                        '${MoneyFormatter.format(e.summary.netBalanceMinor.abs(), currencyCode: e.currencyCode, symbol: e.currencySymbol)}',
                                  )
                                  .join(', ');

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                            key: Key('friend_card_${friend.id}'),
                            onTap: () => _navigate(
                              context,
                              '/friends/detail/${friend.id}',
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            semanticLabel: '${friend.name}, $semanticBalance',
                            child: Row(
                              children: [
                                AvatarBadge(
                                  initials: friend.initials,
                                  imageUrl: friend.avatarUrl,
                                  radius: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        friend.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                          color: AppColors.textPrimary(context),
                                        ),
                                      ),
                                      if (secondary != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          secondary,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppColors.textSecondary(
                                              context,
                                            ),
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 144,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      BalancePill(
                                        amountMinor: primaryEntry
                                            .summary
                                            .netBalanceMinor
                                            .abs(),
                                        isDebt: primaryEntry.summary.isNegative,
                                        isSettled: multiBalance.isAllZero,
                                        currencyCode: primaryEntry.currencyCode,
                                        currencySymbol:
                                            primaryEntry.currencySymbol,
                                      ),
                                      for (final extra in extraEntries) ...[
                                        const SizedBox(height: 4),
                                        BalancePill(
                                          amountMinor: extra
                                              .summary
                                              .netBalanceMinor
                                              .abs(),
                                          isDebt: extra.summary.isNegative,
                                          isSettled: false,
                                          currencyCode: extra.currencyCode,
                                          currencySymbol: extra.currencySymbol,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: AppColors.textSecondary(context),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FriendListEntry {
  final String? header;
  final Friend? friend;

  const _FriendListEntry.header(this.header) : friend = null;
  const _FriendListEntry.friend(this.friend) : header = null;
}
