import 'package:bookkeeping_app/domain/entities/transaction.dart';

class TransactionModel {
  static Map<String, dynamic> toJson(Transaction tx) {
    return {
      'id': tx.id,
      'friendId': tx.friendId,
      'description': tx.description,
      'amountMinor': tx.amountMinor,
      'direction': tx.direction.index,
      'status': tx.status.index,
      'category': tx.category,
      'currencyCode': tx.currencyCode,
      'currencySymbol': tx.currencySymbol,
      'date': tx.date.toIso8601String(),
      'notes': tx.notes,
      'createdAt': tx.createdAt.toIso8601String(),
      'updatedAt': tx.updatedAt?.toIso8601String(),
    };
  }

  static Transaction fromJson(Map<String, dynamic> json) {
    final directionIndex = (json['direction'] as int).clamp(
      0,
      TransactionDirection.values.length - 1,
    );
    final statusIndex = (json['status'] as int).clamp(
      0,
      SettlementStatus.values.length - 1,
    );
    final updatedAtRaw = json['updatedAt'] as String?;

    return Transaction(
      id: json['id'] as String,
      friendId: json['friendId'] as String,
      description: json['description'] as String,
      amountMinor: json['amountMinor'] as int,
      direction: TransactionDirection.values[directionIndex],
      status: SettlementStatus.values[statusIndex],
      category: json['category'] as String? ?? 'General',
      currencyCode: json['currencyCode'] as String?,
      currencySymbol: json['currencySymbol'] as String?,
      date: DateTime.parse(json['date'] as String),
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: updatedAtRaw != null ? DateTime.parse(updatedAtRaw) : null,
    );
  }
}
