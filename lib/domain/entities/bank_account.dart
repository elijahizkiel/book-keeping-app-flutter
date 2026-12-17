class BankAccount {
  final String id;
  final String bankName;
  final String accountNumber;

  const BankAccount({
    required this.id,
    required this.bankName,
    required this.accountNumber,
  });

  String get normalizedBankName => bankName.trim().toLowerCase();

  String get normalizedAccountNumber =>
      accountNumber.trim().replaceAll(RegExp(r'\s+'), '');

  BankAccount copyWith({String? id, String? bankName, String? accountNumber}) {
    return BankAccount(
      id: id ?? this.id,
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'bankName': bankName, 'accountNumber': accountNumber};
  }

  factory BankAccount.fromJson(Map<String, dynamic> json) {
    return BankAccount(
      id: json['id'] as String? ?? '',
      bankName: json['bankName'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BankAccount &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          bankName == other.bankName &&
          accountNumber == other.accountNumber;

  @override
  int get hashCode => id.hashCode ^ bankName.hashCode ^ accountNumber.hashCode;
}
