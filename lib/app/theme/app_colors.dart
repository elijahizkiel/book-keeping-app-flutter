import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Brand
  static const Color primary = Color(0xFF4CAE4F); // Brand green
  static const Color primaryDark = Color(0xFF388E3C);
  static const Color primaryLight = Color(0xFFC8E6C9);

  // Financial Semantics
  static const Color debt = Color(0xFFF44336); // Red - You owe
  static const Color debtLight = Color(0xFFFFEBEE);
  static const Color debtDarkSurface = Color(0xFF2C1818);
  static const Color debtOnLight = Color(0xFFD32F2F);
  static const Color debtOnDark = Color(0xFFFF8A80);

  static const Color credit = Color(0xFF4CAE4F); // Green - Owed to you
  static const Color creditLight = Color(0xFFE8F5E9);
  static const Color creditDarkSurface = Color(0xFF182C1A);
  static const Color creditOnLight = Color(0xFF2E7D32);
  static const Color creditOnDark = Color(0xFF81C784);

  // Light Theme Neutrals
  static const Color lightBackground = Color(0xFFF6F7F6);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFFFFFFF);
  static const Color lightTextPrimary = Color(0xFF1B1B1B);
  static const Color lightTextSecondary = Color(0xFF757575);
  static const Color lightBorder = Color(0xFFE0E0E0);
  static const Color neutralSurfaceLight = Color(0xFFF0F2F0);

  // Dark Theme Neutrals
  static const Color darkBackground = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF1E1E1E);
  static const Color darkSurfaceElevated = Color(0xFF2A2A2A);
  static const Color darkTextPrimary = Color(0xFFF5F5F5);
  static const Color darkTextSecondary = Color(0xFFA0A0A0);
  static const Color darkBorder = Color(0xFF2C2C2C);
  static const Color neutralSurfaceDark = Color(0xFF252525);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color textPrimary(BuildContext context) =>
      isDark(context) ? darkTextPrimary : lightTextPrimary;

  static Color textSecondary(BuildContext context) =>
      isDark(context) ? darkTextSecondary : lightTextSecondary;

  static Color cardSurface(BuildContext context) =>
      isDark(context) ? darkSurface : lightSurface;

  static Color surfaceElevated(BuildContext context) =>
      isDark(context) ? darkSurfaceElevated : lightSurfaceElevated;

  static Color cardBorder(BuildContext context) =>
      isDark(context) ? darkBorder : lightBorder;

  static Color neutralSurface(BuildContext context) =>
      isDark(context) ? neutralSurfaceDark : neutralSurfaceLight;

  static Color debtSurface(BuildContext context) =>
      isDark(context) ? debtDarkSurface : debtLight;

  static Color creditSurface(BuildContext context) =>
      isDark(context) ? creditDarkSurface : creditLight;

  static Color debtForeground(BuildContext context) =>
      isDark(context) ? debtOnDark : debtOnLight;

  static Color creditForeground(BuildContext context) =>
      isDark(context) ? creditOnDark : creditOnLight;
}

extension AppColorsBuildContext on BuildContext {
  bool get isDarkMode => AppColors.isDark(this);
}
