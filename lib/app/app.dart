import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/router.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';

class BookkeepingApp extends ConsumerWidget {
  const BookkeepingApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final prefs = ref.watch(preferencesStateProvider);

    final themeMode = switch (prefs.themePreference) {
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
      AppThemePreference.system => ThemeMode.system,
    };

    final localeCode =
        AppStrings.supportedLanguages.containsKey(prefs.localeCode)
        ? prefs.localeCode
        : 'en';

    return MaterialApp.router(
      title: AppStrings.appName,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      locale: Locale(localeCode),
      supportedLocales: AppStrings.supportedLanguages.keys
          .map(Locale.new)
          .toList(),
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
