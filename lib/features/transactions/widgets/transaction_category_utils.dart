import 'package:flutter/material.dart';
import 'package:bookkeeping_app/app/theme/app_colors.dart';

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
    'Health',
    'Rent & Housing',
    'Gifts',
    'General',
  ];

  static IconData iconFor(String category) {
    final normalized = category.trim().toLowerCase();
    switch (normalized) {
      case 'food':
        return Icons.fastfood_outlined;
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
        return Icons.bolt_outlined;
      case 'health':
        return Icons.local_hospital_outlined;
      case 'rent & housing':
        return Icons.home_outlined;
      case 'gifts':
        return Icons.card_giftcard_outlined;
      case 'general':
        return Icons.category_outlined;
    }

    if (normalized.contains('food') ||
        normalized.contains('drink') ||
        normalized.contains('dinner') ||
        normalized.contains('lunch') ||
        normalized.contains('coffee')) {
      return Icons.restaurant_outlined;
    }
    if (normalized.contains('grocer')) {
      return Icons.local_grocery_store_outlined;
    }
    if (normalized.contains('shop')) {
      return Icons.shopping_bag_outlined;
    }
    if (normalized.contains('travel') ||
        normalized.contains('uber') ||
        normalized.contains('taxi') ||
        normalized.contains('ride') ||
        normalized.contains('gas')) {
      return Icons.directions_car_outlined;
    }
    if (normalized.contains('movie') || normalized.contains('entertain')) {
      return Icons.movie_outlined;
    }
    if (normalized.contains('bill') || normalized.contains('util')) {
      return Icons.bolt_outlined;
    }
    if (normalized.contains('health') || normalized.contains('med')) {
      return Icons.local_hospital_outlined;
    }
    if (normalized.contains('rent') || normalized.contains('hous')) {
      return Icons.home_outlined;
    }
    if (normalized.contains('gift')) {
      return Icons.card_giftcard_outlined;
    }
    return Icons.category_outlined;
  }

  static Color colorFor(String category, BuildContext context) {
    final isDark = AppColors.isDark(context);
    final normalized = category.trim().toLowerCase();
    switch (normalized) {
      case 'food':
      case 'food & drinks':
        return isDark ? const Color(0xFFFFB74D) : const Color(0xFFE65100);
      case 'shopping':
        return isDark ? const Color(0xFFF06292) : const Color(0xFFC2185B);
      case 'entertainment':
        return isDark ? const Color(0xFFBA68C8) : const Color(0xFF7B1FA2);
      case 'travel':
        return isDark ? const Color(0xFF64B5F6) : const Color(0xFF1565C0);
      case 'groceries':
        return isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32);
      case 'bills & utilities':
        return isDark ? const Color(0xFFFFD54F) : const Color(0xFFF57F17);
      case 'health':
        return isDark ? const Color(0xFFE57373) : const Color(0xFFC62828);
      case 'rent & housing':
        return isDark ? const Color(0xFF4DB6AC) : const Color(0xFF00695C);
      case 'gifts':
        return isDark ? const Color(0xFFFF8A65) : const Color(0xFFD84315);
      default:
        return isDark ? AppColors.primaryLight : AppColors.primaryDark;
    }
  }
}
