import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/features/splash/splash_view.dart';

import '../helpers/fake_preferences_repository.dart';

GoRouter _buildSplashRouter() {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashView()),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) =>
            const Scaffold(body: Text('Onboarding Page')),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) =>
            const Scaffold(body: Text('Dashboard Page')),
      ),
    ],
  );
}

void main() {
  testWidgets('SplashView displays app branding and redirects correctly', (
    tester,
  ) async {
    final fakePrefs = FakePreferencesRepository();
    final router = _buildSplashRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [preferencesRepositoryProvider.overrideWithValue(fakePrefs)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    expect(find.text('BookKeeping'), findsOneWidget);
    expect(find.text('Track debts & split expenses easily'), findsOneWidget);
    expect(find.byIcon(Icons.account_balance_wallet), findsOneWidget);

    // Let the 300ms redirect timer tick
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    // Verify redirected to onboarding for new user
    expect(find.text('Onboarding Page'), findsOneWidget);
  });

  testWidgets(
    'SplashView routes to /dashboard when hasCompletedOnboarding is true',
    (tester) async {
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true),
      );
      final router = _buildSplashRouter();
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );

      expect(find.text('BookKeeping'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Page'), findsOneWidget);
    },
  );

  testWidgets('SplashView renders in dark theme without errors', (
    tester,
  ) async {
    final fakePrefs = FakePreferencesRepository();
    final router = _buildSplashRouter();
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [preferencesRepositoryProvider.overrideWithValue(fakePrefs)],
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          routerConfig: router,
        ),
      ),
    );

    expect(find.text('BookKeeping'), findsOneWidget);
    expect(find.text('Track debts & split expenses easily'), findsOneWidget);
    expect(find.byIcon(Icons.account_balance_wallet), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('Onboarding Page'), findsOneWidget);
  });

  testWidgets(
    'SplashView completes reduced-motion mode without pumpAndSettle timeout',
    (tester) async {
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true),
      );
      final router = _buildSplashRouter();
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            builder: (context, child) {
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              );
            },
          ),
        ),
      );

      expect(find.text('BookKeeping'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Page'), findsOneWidget);
    },
  );
}
