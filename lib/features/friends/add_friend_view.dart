import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/core/utils/validators.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/bank_accounts_section.dart';
import 'package:bookkeeping_app/core/widgets/empty_state_view.dart';
import 'package:bookkeeping_app/core/widgets/loading_state.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';

class AddFriendView extends ConsumerStatefulWidget {
  final String? friendId;

  const AddFriendView({super.key, this.friendId});

  @override
  ConsumerState<AddFriendView> createState() => _AddFriendViewState();
}

class _AddFriendViewState extends ConsumerState<AddFriendView> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final List<BankAccountControllers> _bankAccountControllers = [];

  String? _effectiveFriendId;
  bool _hasResolvedRouteId = false;
  bool _isSubmitting = false;
  bool _isLoadingInitial = false;
  bool _notFound = false;
  Friend? _originalFriend;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onFormChanged);
    _emailController.addListener(_onFormChanged);
    _phoneController.addListener(_onFormChanged);
  }

  String? _resolveRouteFriendId(BuildContext context) {
    if (GoRouter.maybeOf(context) == null) return null;
    try {
      return GoRouterState.of(context).pathParameters['id'];
    } catch (_) {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasResolvedRouteId) {
      _hasResolvedRouteId = true;
      final targetId = widget.friendId ?? _resolveRouteFriendId(context);
      _effectiveFriendId = targetId;
      if (targetId != null) {
        _isLoadingInitial = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _loadExistingFriendOnce(targetId);
          }
        });
      }
    }
  }

  void _clearBankControllers() {
    for (final entry in _bankAccountControllers) {
      entry.bankNameController.removeListener(_onFormChanged);
      entry.accountNumberController.removeListener(_onFormChanged);
      entry.dispose();
    }
    _bankAccountControllers.clear();
  }

  @override
  void didUpdateWidget(covariant AddFriendView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.friendId != widget.friendId) {
      _originalFriend = null;
      _notFound = false;
      _errorMessage = null;
      final targetId = widget.friendId ?? _resolveRouteFriendId(context);
      _effectiveFriendId = targetId;
      if (targetId != null) {
        _isLoadingInitial = true;
        _loadExistingFriendOnce(targetId);
      } else {
        _isLoadingInitial = false;
        _nameController.clear();
        _emailController.clear();
        _phoneController.clear();
        _clearBankControllers();
      }
    }
  }

  void _onFormChanged() {
    if (mounted) {
      setState(() {
        if (_errorMessage != null) {
          _errorMessage = null;
        }
      });
    }
  }

  void _addBankAccount() {
    final entry = BankAccountControllers();
    entry.bankNameController.addListener(_onFormChanged);
    entry.accountNumberController.addListener(_onFormChanged);
    setState(() => _bankAccountControllers.add(entry));
  }

  void _removeBankAccount(int index) {
    final removed = _bankAccountControllers.removeAt(index);
    removed.bankNameController.removeListener(_onFormChanged);
    removed.accountNumberController.removeListener(_onFormChanged);
    removed.dispose();
    setState(() {});
  }

  Future<void> _loadExistingFriendOnce(String targetId) async {
    try {
      Friend? found;
      final cached = ref.read(friendsListProvider).value;
      if (cached != null) {
        for (final friend in cached) {
          if (friend.id == targetId) {
            found = friend;
            break;
          }
        }
      }

      found ??= await ref
          .read(friendsRepositoryProvider)
          .getFriendById(targetId);

      if (!mounted) return;

      if (found == null) {
        setState(() {
          _isLoadingInitial = false;
          _notFound = true;
        });
        return;
      }

      _originalFriend = found;
      _nameController.text = found.name;
      _emailController.text = found.email ?? '';
      _phoneController.text = found.phone ?? '';
      _clearBankControllers();
      for (final account in found.bankAccounts) {
        final entry = BankAccountControllers.fromAccount(account);
        entry.bankNameController.addListener(_onFormChanged);
        entry.accountNumberController.addListener(_onFormChanged);
        _bankAccountControllers.add(entry);
      }

      setState(() {
        _isLoadingInitial = false;
        _notFound = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingInitial = false;
        _errorMessage = 'Failed to load friend: $e';
      });
    }
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFormChanged);
    _emailController.removeListener(_onFormChanged);
    _phoneController.removeListener(_onFormChanged);
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _clearBankControllers();
    super.dispose();
  }

  String? _validateNameWithDuplicate(String? value, List<Friend> friends) {
    final baseError = Validators.validateFriendName(value);
    if (baseError != null) return baseError;

    final normalized = value!.trim().toLowerCase();
    for (final existing in friends) {
      if (_effectiveFriendId != null && existing.id == _effectiveFriendId) {
        continue;
      }
      if (existing.normalizedName == normalized) {
        return 'A friend with this name already exists';
      }
    }
    return null;
  }

  String? _validateEmailWithDuplicate(String? value, List<Friend> friends) {
    final baseError = Validators.validateEmail(value);
    if (baseError != null) return baseError;

    final normalized = value?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;

    for (final existing in friends) {
      if (_effectiveFriendId != null && existing.id == _effectiveFriendId) {
        continue;
      }
      if (existing.normalizedEmail == normalized) {
        return 'A friend with this email already exists';
      }
    }
    return null;
  }

  String? _validatePhoneWithDuplicate(String? value, List<Friend> friends) {
    final baseError = Validators.validatePhone(value);
    if (baseError != null) return baseError;

    if (value == null || value.trim().isEmpty) return null;
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;

    for (final existing in friends) {
      if (_effectiveFriendId != null && existing.id == _effectiveFriendId) {
        continue;
      }
      if (existing.normalizedPhone == digits) {
        return 'A friend with this phone number already exists';
      }
    }
    return null;
  }

  bool _isFormValid(List<Friend> friends) {
    if (_validateNameWithDuplicate(_nameController.text, friends) != null) {
      return false;
    }
    if (_validateEmailWithDuplicate(_emailController.text, friends) != null) {
      return false;
    }
    if (_validatePhoneWithDuplicate(_phoneController.text, friends) != null) {
      return false;
    }
    for (final entry in _bankAccountControllers) {
      if (Validators.validateBankName(entry.bankNameController.text) != null) {
        return false;
      }
      if (Validators.validateAccountNumber(
            entry.accountNumberController.text,
          ) !=
          null) {
        return false;
      }
    }
    return true;
  }

  void _goBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (router != null) {
      router.go('/friends');
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final trimmedName = _nameController.text.trim();
      final trimmedEmail = _emailController.text.trim();
      final trimmedPhone = _phoneController.text.trim();
      final bankAccounts = _bankAccountControllers
          .map((c) => c.toBankAccount())
          .toList();

      final isEditing = _effectiveFriendId != null && _originalFriend != null;

      if (isEditing) {
        final existing = _originalFriend!;
        final updatedFriend = Friend(
          id: existing.id,
          name: trimmedName,
          email: trimmedEmail.isEmpty ? null : trimmedEmail,
          phone: trimmedPhone.isEmpty ? null : trimmedPhone,
          avatarUrl: existing.avatarUrl,
          bankAccounts: bankAccounts,
          createdAt: existing.createdAt,
        );
        await ref
            .read(friendsListProvider.notifier)
            .updateFriend(updatedFriend);
      } else {
        final newFriend = Friend(
          id: const Uuid().v4(),
          name: trimmedName,
          email: trimmedEmail.isEmpty ? null : trimmedEmail,
          phone: trimmedPhone.isEmpty ? null : trimmedPhone,
          bankAccounts: bankAccounts,
          createdAt: DateTime.now(),
        );
        await ref.read(friendsListProvider.notifier).addFriend(newFriend);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEditing
                  ? 'Friend updated successfully'
                  : 'Friend added successfully',
            ),
          ),
        );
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
        final msg = 'Failed to save friend: $e';
        setState(() => _errorMessage = msg);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  String _previewInitials(String rawName) {
    final parts = rawName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return '';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final friends = ref.watch(friendsListProvider).value ?? const <Friend>[];
    final isEditing = _effectiveFriendId != null;
    final canSubmit =
        !_isLoadingInitial &&
        !_notFound &&
        !_isSubmitting &&
        _isFormValid(friends);
    final initials = _previewInitials(_nameController.text);

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Friend' : 'Add Friend'),
        actions: [
          TextButton(
            key: const Key('friend_appbar_save_button'),
            onPressed: canSubmit ? _submit : null,
            child: const Text(AppStrings.save),
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoadingInitial
            ? const LoadingState(message: 'Loading friend...')
            : _notFound
            ? EmptyStateView(
                icon: Icons.person_off_outlined,
                title: 'Friend not found',
                message: 'This friend may have been deleted or does not exist.',
                actionLabel: AppStrings.goBack,
                onAction: () => _goBack(context),
              )
            : Form(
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
                    // Avatar preview
                    Center(
                      child: Column(
                        children: [
                          if (initials.isNotEmpty)
                            AvatarBadge(
                              initials: initials,
                              imageUrl: _originalFriend?.avatarUrl,
                              radius: 40,
                            )
                          else
                            CircleAvatar(
                              radius: 40,
                              backgroundColor: AppColors.primary.withValues(
                                alpha: AppColors.isDark(context) ? 0.22 : 0.14,
                              ),
                              child: Icon(
                                Icons.person_add_rounded,
                                size: 36,
                                color: AppColors.isDark(context)
                                    ? AppColors.primaryLight
                                    : AppColors.primaryDark,
                              ),
                            ),
                          const SizedBox(height: 8),
                          Text(
                            'Avatar is generated from friend initials',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (_errorMessage != null) ...[
                      AppCard(
                        key: const Key('friend_error_banner'),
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

                    TextFormField(
                      key: const Key('friend_name_field'),
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Full Name *',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                        hintText: 'e.g. Sarah Connor',
                      ),
                      validator: (val) =>
                          _validateNameWithDuplicate(val, friends),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('friend_email_field'),
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Email Address (Optional)',
                        prefixIcon: Icon(Icons.email_outlined),
                        hintText: 'e.g. sarah@example.com',
                      ),
                      validator: (val) =>
                          _validateEmailWithDuplicate(val, friends),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('friend_phone_field'),
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number (Optional)',
                        prefixIcon: Icon(Icons.phone_outlined),
                        hintText: 'e.g. +1 555-0101',
                      ),
                      validator: (val) =>
                          _validatePhoneWithDuplicate(val, friends),
                    ),
                    const SizedBox(height: 20),
                    BankAccountsEditor(
                      controllers: _bankAccountControllers,
                      onAddAccount: _addBankAccount,
                      onRemoveAccount: _removeBankAccount,
                      title: 'Bank Accounts (Optional)',
                      subtitle: 'Save bank name & account numbers to use when settling amounts you owe.',
                    ),
                    const SizedBox(height: 28),
                    AppButton(
                      key: const Key('friend_save_button'),
                      label: isEditing ? 'Update Friend' : 'Save Friend',
                      isLoading: _isSubmitting,
                      onPressed: canSubmit ? _submit : null,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
