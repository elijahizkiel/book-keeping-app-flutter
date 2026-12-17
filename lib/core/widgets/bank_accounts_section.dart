import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';
import 'package:bookkeeping_app/core/utils/validators.dart';
import 'package:bookkeeping_app/core/widgets/app_card.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';

class BankAccountControllers {
  final String id;
  final TextEditingController bankNameController;
  final TextEditingController accountNumberController;

  BankAccountControllers({
    String? id,
    String bankName = '',
    String accountNumber = '',
  }) : id = id ?? const Uuid().v4(),
       bankNameController = TextEditingController(text: bankName),
       accountNumberController = TextEditingController(text: accountNumber);

  factory BankAccountControllers.fromAccount(BankAccount account) {
    return BankAccountControllers(
      id: account.id.isEmpty ? const Uuid().v4() : account.id,
      bankName: account.bankName,
      accountNumber: account.accountNumber,
    );
  }

  BankAccount toBankAccount() {
    return BankAccount(
      id: id,
      bankName: bankNameController.text.trim(),
      accountNumber: accountNumberController.text.trim(),
    );
  }

  void dispose() {
    bankNameController.dispose();
    accountNumberController.dispose();
  }
}

class BankAccountsEditor extends StatelessWidget {
  final List<BankAccountControllers> controllers;
  final VoidCallback onAddAccount;
  final ValueChanged<int> onRemoveAccount;
  final String title;
  final String subtitle;

  const BankAccountsEditor({
    super.key,
    required this.controllers,
    required this.onAddAccount,
    required this.onRemoveAccount,
    this.title = 'Bank Accounts (Optional)',
    this.subtitle =
        'Add one or more bank accounts with bank name for easier settlements.',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary(context),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary(context),
          ),
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < controllers.length; i++) ...[
          AppCard(
            key: Key('bank_account_card_$i'),
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.account_balance_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Bank Account ${i + 1}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary(context),
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('bank_account_remove_$i'),
                      tooltip: 'Remove bank account ${i + 1}',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.debtForeground(context),
                      ),
                      onPressed: () => onRemoveAccount(i),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: Key('bank_name_field_$i'),
                  controller: controllers[i].bankNameController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Bank Name *',
                    prefixIcon: Icon(Icons.account_balance_rounded),
                    hintText: 'e.g. Chase, Commercial Bank',
                  ),
                  validator: Validators.validateBankName,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: Key('account_number_field_$i'),
                  controller: controllers[i].accountNumberController,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Account Number *',
                    prefixIcon: Icon(Icons.numbers_rounded),
                    hintText: 'e.g. 100023456789',
                  ),
                  validator: Validators.validateAccountNumber,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: OutlinedButton.icon(
              key: const Key('add_bank_account_button'),
              onPressed: onAddAccount,
              icon: const Icon(Icons.add_card_rounded),
              label: Text(
                controllers.isEmpty
                    ? 'Add Bank Account'
                    : 'Add Another Bank Account',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class BankAccountsCard extends StatelessWidget {
  final List<BankAccount> accounts;
  final String title;
  final String? subtitle;

  const BankAccountsCard({
    super.key,
    required this.accounts,
    this.title = 'Settlement Bank Accounts',
    this.subtitle,
  });

  Future<void> _copyAccountNumber(
    BuildContext context,
    BankAccount account,
  ) async {
    await Clipboard.setData(ClipboardData(text: account.accountNumber));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied ${account.bankName} account number')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (accounts.isEmpty) return const SizedBox.shrink();

    return AppCard(
      key: const Key('bank_accounts_display_card'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_rounded,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary(context),
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary(context),
              ),
            ),
          ],
          const SizedBox(height: 10),
          for (int i = 0; i < accounts.length; i++) ...[
            if (i > 0) const Divider(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        accounts[i].bankName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        accounts[i].accountNumber,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('copy_bank_account_$i'),
                  tooltip: 'Copy ${accounts[i].bankName} account number',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  onPressed: () => _copyAccountNumber(context, accounts[i]),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
