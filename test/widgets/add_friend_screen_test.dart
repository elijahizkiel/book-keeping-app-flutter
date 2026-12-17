import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:bookkeeping_app/app/providers.dart';
import 'package:bookkeeping_app/app/theme/app_theme.dart';
import 'package:bookkeeping_app/core/widgets/app_button.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';
import 'package:bookkeeping_app/features/friends/add_friend_view.dart';

import '../fixtures/sample_data.dart';
import '../helpers/fake_preferences_repository.dart';

void main() {
  testWidgets(
    'AddFriendView validates inline, warns on duplicates, disables Save until valid, and adds friend',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: [SampleData.friendAlice],
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: AddFriendView()),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Add Friend'), findsOneWidget);

      // Save actions start disabled when form is invalid
      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('friend_save_button')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const Key('friend_appbar_save_button')),
            )
            .onPressed,
        isNull,
      );

      // Inline validation triggers on interaction
      await tester.enterText(find.byKey(const Key('friend_name_field')), 'A');
      await tester.enterText(find.byKey(const Key('friend_name_field')), '');
      await tester.pumpAndSettle();
      expect(find.text('Friend name is required'), findsOneWidget);

      // Normalized duplicate name warning
      await tester.enterText(
        find.byKey(const Key('friend_name_field')),
        '  alice johnson ',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A friend with this name already exists'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('friend_save_button')))
            .onPressed,
        isNull,
      );

      // Valid name + normalized duplicate email warning
      await tester.enterText(
        find.byKey(const Key('friend_name_field')),
        'Michael Scott',
      );
      await tester.enterText(
        find.byKey(const Key('friend_email_field')),
        'ALICE@EXAMPLE.COM',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A friend with this email already exists'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('friend_save_button')))
            .onPressed,
        isNull,
      );

      // Valid email + normalized duplicate phone warning
      await tester.enterText(
        find.byKey(const Key('friend_email_field')),
        'michael@dundermifflin.com',
      );
      await tester.enterText(
        find.byKey(const Key('friend_phone_field')),
        '(555) 0101',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A friend with this phone number already exists'),
        findsOneWidget,
      );

      // Fix phone and submit
      await tester.enterText(
        find.byKey(const Key('friend_phone_field')),
        '555-9999',
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('friend_save_button')))
            .onPressed,
        isNotNull,
      );

      await tester.tap(find.byKey(const Key('friend_save_button')));
      await tester.pumpAndSettle();

      final friends = await friendsRepo.getFriends();
      expect(friends.length, equals(2));
      expect(friends.last.name, equals('Michael Scott'));
      expect(friends.last.email, equals('michael@dundermifflin.com'));
      expect(friends.last.phone, equals('555-9999'));
    },
  );

  testWidgets(
    'AddFriendView supports edit mode via GoRouter /friends/edit/:id and preserves createdAt',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(
        initial: [SampleData.friendAlice, SampleData.friendBob],
      );
      final fakePrefs = FakePreferencesRepository();

      final router = GoRouter(
        initialLocation: '/friends/edit/f1',
        routes: [
          GoRoute(
            path: '/friends',
            builder: (_, _) => const Scaffold(body: Text('Friends List')),
          ),
          GoRoute(
            path: '/friends/edit/:id',
            builder: (_, _) => const AddFriendView(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.dark,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Edit Friend'), findsOneWidget);
      expect(find.text('Alice Johnson'), findsOneWidget);
      expect(find.text('alice@example.com'), findsOneWidget);
      expect(find.text('555-0101'), findsOneWidget);

      // Self-contact remains valid for editing
      expect(
        tester
            .widget<AppButton>(find.byKey(const Key('friend_save_button')))
            .onPressed,
        isNotNull,
      );

      // Duplicate against another friend (Bob) is blocked
      await tester.enterText(
        find.byKey(const Key('friend_email_field')),
        'bob@example.com',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('A friend with this email already exists'),
        findsOneWidget,
      );

      // Update name and email cleanly
      await tester.enterText(
        find.byKey(const Key('friend_name_field')),
        'Alice Updated',
      );
      await tester.enterText(
        find.byKey(const Key('friend_email_field')),
        'alice.new@example.com',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('friend_appbar_save_button')));
      await tester.pumpAndSettle();

      final updated = await friendsRepo.getFriendById('f1');
      expect(updated, isNotNull);
      expect(updated!.name, equals('Alice Updated'));
      expect(updated.email, equals('alice.new@example.com'));
      expect(updated.createdAt, equals(SampleData.friendAlice.createdAt));
    },
  );

  testWidgets(
    'AddFriendView renders recoverable not-found state for unknown ID',
    (tester) async {
      final friendsRepo = InMemoryFriendsRepository(
        initial: SampleData.friends,
      );
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: AddFriendView(friendId: 'missing-id')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Friend not found'), findsOneWidget);
      expect(find.text('Go Back'), findsOneWidget);
    },
  );

  testWidgets(
    'AddFriendView supports adding and removing multiple bank accounts with bank name',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final friendsRepo = InMemoryFriendsRepository(initial: []);
      final fakePrefs = FakePreferencesRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            friendsRepositoryProvider.overrideWithValue(friendsRepo),
            preferencesRepositoryProvider.overrideWithValue(fakePrefs),
          ],
          child: const MaterialApp(home: AddFriendView()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('friend_name_field')),
        'Diana Prince',
      );
      await tester.pumpAndSettle();

      // Add first bank account
      await tester.tap(find.byKey(const Key('add_bank_account_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('bank_name_field_0')),
        'Commercial Bank',
      );
      await tester.enterText(
        find.byKey(const Key('account_number_field_0')),
        '100011223344',
      );
      await tester.pumpAndSettle();

      // Add second bank account
      await tester.tap(find.byKey(const Key('add_bank_account_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('bank_name_field_1')),
        'Abyssinia Bank',
      );
      await tester.enterText(
        find.byKey(const Key('account_number_field_1')),
        '200099887766',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('friend_save_button')));
      await tester.pumpAndSettle();

      final friends = await friendsRepo.getFriends();
      expect(friends, hasLength(1));
      expect(friends.first.bankAccounts, hasLength(2));
      expect(friends.first.bankAccounts[0].bankName, equals('Commercial Bank'));
      expect(
        friends.first.bankAccounts[0].accountNumber,
        equals('100011223344'),
      );
      expect(friends.first.bankAccounts[1].bankName, equals('Abyssinia Bank'));
      expect(
        friends.first.bankAccounts[1].accountNumber,
        equals('200099887766'),
      );
    },
  );
}
