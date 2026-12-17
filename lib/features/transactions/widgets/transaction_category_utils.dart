import 'package:flutter/material.dart';

class TransactionCategoryUtils {
  TransactionCategoryUtils._();

  static const List<String> defaultCategories = [
    'Food',
    'Food & Drinks',
    'Shopping',
    'Entertainment',
    'Travel',
    'Groceries',
    'Bills & Utilities',
    'General',
  ];

  static IconData iconFor(String category) {
    switch (category.trim().toLowerCase()) {
      case 'food':
      case 'food & drinks':
        return Icons.restaurant_outlined;
      case 'shopping':
        return Icons.shopping_bag_outlined;
      case 'entertainment':
        return Icons.movie_outlined;
      case 'travel':
        return Icons.directions_car_outlined;
      case 'groceries':
        return Icons.local_grocery_store_outlined;
      case 'bills & utilities':
        return Icons.receipt_outlined;
      default:
        return Icons.receipt_long_outlined;
    }
  }
}
