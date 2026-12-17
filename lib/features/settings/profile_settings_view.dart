import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/core/utils/validators.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/core/widgets/avatar_badge.dart';
import 'package:bookkeeping_app/core/widgets/bank_accounts_section.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

class ProfileSettingsView extends ConsumerStatefulWidget {
  const ProfileSettingsView({super.key});

  @override
  ConsumerState<ProfileSettingsView> createState() =>
      _ProfileSettingsViewState();
}

class _ProfileSettingsViewState extends ConsumerState<ProfileSettingsView> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  final List<BankAccountControllers> _bankAccountControllers = [];

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(preferencesStateProvider);
    _nameController = TextEditingController(text: prefs.userName);
    _emailController = TextEditingController(text: prefs.userEmail ?? '');
    _phoneController = TextEditingController(text: prefs.userPhone ?? '');
    for (final account in prefs.userBankAccounts) {
      final entry = BankAccountControllers.fromAccount(account);
      entry.bankNameController.addListener(_onFormChanged);
      entry.accountNumberController.addListener(_onFormChanged);
      _bankAccountControllers.add(entry);
    }

    _nameController.addListener(_onFormChanged);
    _emailController.addListener(_onFormChanged);
    _phoneController.addListener(_onFormChanged);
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

  @override
  void dispose() {
    _nameController.removeListener(_onFormChanged);
    _emailController.removeListener(_onFormChanged);
    _phoneController.removeListener(_onFormChanged);
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    for (final entry in _bankAccountControllers) {
      entry.bankNameController.removeListener(_onFormChanged);
      entry.accountNumberController.removeListener(_onFormChanged);
      entry.dispose();
    }
    super.dispose();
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

  String? _validateDisplayName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Display name is required';
    }
    if (value.trim().length > 50) {
      return 'Name cannot exceed 50 characters';
    }
    return null;
  }

  bool _isFormValid() {
    if (_validateDisplayName(_nameController.text) != null) return false;
    if (Validators.validateEmail(_emailController.text) != null) return false;
    if (Validators.validatePhone(_phoneController.text) != null) return false;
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

  String _initialsFor(String rawName) {
    final parts = rawName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  void _goBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (router != null) {
      router.go('/settings');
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
      final accounts = _bankAccountControllers
          .map((c) => c.toBankAccount())
          .toList();
      await ref
          .read(preferencesStateProvider.notifier)
          .updateUserProfile(
            userName: _nameController.text.trim(),
            email: _emailController.text.trim(),
            phone: _phoneController.text.trim(),
            bankAccounts: accounts,
          );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Profile updated')));
        _goBack(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to update profile: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final UserPreferences prefs = ref.watch(preferencesStateProvider);
    final canSubmit = !_isSubmitting && _isFormValid();
    final previewInitials = _initialsFor(_nameController.text);

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Profile'),
        actions: [
          TextButton(
            key: const Key('profile_appbar_save_button'),
            onPressed: canSubmit ? _submit : null,
            child: const Text(AppStrings.save),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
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
              Center(
                child: Column(
                  children: [
                    AvatarBadge(initials: previewInitials, radius: 40),
                    const SizedBox(height: 8),
                    Text(
                      prefs.currencyLabelOrFallback,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (_errorMessage != null) ...[
                AppCard(
                  backgroundColor: AppColors.debtSurface(context),
                  borderSide: BorderSide(
                    color: AppColors.debtForeground(context),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(
                      color: AppColors.debtForeground(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                key: const Key('profile_name_field'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: 50,
                decoration: const InputDecoration(
                  labelText: 'Display Name *',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                  hintText: 'e.g. Alex',
                ),
                validator: _validateDisplayName,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('profile_email_field'),
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email Address (Optional)',
                  prefixIcon: Icon(Icons.email_outlined),
                  hintText: 'e.g. alex@example.com',
                ),
                validator: Validators.validateEmail,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('profile_phone_field'),
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Phone Number (Optional)',
                  prefixIcon: Icon(Icons.phone_outlined),
                  hintText: 'e.g. +1 555-0100',
                ),
                validator: Validators.validatePhone,
              ),
              const SizedBox(height: 20),
              BankAccountsEditor(
                controllers: _bankAccountControllers,
                onAddAccount: _addBankAccount,
                onRemoveAccount: _removeBankAccount,
                title: 'Your Bank Accounts (Optional)',
                subtitle: 'Store your bank name and account numbers for quick sharing when friends owe you.',
              ),
              const SizedBox(height: 28),
              AppButton(
                key: const Key('profile_save_button'),
                label: 'Save Profile',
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

extension on UserPreferences {
  String get currencyLabelOrFallback =>
      'Default Currency: $currencyCode ($currencySymbol)';
}
