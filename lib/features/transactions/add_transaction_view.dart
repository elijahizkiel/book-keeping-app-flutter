import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/core/formatting/date_formatter.dart';
import 'package:bookkeeping_app/core/utils/money.dart';
import 'package:bookkeeping_app/core/utils/validators.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';
import 'package:bookkeeping_app/core/widgets/error_state.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/features/transactions/widgets/transaction_category_utils.dart';

class AddTransactionView extends ConsumerStatefulWidget {
  final String? initialFriendId;
  final String? transactionId;

  const AddTransactionView({
    super.key,
    this.initialFriendId,
    this.transactionId,
  });

  @override
  ConsumerState<AddTransactionView> createState() => _AddTransactionViewState();
}

class _AddTransactionViewState extends ConsumerState<AddTransactionView> {
  final _formKey = GlobalKey<FormState>();
  final _descController = TextEditingController();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  final _newFriendNameController = TextEditingController();

  String? _selectedFriendId;
  bool _useInlineNewFriend = false;
  TransactionDirection _direction = TransactionDirection.owedToUser;
  String _category = 'Food & Drinks';
  String _currencyCode = 'USD';
  String _currencySymbol = '\$';
  bool _userPickedCurrency = false;
  DateTime _date = DateTime.now();
  bool _isLoading = false;
  bool _isLoadingInitial = false;
  bool _notFound = false;
  Transaction? _originalTransaction;
  String? _errorMessage;

  late final List<String> _categories;

  @override
  void initState() {
    super.initState();
    _categories = List<String>.from(TransactionCategoryUtils.defaultCategories);
    _selectedFriendId = widget.initialFriendId;
    _amountController.addListener(_onFormFieldChanged);
    _descController.addListener(_onFormFieldChanged);
    _newFriendNameController.addListener(_onFormFieldChanged);

    final prefs = ref.read(preferencesStateProvider);
    _currencyCode = prefs.currencyCode;
    _currencySymbol = prefs.currencySymbol;

    if (widget.transactionId != null) {
      _isLoadingInitial = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _loadExistingTransactionOnce();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant AddTransactionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transactionId != widget.transactionId) {
      _originalTransaction = null;
      _notFound = false;
      _errorMessage = null;
      _userPickedCurrency = false;
      if (widget.transactionId != null) {
        _isLoadingInitial = true;
        _loadExistingTransactionOnce();
      } else {
        _isLoadingInitial = false;
        _selectedFriendId = widget.initialFriendId;
        _useInlineNewFriend = false;
        _descController.clear();
        _amountController.clear();
        _notesController.clear();
        _newFriendNameController.clear();
        final prefs = ref.read(preferencesStateProvider);
        _currencyCode = prefs.currencyCode;
        _currencySymbol = prefs.currencySymbol;
      }
    }
  }

  void _onFormFieldChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadExistingTransactionOnce() async {
    final targetId = widget.transactionId;
    if (targetId == null || !mounted) return;

    try {
      Transaction? found;
      final cachedList = ref.read(allTransactionsProvider).value;
      if (cachedList != null) {
        for (final tx in cachedList) {
          if (tx.id == targetId) {
            found = tx;
            break;
          }
        }
      }

      found ??= await ref
          .read(transactionsRepositoryProvider)
          .getTransactionById(targetId);

      if (!mounted) return;

      if (found == null) {
        setState(() {
          _isLoadingInitial = false;
          _notFound = true;
        });
        return;
      }

      final prefs = ref.read(preferencesStateProvider);
      final resolvedCode = found.resolveCurrencyCode(prefs.currencyCode);
      final resolvedSymbol = found.resolveCurrencySymbol(
        resolvedCode == prefs.currencyCode
            ? prefs.currencySymbol
            : AppStrings.currencyForCode(resolvedCode).symbol,
      );

      _originalTransaction = found;
      _descController.text = found.description;
      _amountController.text = (found.amountMinor / 100.0).toStringAsFixed(2);
      _notesController.text = found.notes ?? '';
      _selectedFriendId = found.friendId;
      _useInlineNewFriend = false;
      _direction = found.direction;
      _category = found.category;
      if (!_categories.contains(_category)) {
        _categories.add(_category);
      }
      _currencyCode = resolvedCode;
      _currencySymbol = resolvedSymbol;
      _userPickedCurrency = true;
      _date = found.date;

      setState(() {
        _isLoadingInitial = false;
        _notFound = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingInitial = false;
        _errorMessage = 'Failed to load transaction: $e';
      });
    }
  }

  @override
  void dispose() {
    _amountController.removeListener(_onFormFieldChanged);
    _descController.removeListener(_onFormFieldChanged);
    _newFriendNameController.removeListener(_onFormFieldChanged);
    _descController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    _newFriendNameController.dispose();
    super.dispose();
  }

