import 'package:flutter/foundation.dart';
import 'package:bookkeeping_app/domain/entities/bank_account.dart';

class Friend {
  final String id;
  final String name;
  final String? email;
  final String? phone;
  final String? avatarUrl;
  final List<BankAccount> bankAccounts;
  final DateTime createdAt;

  const Friend({
    required this.id,
    required this.name,
    this.email,
    this.phone,
    this.avatarUrl,
    this.bankAccounts = const [],
    required this.createdAt,
  });

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  String get normalizedName => name.trim().toLowerCase();

  String? get normalizedEmail {
    final trimmed = email?.trim().toLowerCase();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  String? get normalizedPhone {
    if (phone == null) return null;
    final digits = phone!.replaceAll(RegExp(r'\D'), '');
    return digits.isEmpty ? null : digits;
  }

  Friend copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? avatarUrl,
    List<BankAccount>? bankAccounts,
    DateTime? createdAt,
  }) {
    return Friend(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      bankAccounts: bankAccounts ?? this.bankAccounts,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Friend &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          email == other.email &&
          phone == other.phone &&
          avatarUrl == other.avatarUrl &&
          listEquals(bankAccounts, other.bankAccounts);

  @override
  int get hashCode =>
      id.hashCode ^
      name.hashCode ^
      email.hashCode ^
      phone.hashCode ^
      avatarUrl.hashCode ^
      Object.hashAll(bankAccounts);
}
