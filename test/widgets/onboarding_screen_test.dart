import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/domain/entities/user_preferences.dart';
import 'package:bookkeeping_app/features/onboarding/onboarding_view.dart';

import '../helpers/fake_preferences_repository.dart';

GoRouter _buildOnboardingRouter({String initialLocation = '/onboarding'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingView(),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) =>
            const Scaffold(body: Text('Dashboard Page')),
      ),
      GoRoute(
        path: '/friends/new',
        builder: (context, state) =>
            const Scaffold(body: Text('Add Friend Page')),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => context.push('/onboarding'),
              child: const Text('Replay Onboarding'),
            ),
          ),
        ),
      ),
    ],
  );
}

Future<void> _pumpOnboarding(
  WidgetTester tester, {
  required FakePreferencesRepository fakePrefs,
  String initialLocation = '/onboarding',
}) async {
  final router = _buildOnboardingRouter(initialLocation: initialLocation);
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [preferencesRepositoryProvider.overrideWithValue(fakePrefs)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'OnboardingView renders 3-step flow and supports forward and back navigation',
    (tester) async {
      final fakePrefs = FakePreferencesRepository();
      await _pumpOnboarding(tester, fakePrefs: fakePrefs);

      // Step 1: Feature highlights
      expect(find.text('Step 1 of 3'), findsOneWidget);
      expect(find.text('Track Debts & Credits Easily'), findsOneWidget);
      expect(find.text('Owed to you'), findsOneWidget);
      expect(find.text('You owe'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);

      // Advance to Step 2
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 3'), findsOneWidget);
      expect(find.text('Your Privacy Comes First'), findsOneWidget);
      expect(find.text('Acknowledge & Continue'), findsOneWidget);
      expect(find.text('Maybe Later'), findsOneWidget);

      // Go back to Step 1
      await tester.tap(find.byTooltip('Previous step'));
      await tester.pumpAndSettle();
      expect(find.text('Track Debts & Credits Easily'), findsOneWidget);

      // Advance to Step 2, then Step 3 via Maybe Later
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maybe Later'));
      await tester.pumpAndSettle();

      expect(find.text('Step 3 of 3'), findsOneWidget);
      expect(find.text("Let's Get Started!"), findsOneWidget);
      expect(find.text('Add Your First Friend'), findsOneWidget);
      expect(find.text('Skip for now'), findsOneWidget);
    },
  );

  testWidgets(
    'Step 2 Acknowledge & Continue sets storage acknowledgement and advances',
    (tester) async {
      final fakePrefs = FakePreferencesRepository();
      await _pumpOnboarding(tester, fakePrefs: fakePrefs);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Acknowledge & Continue'));
      await tester.pumpAndSettle();

      expect(find.text("Let's Get Started!"), findsOneWidget);
      final saved = await fakePrefs.getPreferences();
      expect(saved.localStoragePermissionAcknowledged, isTrue);

      // Returning to Step 2 reflects acknowledged state
      await tester.tap(find.byTooltip('Previous step'));
      await tester.pumpAndSettle();
      expect(find.text('Local storage acknowledged'), findsOneWidget);
    },
  );

  testWidgets(
    'Step 2 Maybe Later advances cleanly without setting storage acknowledgement',
    (tester) async {
      final fakePrefs = FakePreferencesRepository();
      await _pumpOnboarding(tester, fakePrefs: fakePrefs);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Maybe Later'));
      await tester.pumpAndSettle();

      expect(find.text("Let's Get Started!"), findsOneWidget);
      final saved = await fakePrefs.getPreferences();
      expect(saved.localStoragePermissionAcknowledged, isFalse);
    },
  );

  testWidgets(
    'Step 3 name entry + Add Your First Friend persists onboarding and navigates to /friends/new',
    (tester) async {
      final fakePrefs = FakePreferencesRepository();
      await _pumpOnboarding(tester, fakePrefs: fakePrefs);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maybe Later'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), 'Alex Rivera');
      await tester.tap(find.text('Add Your First Friend'));
      await tester.pumpAndSettle();

      expect(find.text('Add Friend Page'), findsOneWidget);
      final saved = await fakePrefs.getPreferences();
      expect(saved.hasCompletedOnboarding, isTrue);
      expect(saved.userName, 'Alex Rivera');
    },
  );

  testWidgets(
    'Step 3 Skip for now persists onboarding and navigates to /dashboard',
    (tester) async {
      final fakePrefs = FakePreferencesRepository();
      await _pumpOnboarding(tester, fakePrefs: fakePrefs);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maybe Later'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Page'), findsOneWidget);
      final saved = await fakePrefs.getPreferences();
      expect(saved.hasCompletedOnboarding, isTrue);
    },
  );

  testWidgets(
    'Top-right Skip completes onboarding and navigates to /dashboard',
    (tester) async {
      final fakePrefs = FakePreferencesRepository();
      await _pumpOnboarding(tester, fakePrefs: fakePrefs);

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Page'), findsOneWidget);
      final saved = await fakePrefs.getPreferences();
      expect(saved.hasCompletedOnboarding, isTrue);
    },
  );

  testWidgets(
    'Replay mode pre-populates existing userName and pops cleanly without wiping userName',
    (tester) async {
      final fakePrefs = FakePreferencesRepository(
        const UserPreferences(hasCompletedOnboarding: true, userName: 'Jordan'),
      );
      await _pumpOnboarding(
        tester,
        fakePrefs: fakePrefs,
        initialLocation: '/settings',
      );

      // Push onboarding from settings (replay mode)
      await tester.tap(find.text('Replay Onboarding'));
      await tester.pumpAndSettle();

      expect(find.text('Track Debts & Credits Easily'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Maybe Later'));
      await tester.pumpAndSettle();

      // Pre-populated name field
      final field = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(field.controller?.text, 'Jordan');

      // Complete with Skip for now -> pops back to /settings
      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();

      expect(find.text('Replay Onboarding'), findsOneWidget);
      final afterSkipForNow = await fakePrefs.getPreferences();
      expect(afterSkipForNow.hasCompletedOnboarding, isTrue);
      expect(afterSkipForNow.userName, 'Jordan');

      // Replay again and tap top-right Skip -> also pops cleanly without wiping
      await tester.tap(find.text('Replay Onboarding'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(find.text('Replay Onboarding'), findsOneWidget);
      final afterTopSkip = await fakePrefs.getPreferences();
      expect(afterTopSkip.hasCompletedOnboarding, isTrue);
      expect(afterTopSkip.userName, 'Jordan');
    },
  );
}