  String? _validateInlineFriendName(String? value, List<Friend> friends) {
    final baseError = Validators.validateFriendName(value);
    if (baseError != null) return baseError;

    final normalized = value!.trim().toLowerCase();
    for (final existing in friends) {
      if (existing.normalizedName == normalized) {
        return 'A friend with this name already exists';
      }
    }
    return null;
  }

  bool _isFormValid(List<Friend> friends) {
    if (_useInlineNewFriend) {
      if (_validateInlineFriendName(_newFriendNameController.text, friends) !=
          null) {
        return false;
      }
    } else {
      final hasValidFriend =
          _selectedFriendId != null &&
          friends.any((f) => f.id == _selectedFriendId);
      if (!hasValidFriend) return false;
    }

    if (Validators.validateAmount(_amountController.text) != null) return false;
    if (Validators.validateDescription(_descController.text) != null) {
      return false;
    }
    return true;
  }

  List<Friend> _recentFriends(List<Friend> friends, List<Transaction> allTxs) {
    if (friends.isEmpty) return const [];
    final friendById = {for (final f in friends) f.id: f};
    final ordered = <Friend>[];
    final seen = <String>{};

    final sortedTxs = List<Transaction>.from(allTxs)
      ..sort((a, b) => b.date.compareTo(a.date));

    for (final tx in sortedTxs) {
      final friend = friendById[tx.friendId];
      if (friend != null && seen.add(friend.id)) {
        ordered.add(friend);
        if (ordered.length >= 5) return ordered;
      }
    }

    for (final friend in friends) {
      if (seen.add(friend.id)) {
        ordered.add(friend);
        if (ordered.length >= 5) break;
      }
    }
    return ordered;
  }

