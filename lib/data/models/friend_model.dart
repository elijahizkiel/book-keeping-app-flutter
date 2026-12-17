import 'package:bookkeeping_app/domain/entities/bank_account.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';

class FriendModel {
  static Map<String, dynamic> toJson(Friend friend) {
    return {
      'id': friend.id,
      'name': friend.name,
      'email': friend.email,
      'phone': friend.phone,
      'avatarUrl': friend.avatarUrl,
      'bankAccounts': friend.bankAccounts.map((a) => a.toJson()).toList(),
      'createdAt': friend.createdAt.toIso8601String(),
    };
  }

  static Friend fromJson(Map<String, dynamic> json) {
    final rawAccounts = json['bankAccounts'];
    final bankAccounts = <BankAccount>[];
    if (rawAccounts is List) {
      for (final item in rawAccounts) {
        if (item is Map<String, dynamic>) {
          bankAccounts.add(BankAccount.fromJson(item));
        } else if (item is Map) {
          bankAccounts.add(
            BankAccount.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    return Friend(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      bankAccounts: bankAccounts,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