  void _navigateToAddFriend(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/friends/new');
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

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    final friends = ref.read(friendsListProvider).value ?? const <Friend>[];
    String? resolvedFriendId = _selectedFriendId;

    if (_useInlineNewFriend) {
      final inlineError = _validateInlineFriendName(
        _newFriendNameController.text,
        friends,
      );
      if (inlineError != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(inlineError)));
        return;
      }
    } else {
      final hasValidFriend =
          resolvedFriendId != null &&
          friends.any((f) => f.id == resolvedFriendId);
      if (!hasValidFriend) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Please select a friend')));
        return;
      }
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_useInlineNewFriend) {
        final newFriend = Friend(
          id: const Uuid().v4(),
          name: _newFriendNameController.text.trim(),
          createdAt: DateTime.now(),
        );
        await ref.read(friendsListProvider.notifier).addFriend(newFriend);
        resolvedFriendId = newFriend.id;
      }

      final money = Money.parse(_amountController.text);
      final trimmedNotes = _notesController.text.trim();
      final notesValue = trimmedNotes.isEmpty ? null : trimmedNotes;

      if (widget.transactionId != null && _originalTransaction != null) {
        final existing = _originalTransaction!;
        final updatedTx = Transaction(
          id: existing.id,
          friendId: resolvedFriendId!,
          description: _descController.text.trim(),
          amountMinor: money.minorUnits,
          direction: _direction,
          status: existing.status,
          category: _category,
          currencyCode: _currencyCode,
          currencySymbol: _currencySymbol,
          date: _date,
          notes: notesValue,
          createdAt: existing.createdAt,
          updatedAt: DateTime.now(),
        );
        await ref
            .read(allTransactionsProvider.notifier)
            .updateTransaction(updatedTx);
      } else {
        final now = DateTime.now();
        final newTx = Transaction(
          id: const Uuid().v4(),
          friendId: resolvedFriendId!,
          description: _descController.text.trim(),
          amountMinor: money.minorUnits,
          direction: _direction,
          category: _category,
          currencyCode: _currencyCode,
          currencySymbol: _currencySymbol,
          date: _date,
          notes: notesValue,
          createdAt: now,
          updatedAt: now,
        );
        await ref.read(allTransactionsProvider.notifier).addTransaction(newTx);
      }

      if (mounted) {
        _goBack(context);
      }
    } on DuplicateFailure catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to save transaction: $e';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save transaction: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<CurrencyOption> _currencyOptions() {
    final options = List<CurrencyOption>.from(AppStrings.supportedCurrencies);
    if (!options.any((c) => c.code == _currencyCode)) {
      options.add(
        CurrencyOption(
          code: _currencyCode,
          symbol: _currencySymbol,
          label: '$_currencyCode ($_currencySymbol)',
        ),
      );
    }
    return options;
  }

  @override
  Widget build(BuildContext context) {
    final friendsAsync = ref.watch(friendsListProvider);
    final allTxs =
        ref.watch(allTransactionsProvider).value ?? const <Transaction>[];
    final prefs = ref.watch(preferencesStateProvider);
    final isEditing = widget.transactionId != null;

    if (!isEditing && !_userPickedCurrency) {
      _currencyCode = prefs.currencyCode;
      _currencySymbol = prefs.currencySymbol;
    }

    final currencyOptions = _currencyOptions();

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Transaction' : 'New Transaction'),
      ),
      body: SafeArea(
        child: _isLoadingInitial
            ? const LoadingState(message: 'Loading transaction...')
            : _notFound
            ? EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: 'Transaction not found',
                message:
                    'This transaction may have been deleted or does not exist.',
                actionLabel: AppStrings.goBack,
                onAction: () => _goBack(context),
              )
            : friendsAsync.when(
                loading: () =>
                    const LoadingState(message: 'Loading friends...'),
                error: (e, _) => ErrorState(
                  message: 'Could not load friends: $e',
                  onRetry: () => ref.invalidate(friendsListProvider),
                ),
                data: (friends) {
                  if (!isEditing &&
                      !_useInlineNewFriend &&
                      widget.initialFriendId == null &&
                      _selectedFriendId == null &&
                      friends.isNotEmpty) {
                    _selectedFriendId = friends.first.id;
                  }

                  final validSelectedFriendId =
                      friends.any((f) => f.id == _selectedFriendId)
                      ? _selectedFriendId
                      : null;

                  final quickFriends = !isEditing
                      ? _recentFriends(friends, allTxs)
                      : const <Friend>[];
                  final canSubmit = !_isLoading && _isFormValid(friends);

                  return Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        20,
                        20,
                        24 + MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      children: [
                        if (_errorMessage != null) ...[
                          AppCard(
                            backgroundColor: AppColors.debtSurface(context),
                            borderSide: BorderSide(
                              color: AppColors.debtForeground(context),
                            ),
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.error_outline_rounded,
                                  color: AppColors.debtForeground(context),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: TextStyle(
                                      color: AppColors.debtForeground(context),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Direction Selector Segmented Buttons
                        SegmentedButton<TransactionDirection>(
                          key: const Key('tx_direction_segmented'),
                          style: SegmentedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          segments: [
                            ButtonSegment(
                              value: TransactionDirection.owedToUser,
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Owed to me (+)',
                                  maxLines: 1,
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              icon: Icon(
                                Icons.arrow_upward,
                                size: 18,
                                color: AppColors.creditForeground(context),
                              ),
                            ),
                            ButtonSegment(
                              value: TransactionDirection.owes,
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'I owe (-)',
                                  maxLines: 1,
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                              icon: Icon(
                                Icons.arrow_downward,
                                size: 18,
                                color: AppColors.debtForeground(context),
                              ),
                            ),
                          ],
                          selected: {_direction},
                          onSelectionChanged: (set) =>
                              setState(() => _direction = set.first),
                        ),
                        const SizedBox(height: 20),

                        // Friend Selection Mode Toggle (Listed vs Inline New Friend)
                        if (friends.isNotEmpty) ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                key: const Key('tx_friend_mode_existing'),
                                avatar: const Icon(
                                  Icons.people_outline_rounded,
                                  size: 16,
                                ),
                                label: const Text('Choose Friend'),
                                selected: !_useInlineNewFriend,
                                onSelected: (_) =>
                                    setState(() => _useInlineNewFriend = false),
                              ),
                              ChoiceChip(
                                key: const Key('tx_friend_mode_new'),
                                avatar: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 16,
                                ),
                                label: const Text('New Friend'),
                                selected: _useInlineNewFriend,
                                onSelected: (_) =>
                                    setState(() => _useInlineNewFriend = true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],

                        if (_useInlineNewFriend) ...[
                          TextFormField(
                            key: const Key('tx_new_friend_name_field'),
                            controller: _newFriendNameController,
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              labelText: 'New Friend Name *',
                              prefixIcon: const Icon(
                                Icons.person_add_alt_1_rounded,
                              ),
                              hintText: 'Enter a distinct friend name',
                              suffixIcon: friends.isEmpty
                                  ? IconButton(
                                      tooltip: 'Back to guidance',
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () => setState(
                                        () => _useInlineNewFriend = false,
                                      ),
                                    )
                                  : null,
                            ),
                            validator: (val) =>
                                _validateInlineFriendName(val, friends),
                          ),
                        ] else if (friends.isEmpty)
                          AppCard(
                            key: const Key('tx_empty_friends_card'),
                            backgroundColor: AppColors.neutralSurface(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.person_add_alt_1_rounded,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Add a friend first',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary(context),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Create a full friend profile or enter a new friend name directly for this transaction.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary(context),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    AppButton(
                                      key: const Key('tx_add_friend_cta'),
                                      label: 'Add Friend',
                                      icon: Icons.person_add_rounded,
                                      onPressed: () =>
                                          _navigateToAddFriend(context),
                                    ),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: 48,
                                        ),
                                        child: OutlinedButton.icon(
                                          key: const Key(
                                            'tx_inline_friend_toggle',
                                          ),
                                          onPressed: () => setState(
                                            () => _useInlineNewFriend = true,
                                          ),
                                          icon: const Icon(Icons.edit_outlined),
                                          label: const Text(
                                            'Enter Friend Name Directly',
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          )
                        else ...[
                          DropdownButtonFormField<String>(
                            key: const Key('tx_friend_dropdown'),
                            value: validSelectedFriendId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Friend',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                            hint: const Text('Select a friend'),
                            items: friends
                                .map(
                                  (f) => DropdownMenuItem(
                                    value: f.id,
                                    child: Text(
                                      f.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) =>
                                setState(() => _selectedFriendId = val),
                            validator: (val) =>
                                val == null ? 'Please select a friend' : null,
                          ),
                          if (quickFriends.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: quickFriends.map((friend) {
                                  final selected =
                                      validSelectedFriendId == friend.id;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(friend.name),
                                      selected: selected,
                                      onSelected: (_) => setState(
                                        () => _selectedFriendId = friend.id,
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 16),

                        // Transaction-Specific Currency Selector
                        DropdownButtonFormField<String>(
                          key: const Key('tx_currency_dropdown'),
                          value: _currencyCode,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Currency',
                            prefixIcon: Icon(Icons.currency_exchange_rounded),
                          ),
                          items: currencyOptions
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c.code,
                                  child: Text(
                                    c.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            final match = currencyOptions.firstWhere(
                              (c) => c.code == val,
                              orElse: () => currencyOptions.first,
                            );
                            setState(() {
                              _currencyCode = match.code;
                              _currencySymbol = match.symbol;
                              _userPickedCurrency = true;
                            });
                          },
                        ),
                        const SizedBox(height: 16),

                        // Amount Field (reflects chosen transaction currency symbol)
                        TextFormField(
                          key: const Key('tx_amount_field'),
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Amount ($_currencySymbol)',
                            prefixText: '$_currencySymbol ',
                            prefixIcon: SizedBox(
                              width: 48,
                              child: Center(
                                child: Text(
                                  _currencySymbol,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                            hintText: '0.00',
                          ),
                          validator: Validators.validateAmount,
                        ),
                        const SizedBox(height: 16),

                        // Description Field
                        TextFormField(
                          key: const Key('tx_description_field'),
                          controller: _descController,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Description',
                            prefixIcon: Icon(Icons.notes_rounded),
                            hintText: 'e.g. Dinner, Movie, Uber',
                          ),
                          validator: Validators.validateDescription,
                        ),
                        const SizedBox(height: 16),

                        // Category Field (icon changes dynamically with category)
                        DropdownButtonFormField<String>(
                          key: const Key('tx_category_dropdown'),
                          value: _category,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: 'Category',
                            prefixIcon: Icon(
                              TransactionCategoryUtils.iconFor(_category),
                              color: TransactionCategoryUtils.colorFor(
                                _category,
                                context,
                              ),
                            ),
                          ),
                          selectedItemBuilder: (context) => _categories
                              .map(
                                (c) => Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    c,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          items: _categories
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Row(
                                    children: [
                                      Icon(
                                        TransactionCategoryUtils.iconFor(c),
                                        size: 20,
                                        color:
                                            TransactionCategoryUtils.colorFor(
                                              c,
                                              context,
                                            ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          c,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _category = val);
                          },
                        ),
                        const SizedBox(height: 16),

                        // Date Picker Field
                        InkWell(
                          key: const Key('tx_date_picker_field'),
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null && mounted) {
                              setState(() {
                                _date = DateTime(
                                  picked.year,
                                  picked.month,
                                  picked.day,
                                  _date.hour,
                                  _date.minute,
                                );
                              });
                            }
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Date',
                              prefixIcon: Icon(Icons.calendar_today_outlined),
                            ),
                            child: Text(
                              DateFormatter.formatFull(
                                _date,
                                format: prefs.dateFormatPreference,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Notes Field
                        TextFormField(
                          key: const Key('tx_notes_field'),
                          controller: _notesController,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Optional Notes',
                            prefixIcon: Icon(Icons.chat_bubble_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Submit Button
                        AppButton(
                          key: const Key('tx_save_button'),
                          label: isEditing
                              ? 'Update Transaction'
                              : 'Save Transaction',
                          isLoading: _isLoading,
                          onPressed: canSubmit ? _submit : null,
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
