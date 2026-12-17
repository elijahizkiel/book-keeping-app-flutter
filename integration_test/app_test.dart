import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:bookkeeping_app/app/router.dart';
import 'package:bookkeeping_app/core/constants/app_strings.dart';
import 'package:bookkeeping_app/data/services/data_export_service.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/entities/transaction.dart';
import 'package:bookkeeping_app/features/settings/settings_view.dart';

import 'helpers/test_harness.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Bookkeeping App E2E Journeys', () {
    testWidgets(
      '1. Fresh launch Splash -> 3-step Onboarding -> Display Name -> Add Your First Friend & deep-link guard -> Dashboard (and Skip path)',
      (tester) async {
        final session = await E2eHarness.createSession();
        await E2eHarness.launchApp(tester, session);

        // Fresh launch routes to Step 1 of Onboarding.
        expect(find.text('Track Debts & Credits Easily'), findsOneWidget);
        expect(find.text('Step 1 of 3'), findsOneWidget);

        // Deep-link redirect guard: shell routes redirect back to /onboarding while !hasCompletedOnboarding.
        final element = tester.element(find.byType(Scaffold).first);
        final container = ProviderScope.containerOf(element);
        final router = container.read(routerProvider);
        for (final guardedRoute in [
          '/dashboard',
          '/transactions',
          '/friends',
          '/settings',
        ]) {
          router.go(guardedRoute);
          await tester.pumpAndSettle();
          expect(
            find.text('Track Debts & Credits Easily'),
            findsOneWidget,
            reason: '$guardedRoute should redirect to /onboarding before setup',
          );
        }

        // Step 1 -> Step 2 (Privacy)
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.text('Your Privacy Comes First'), findsOneWidget);
        expect(find.text('Step 2 of 3'), findsOneWidget);

        // Step 2 -> Step 3 (Initial Setup)
        await tester.tap(find.text('Acknowledge & Continue'));
        await tester.pumpAndSettle();
        expect(find.text("Let's Get Started!"), findsOneWidget);
        expect(find.text('Step 3 of 3'), findsOneWidget);

        // Enter Display Name and tap Add Your First Friend
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Your Name (Optional)'),
          'Alex',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Add Your First Friend'));
        await tester.pumpAndSettle();

        // Lands on Add Friend screen (/friends/new) with onboarding already persisted
        expect(find.text('Add Friend'), findsWidgets);
        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          'Jordan Lee',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('friend_save_button')));
        await tester.pumpAndSettle();

        // Pops back to Dashboard with display name and zero balance
        expect(find.text('Financial Overview'), findsOneWidget);
        expect(find.text('Hello, Alex'), findsOneWidget);
        expect(find.text('Settled Up'), findsOneWidget);
        expect(find.text('\$0.00'), findsWidgets);

        final savedPrefs = await session.prefsRepo.getPreferences();
        expect(savedPrefs.hasCompletedOnboarding, isTrue);
        expect(savedPrefs.localStoragePermissionAcknowledged, isTrue);
        expect(savedPrefs.userName, equals('Alex'));
        expect((await session.friendsRepo.getFriends()).length, equals(1));

        // Skip-for-now path on fresh session
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        final skipSession = await E2eHarness.createSession();
        await E2eHarness.launchApp(tester, skipSession);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Maybe Later'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Skip for now'));
        await tester.pumpAndSettle();

        expect(find.text('Financial Overview'), findsOneWidget);
        expect(
          (await skipSession.prefsRepo.getPreferences()).hasCompletedOnboarding,
          isTrue,
        );
      },
    );

    testWidgets(
      '2. Add Friend -> Edit Friend -> Duplicate rejection (name/email/phone) -> Friends A-Z list & search',
      (tester) async {
        final session = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
        );
        await E2eHarness.launchApp(tester, session);

        await E2eHarness.tapNavTab(tester, 'Friends');
        expect(find.text('No Friends Added'), findsOneWidget);

        // Add Zara first
        await tester.tap(find.byKey(const Key('friends_add_fab')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          'Zara Vance',
        );
        await tester.enterText(
          find.byKey(const Key('friend_email_field')),
          'zara@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('friend_phone_field')),
          '+1 555-0102',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('friend_save_button')));
        await tester.pumpAndSettle();
        // Allow the floating SnackBar (4s) to dismiss before tapping the bottom-right FAB.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('friends_add_fab')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          'Alice Walker',
        );
        await tester.enterText(
          find.byKey(const Key('friend_email_field')),
          'alice@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('friend_phone_field')),
          '+1 555-0101',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('friend_save_button')));
        await tester.pumpAndSettle();
        // Allow the floating SnackBar (4s) to dismiss before tapping the bottom-right FAB.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        expect(find.text('A'), findsOneWidget);
        expect(find.text('Z'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Alice Walker')).dy,
          lessThan(tester.getTopLeft(find.text('Zara Vance')).dy),
        );

        // Duplicate name, email, phone validation blocks saving
        await tester.tap(find.byKey(const Key('friends_add_fab')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          ' alice walker ',
        );
        await tester.pumpAndSettle();
        expect(
          find.text('A friend with this name already exists'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<ElevatedButton>(
                find.descendant(
                  of: find.byKey(const Key('friend_save_button')),
                  matching: find.byType(ElevatedButton),
                ),
              )
              .onPressed,
          isNull,
        );

        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          'Bob Unique',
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

        await tester.enterText(find.byKey(const Key('friend_email_field')), '');
        await tester.enterText(
          find.byKey(const Key('friend_phone_field')),
          '15550101',
        );
        await tester.pumpAndSettle();
        expect(
          find.text('A friend with this phone number already exists'),
          findsOneWidget,
        );

        // Cancel back to Friends list
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Edit Alice Walker -> Alice Smith via FriendDetail menu
        await tester.tap(find.text('Alice Walker'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('friend_detail_menu_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit Friend'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          'Alice Smith',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('friend_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('Alice Smith'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Alice Smith'), findsOneWidget);

        // Search by email filters to Zara only, then clear restores both
        await tester.enterText(
          find.byKey(const Key('friends_search_field')),
          'zara@example.com',
        );
        await tester.pumpAndSettle();
        expect(find.text('Zara Vance'), findsOneWidget);
        expect(find.text('Alice Smith'), findsNothing);

        await tester.tap(find.byKey(const Key('friends_search_clear_button')));
        await tester.pumpAndSettle();
        expect(find.text('Alice Smith'), findsOneWidget);
        expect(find.text('Zara Vance'), findsOneWidget);
      },
    );

    testWidgets(
      '3. Create Debt & Credit -> Dashboard & Friend balances -> Transactions filter/search isolation (B1)',
      (tester) async {
        final alice = Friend(
          id: 'f_alice',
          name: 'Alice Johnson',
          createdAt: DateTime(2026, 1, 1),
        );
        final bob = Friend(
          id: 'f_bob',
          name: 'Bob Smith',
          createdAt: DateTime(2026, 1, 2),
        );
        final session = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
          seedFriends: [alice, bob],
        );
        await E2eHarness.launchApp(tester, session);

        // Create Credit (Owed to you) $50.00 for Alice
        await tester.tap(find.byKey(const Key('dashboard_add_expense_action')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('tx_friend_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Alice Johnson').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('tx_amount_field')),
          '50.00',
        );
        await tester.enterText(
          find.byKey(const Key('tx_description_field')),
          'Italian Dinner',
        );
        await tester.enterText(
          find.byKey(const Key('tx_notes_field')),
          'Friday split',
        );
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_save_button')),
        );

        // Create Debt (I owe) $20.00 for Bob
        await tester.tap(find.byKey(const Key('dashboard_add_fab')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('I owe (-)'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('tx_friend_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bob Smith').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('tx_amount_field')),
          '20.00',
        );
        await tester.enterText(
          find.byKey(const Key('tx_description_field')),
          'Airport Uber',
        );
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_save_button')),
        );

        // Dashboard reflects +$30.00 net, $50.00 owed to you, and You owe hidden until toggled
        expect(find.text('You Are Owed Net'), findsOneWidget);
        expect(find.text('+\$30.00'), findsOneWidget);
        expect(find.text('\$50.00'), findsWidgets);
        await tester.tap(
          find.byKey(const Key('dashboard_toggle_debt_visibility')),
        );
        await tester.pumpAndSettle();
        expect(find.text('\$20.00'), findsWidgets);

        // Filter Transactions to 'I owe' + search 'Uber' (B1 isolation check)
        await E2eHarness.tapNavTab(tester, 'Transactions');
        await tester.tap(find.widgetWithText(ChoiceChip, 'I owe'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('tx_search_field')),
          'Uber',
        );
        await tester.pumpAndSettle();

        expect(find.text('Airport Uber'), findsOneWidget);
        expect(find.text('Italian Dinner'), findsNothing);
        // Filtered footer bar reflects filtered view ($20 owe, $0 owed)
        expect(find.text('\$20.00'), findsWidgets);
        expect(find.text('\$0.00'), findsOneWidget);

        // Dashboard totals must remain invariant under Transactions filters
        await E2eHarness.tapNavTab(tester, 'Home');
        expect(find.text('+\$30.00'), findsOneWidget);
        expect(find.text('\$50.00'), findsWidgets);
        expect(find.text('\$20.00'), findsWidgets);

        // Friends & Friend Detail balances must also remain invariant
        await E2eHarness.tapNavTab(tester, 'Friends');
        expect(find.text('Owed to you \$50.00'), findsOneWidget);
        expect(find.text('You owe \$20.00'), findsOneWidget);

        await tester.tap(find.text('Alice Johnson'));
        await tester.pumpAndSettle();
        expect(find.text('Alice Johnson owes you'), findsOneWidget);
        expect(find.text('\$50.00'), findsOneWidget);
        expect(find.text('Italian Dinner'), findsOneWidget);
      },
    );

    testWidgets(
      '4. Edit Transaction (preserves createdAt & status) -> Delete Transaction with ConfirmDialog cancel + confirm',
      (tester) async {
        final originalCreatedAt = DateTime(2026, 5, 1, 10, 0);
        final alice = Friend(
          id: 'f_alice',
          name: 'Alice Johnson',
          createdAt: DateTime(2026, 1, 1),
        );
        final originalTx = Transaction(
          id: 'tx_edit_1',
          friendId: 'f_alice',
          description: 'Team Lunch',
          amountMinor: 4000,
          direction: TransactionDirection.owedToUser,
          status: SettlementStatus.pending,
          category: 'Food & Drinks',
          date: DateTime(2026, 5, 1, 12, 30),
          notes: 'Initial note',
          createdAt: originalCreatedAt,
        );
        final session = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
          seedFriends: [alice],
          seedTransactions: [originalTx],
        );
        await E2eHarness.launchApp(tester, session);

        // Open Transaction Detail from Dashboard Recent Activity
        await tester.tap(find.text('Team Lunch'));
        await tester.pumpAndSettle();
        expect(find.text('\$40.00'), findsOneWidget);

        // Edit Transaction
        await tester.tap(find.byKey(const Key('tx_detail_edit_icon')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('tx_amount_field')),
          '75.50',
        );
        await tester.enterText(
          find.byKey(const Key('tx_description_field')),
          'Team Lunch Updated',
        );
        await tester.enterText(
          find.byKey(const Key('tx_notes_field')),
          'Tip included',
        );
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_save_button')),
        );

        // Verify updated UI & persisted invariants (createdAt + status preserved)
        expect(find.text('\$75.50'), findsOneWidget);
        expect(find.text('Team Lunch Updated'), findsOneWidget);
        expect(find.text('Tip included'), findsOneWidget);

        final updated = await session.transactionsRepo.getTransactionById(
          'tx_edit_1',
        );
        expect(updated, isNotNull);
        expect(updated!.amountMinor, equals(7550));
        expect(updated.description, equals('Team Lunch Updated'));
        expect(updated.notes, equals('Tip included'));
        expect(updated.createdAt, equals(originalCreatedAt));
        expect(updated.status, equals(SettlementStatus.pending));
        expect(updated.updatedAt, isNotNull);

        // Delete with Cancel keeps transaction
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_detail_delete_button')),
        );
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete Transaction'),
          ),
          findsOneWidget,
        );
        await E2eHarness.tapDialogButton(tester, AppStrings.cancel);
        expect(
          await session.transactionsRepo.getTransactionById('tx_edit_1'),
          isNotNull,
        );

        // Delete with Confirm removes transaction and updates Dashboard
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_detail_delete_button')),
        );
        await E2eHarness.tapDialogButton(tester, AppStrings.delete);
        expect(find.text('Transaction deleted'), findsOneWidget);
        expect(await session.transactionsRepo.getTransactions(), isEmpty);
        expect(find.text('Financial Overview'), findsOneWidget);
        expect(find.text('Settled Up'), findsOneWidget);
      },
    );

    testWidgets(
      '5. Settle single -> Unsettle (Mark as Active) -> Settle All on Friend Detail -> Delete Friend cascade',
      (tester) async {
        final alice = Friend(
          id: 'f_alice',
          name: 'Alice Johnson',
          createdAt: DateTime(2026, 1, 1),
        );
        final bob = Friend(
          id: 'f_bob',
          name: 'Bob Smith',
          createdAt: DateTime(2026, 1, 2),
        );
        final tx1 = Transaction(
          id: 'tx_a1',
          friendId: 'f_alice',
          description: 'Concert Tickets',
          amountMinor: 4000,
          direction: TransactionDirection.owedToUser,
          date: DateTime(2026, 6, 1),
          createdAt: DateTime(2026, 6, 1),
        );
        final tx2 = Transaction(
          id: 'tx_a2',
          friendId: 'f_alice',
          description: 'Snacks',
          amountMinor: 1000,
          direction: TransactionDirection.owes,
          date: DateTime(2026, 6, 2),
          createdAt: DateTime(2026, 6, 2),
        );
        final tx3 = Transaction(
          id: 'tx_b1',
          friendId: 'f_bob',
          description: 'Parking',
          amountMinor: 2500,
          direction: TransactionDirection.owedToUser,
          date: DateTime(2026, 6, 3),
          createdAt: DateTime(2026, 6, 3),
        );

        final session = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
          seedFriends: [alice, bob],
          seedTransactions: [tx1, tx2, tx3],
        );
        await E2eHarness.launchApp(tester, session);

        // Initial Dashboard net: +40 - 10 + 25 = +$55.00
        expect(find.text('+\$55.00'), findsOneWidget);

        // Open Concert Tickets -> Mark as Settled
        await tester.tap(find.text('Concert Tickets'));
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_detail_settle_button')),
        );
        expect(find.text('Settled'), findsOneWidget);
        expect(
          find.byKey(const Key('tx_detail_unsettle_button')),
          findsOneWidget,
        );

        // Allow snackbar to clear, then go back to Dashboard -> net should now be 25 - 10 = +$15.00
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('+\$15.00'), findsOneWidget);

        // Re-open Concert Tickets -> Mark as Active (unsettle)
        await tester.ensureVisible(find.text('Concert Tickets'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Concert Tickets'));
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_detail_unsettle_button')),
        );
        expect(
          find.byKey(const Key('tx_detail_settle_button')),
          findsOneWidget,
        );

        // Tap Friend row to navigate to Alice's FriendDetailView
        await tester.tap(find.byKey(const Key('tx_detail_friend_row')));
        await tester.pumpAndSettle();
        expect(find.text('Alice Johnson owes you'), findsOneWidget);
        expect(find.text('\$30.00'), findsOneWidget);

        // Settle All on FriendDetail with ConfirmDialog
        await tester.tap(
          find.byKey(const Key('friend_detail_settle_all_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Settle All Balances?'), findsOneWidget);
        await E2eHarness.tapDialogButton(tester, 'Settle All');

        expect(find.text('All Settled Up'), findsOneWidget);
        expect(find.text('\$0.00'), findsOneWidget);

        // Delete Alice with cascade ConfirmDialog -> removes tx_a1 and tx_a2, keeps tx_b1
        await tester.tap(find.byKey(const Key('friend_detail_menu_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete Friend'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Friend?'), findsOneWidget);
        await E2eHarness.tapDialogButton(tester, AppStrings.delete);

        expect(await session.friendsRepo.getFriendById('f_alice'), isNull);
        final remainingTxs = await session.transactionsRepo.getTransactions();
        expect(remainingTxs.map((t) => t.id), equals(['tx_b1']));
      },
    );

    testWidgets(
      '6. Transactions view modes (List / Grid / Table), Sort, Date Range filter, and CSV Export with ConfirmDialog',
      (tester) async {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day, 10, 0);
        final oldDate = DateTime(2025, 1, 15, 10, 0);
        final midDate = DateTime(2025, 6, 20, 10, 0);

        final alice = Friend(
          id: 'f_alice',
          name: 'Alice',
          createdAt: DateTime(2025, 1, 1),
        );
        final txs = [
          Transaction(
            id: 'tx_small_today',
            friendId: 'f_alice',
            description: 'Small Coffee',
            amountMinor: 500,
            direction: TransactionDirection.owes,
            date: today,
            createdAt: today,
          ),
          Transaction(
            id: 'tx_large_mid',
            friendId: 'f_alice',
            description: 'Large Flight',
            amountMinor: 25000,
            direction: TransactionDirection.owedToUser,
            date: midDate,
            createdAt: midDate,
          ),
          Transaction(
            id: 'tx_med_old',
            friendId: 'f_alice',
            description: 'Medium Dinner',
            amountMinor: 4500,
            direction: TransactionDirection.owedToUser,
            date: oldDate,
            createdAt: oldDate,
          ),
        ];

        final session = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
          seedFriends: [alice],
          seedTransactions: txs,
        );
        await E2eHarness.launchApp(tester, session);

        await E2eHarness.tapNavTab(tester, 'Transactions');

        // Switch List -> Grid -> Table -> List
        await tester.tap(find.byKey(const Key('tx_view_mode_grid')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tx_grid_view')), findsOneWidget);

        await tester.tap(find.byKey(const Key('tx_view_mode_table')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('tx_table_view')), findsOneWidget);

        await tester.tap(find.byKey(const Key('tx_view_mode_list')));
        await tester.pumpAndSettle();

        // Sort: Highest -> Large Flight ($250) comes first
        await tester.ensureVisible(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Highest').last);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Large Flight')).dy,
          lessThan(tester.getTopLeft(find.text('Small Coffee')).dy),
        );

        // Sort: Lowest -> Small Coffee ($5) comes first
        await tester.ensureVisible(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lowest').last);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Small Coffee')).dy,
          lessThan(tester.getTopLeft(find.text('Large Flight')).dy),
        );

        // Sort: Oldest -> Medium Dinner (2025-01-15) comes first
        await tester.ensureVisible(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Oldest').last);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Medium Dinner')).dy,
          lessThan(tester.getTopLeft(find.text('Small Coffee')).dy),
        );

        // Sort: Newest -> Small Coffee (today) comes first
        await tester.ensureVisible(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tx_sort_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Newest').last);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Small Coffee')).dy,
          lessThan(tester.getTopLeft(find.text('Medium Dinner')).dy),
        );

        // Date Range filter: This Month -> shows only today's Small Coffee
        await tester.ensureVisible(
          find.byKey(const Key('tx_date_range_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tx_date_range_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('This Month').last);
        await tester.pumpAndSettle();
        expect(find.text('Small Coffee'), findsOneWidget);
        expect(find.text('Large Flight'), findsNothing);

        // Clear date filter restores all
        await tester.ensureVisible(
          find.byKey(const Key('tx_clear_date_filter_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tx_clear_date_filter_button')));
        await tester.pumpAndSettle();
        expect(find.text('Large Flight'), findsOneWidget);

        // CSV Export with ConfirmDialog
        await tester.tap(find.byKey(const Key('tx_export_csv_button')));
        await tester.pumpAndSettle();
        expect(find.text('Confirm Export?'), findsOneWidget);
        await E2eHarness.tapDialogButton(tester, 'Export');

        expect(session.exportWriter.lastMimeType, equals('text/csv'));
        expect(session.exportWriter.lastContent, contains('Large Flight'));
        expect(session.exportWriter.lastContent, contains('Small Coffee'));
        expect(find.text(AppStrings.exportSuccess), findsOneWidget);
      },
    );

    testWidgets(
      '7. Settings: User Name, Theme, Currency propagation, Date Format, Replay Onboarding (preserves name), Reset All Data -> /onboarding',
      (tester) async {
        final alice = Friend(
          id: 'f_alice',
          name: 'Alice',
          createdAt: DateTime(2026, 1, 1),
        );
        final tx = Transaction(
          id: 'tx_1',
          friendId: 'f_alice',
          description: 'Brunch',
          amountMinor: 3500,
          direction: TransactionDirection.owedToUser,
          date: DateTime(2026, 4, 5),
          createdAt: DateTime(2026, 4, 5),
        );

        final session = await E2eHarness.createSession(
          initialPrefs: {
            'pref_onboarding_completed': true,
            'pref_user_name': 'Taylor',
          },
          seedFriends: [alice],
          seedTransactions: [tx],
        );
        await E2eHarness.launchApp(tester, session);

        await E2eHarness.tapNavTab(tester, 'Settings');

        // Update Display Name
        await tester.tap(find.byKey(const Key('settings_user_name_tile')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('settings_user_name_input')),
          'Morgan',
        );
        await tester.tap(
          find.byKey(const Key('settings_user_name_save_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Morgan'), findsOneWidget);

        // Toggle Dark Mode ON
        await tester.tap(find.byKey(const Key('settings_dark_mode_switch')));
        await tester.pumpAndSettle();
        final ctxAfterTheme = tester.element(find.byType(SettingsView));
        expect(Theme.of(ctxAfterTheme).brightness, equals(Brightness.dark));

        // Change Currency to EUR (€)
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_currency_dropdown')),
        );
        await tester.tap(find.text('EUR (€)').last);
        await tester.pumpAndSettle();

        // Change Date Format to yyyy-MM-dd
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_date_format_dropdown')),
        );
        await tester.tap(find.text('yyyy-MM-dd').last);
        await tester.pumpAndSettle();

        // Verify propagation across Dashboard
        await E2eHarness.tapNavTab(tester, 'Home');
        expect(find.text('Hello, Morgan'), findsOneWidget);
        expect(find.text('+€35.00'), findsWidgets);

        // Verify propagation across Transactions & AddTransaction
        await E2eHarness.tapNavTab(tester, 'Transactions');
        expect(find.textContaining('€35.00'), findsWidgets);
        expect(find.text('2026-04-05'), findsOneWidget);

        await tester.tap(find.byKey(const Key('tx_add_fab')));
        await tester.pumpAndSettle();
        expect(find.text('Amount (€)'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Verify propagation across Friends BalancePill & FriendDetail
        await E2eHarness.tapNavTab(tester, 'Friends');
        expect(find.text('Owed to you €35.00'), findsOneWidget);
        await tester.tap(find.text('Alice'));
        await tester.pumpAndSettle();
        expect(find.text('€35.00'), findsWidgets);
        expect(find.text('2026-04-05'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Replay Onboarding preserves userName 'Morgan'
        await E2eHarness.tapNavTab(tester, 'Settings');
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_replay_onboarding_tile')),
        );
        expect(find.text('Track Debts & Credits Easily'), findsOneWidget);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Maybe Later'));
        await tester.pumpAndSettle();
        expect(find.text('Morgan'), findsOneWidget);

        await tester.tap(find.text('Skip for now'));
        await tester.pumpAndSettle();
        expect(find.text('Settings'), findsWidgets);

        // Reset All Data -> confirms, clears storage, and GoRouter redirects to /onboarding
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_reset_all_tile')),
        );
        expect(find.text('Reset All Data?'), findsOneWidget);
        await E2eHarness.tapDialogButton(tester, 'Reset Everything');

        expect(find.text('Track Debts & Credits Easily'), findsOneWidget);
        expect(await session.friendsRepo.getFriends(), isEmpty);
        expect(await session.transactionsRepo.getTransactions(), isEmpty);
        expect(
          (await session.prefsRepo.getPreferences()).hasCompletedOnboarding,
          isFalse,
        );
      },
    );

    testWidgets(
      '8. Help screen: Search FAQs, category filter, Privacy dialog, Diagnostics copy, Replay Onboarding',
      (tester) async {
        String? copiedClipboardText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                copiedClipboardText =
                    (call.arguments as Map<dynamic, dynamic>)['text']
                        as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final session = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
        );
        await E2eHarness.launchApp(tester, session);

        // Open Help from Dashboard AppBar
        await tester.tap(find.byKey(const Key('dashboard_help_button')));
        await tester.pumpAndSettle();
        expect(find.text('Help & FAQs'), findsOneWidget);

        // Filter by category chip
        final settingsChip = find.widgetWithText(
          ChoiceChip,
          'Settings & Export',
        );
        await tester.ensureVisible(settingsChip);
        await tester.pumpAndSettle();
        await tester.tap(settingsChip);
        await tester.pumpAndSettle();
        expect(find.text('How do I change currency symbol?'), findsOneWidget);
        expect(
          find.text('How does debt & credit balance tracking work?'),
          findsNothing,
        );

        // Reset to All & search
        final allChip = find.widgetWithText(ChoiceChip, 'All');
        await tester.ensureVisible(allChip);
        await tester.pumpAndSettle();
        await tester.tap(allChip);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('help_search_field')),
          'settled',
        );
        await tester.pumpAndSettle();
        expect(
          find.text('How do I settle a balance with a friend?'),
          findsOneWidget,
        );

        await tester.tap(find.text('How do I settle a balance with a friend?'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Mark as Settled'), findsOneWidget);

        await tester.tap(find.byKey(const Key('help_search_clear_button')));
        await tester.pumpAndSettle();

        // Privacy summary dialog
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('help_privacy_summary_tile')),
        );
        expect(find.text('Privacy & Offline Storage'), findsWidgets);
        await E2eHarness.tapDialogButton(tester, 'Close');

        // Copy diagnostics summary
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('help_copy_diagnostics_tile')),
        );
        expect(copiedClipboardText, contains('BookKeeping v1.0.0'));
        expect(find.text('App summary copied to clipboard'), findsOneWidget);

        // Replay onboarding from Help
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('help_replay_onboarding_tile')),
        );
        expect(find.text('Track Debts & Credits Easily'), findsOneWidget);
      },
    );

    testWidgets(
      '9. Offline Restart Persistence: full state (friends, transactions, onboarding, theme, currency, date format) survives restart',
      (tester) async {
        final session1 = await E2eHarness.createSession();
        await E2eHarness.launchApp(tester, session1);

        // Complete onboarding with name 'Elena'
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Acknowledge & Continue'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Your Name (Optional)'),
          'Elena',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Skip for now'));
        await tester.pumpAndSettle();

        // Add Friend 'Marcus Vance'
        await E2eHarness.tapNavTab(tester, 'Friends');
        await tester.tap(find.byKey(const Key('friends_add_fab')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          'Marcus Vance',
        );
        await tester.enterText(
          find.byKey(const Key('friend_email_field')),
          'marcus@example.com',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('friend_save_button')));
        await tester.pumpAndSettle();
        // Allow the floating SnackBar (4s) to dismiss before later FAB interactions.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        // Configure Dark theme, GBP (£), dd/MM/yyyy date format before adding transactions
        await E2eHarness.tapNavTab(tester, 'Settings');
        await tester.tap(find.byKey(const Key('settings_dark_mode_switch')));
        await tester.pumpAndSettle();

        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_currency_dropdown')),
        );
        await tester.tap(find.text('GBP (£)').last);
        await tester.pumpAndSettle();

        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_date_format_dropdown')),
        );
        await tester.tap(find.text('dd/MM/yyyy').last);
        await tester.pumpAndSettle();

        await E2eHarness.tapNavTab(tester, 'Home');
        await tester.tap(find.byKey(const Key('dashboard_add_expense_action')));
        await tester.pumpAndSettle();
        expect(find.text('Amount (£)'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('tx_amount_field')),
          '60.00',
        );
        await tester.enterText(
          find.byKey(const Key('tx_description_field')),
          'Hotel Split',
        );
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_save_button')),
        );

        await tester.tap(find.byKey(const Key('dashboard_add_fab')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('I owe (-)'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('tx_amount_field')),
          '15.00',
        );
        await tester.enterText(
          find.byKey(const Key('tx_description_field')),
          'Breakfast',
        );
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_save_button')),
        );

        // Simulate full cold restart with brand-new ProviderScope & repositories backed by same SharedPreferences
        final session2 = await E2eHarness.restartApp(tester, session1);

        // Splash automatically bypasses onboarding -> Dashboard
        expect(find.text('Financial Overview'), findsOneWidget);
        expect(find.text('Hello, Elena'), findsOneWidget);
        expect(find.text('+£45.00'), findsOneWidget);
        expect(find.text('£60.00'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('dashboard_toggle_debt_visibility')),
        );
        await tester.pumpAndSettle();
        expect(find.text('£15.00'), findsOneWidget);

        // Dark theme survived restart
        final restartCtx = tester.element(find.text('Financial Overview'));
        expect(Theme.of(restartCtx).brightness, equals(Brightness.dark));

        // Friends & balances survived restart
        await E2eHarness.tapNavTab(tester, 'Friends');
        expect(find.text('Marcus Vance'), findsOneWidget);
        expect(find.text('Owed to you £45.00'), findsOneWidget);

        // Transactions & date format survived restart
        await E2eHarness.tapNavTab(tester, 'Transactions');
        expect(find.text('Hotel Split'), findsOneWidget);
        expect(find.text('Breakfast'), findsOneWidget);
        expect(find.textContaining('£60.00'), findsWidgets);

        final persistedFriends = await session2.friendsRepo.getFriends();
        final persistedTxs = await session2.transactionsRepo.getTransactions();
        final persistedPrefs = await session2.prefsRepo.getPreferences();
        expect(persistedFriends.length, equals(1));
        expect(persistedTxs.length, equals(2));
        expect(persistedPrefs.userName, equals('Elena'));
        expect(persistedPrefs.currencyCode, equals('GBP'));
      },
    );

    testWidgets(
      '10. New MVP features: Dashboard eye toggles, inline friend + currency + category icon, friend bank accounts, and User Profile persistence',
      (tester) async {
        final session1 = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
        );
        await E2eHarness.launchApp(tester, session1);

        // Configure User Profile (name, email, phone, personal bank account)
        await E2eHarness.tapNavTab(tester, 'Settings');
        await tester.tap(find.byKey(const Key('settings_profile_tile')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('profile_name_field')),
          'Devon Brooks',
        );
        await tester.enterText(
          find.byKey(const Key('profile_email_field')),
          'devon@example.com',
        );
        await tester.enterText(
          find.byKey(const Key('profile_phone_field')),
          '+1 555-3300',
        );
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('add_bank_account_button')),
        );
        await tester.enterText(
          find.byKey(const Key('bank_name_field_0')),
          'Citi',
        );
        await tester.enterText(
          find.byKey(const Key('account_number_field_0')),
          '77889900',
        );
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('profile_save_button')),
        );
        // Allow 'Profile updated' floating SnackBar to dismiss before tapping FAB.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Add Friend with 2 bank accounts
        await E2eHarness.tapNavTab(tester, 'Friends');
        await tester.tap(find.byKey(const Key('friends_add_fab')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('friend_name_field')),
          'Nadia Patel',
        );
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('add_bank_account_button')),
        );
        await tester.enterText(
          find.byKey(const Key('bank_name_field_0')),
          'Chase',
        );
        await tester.enterText(
          find.byKey(const Key('account_number_field_0')),
          '111222333',
        );
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('add_bank_account_button')),
        );
        await tester.enterText(
          find.byKey(const Key('bank_name_field_1')),
          'Monzo',
        );
        await tester.enterText(
          find.byKey(const Key('account_number_field_1')),
          '444555666',
        );
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('friend_save_button')),
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Add an owed transaction in USD for Nadia
        await E2eHarness.tapNavTab(tester, 'Home');
        await tester.tap(find.byKey(const Key('dashboard_add_expense_action')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('I owe (-)'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('tx_amount_field')),
          '30.00',
        );
        await tester.enterText(
          find.byKey(const Key('tx_description_field')),
          'Shared Dinner',
        );
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_save_button')),
        );

        // Add a second transaction using inline New Friend + ETB currency + Travel category
        await tester.tap(find.byKey(const Key('dashboard_add_fab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('tx_friend_mode_new')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('tx_new_friend_name_field')),
          'Kofi Mensah',
        );
        await tester.tap(find.byKey(const Key('tx_currency_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ETB (Br)').last);
        await tester.pumpAndSettle();
        expect(find.text('Amount (Br)'), findsOneWidget);

        await tester.tap(find.byKey(const Key('tx_category_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Travel').last);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.directions_car_outlined), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('tx_amount_field')),
          '250.00',
        );
        await tester.enterText(
          find.byKey(const Key('tx_description_field')),
          'Train Ticket',
        );
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('tx_save_button')),
        );

        // Verify multi-currency separation & independent eye toggles
        expect(find.text('Hello, Devon Brooks'), findsOneWidget);
        expect(find.text('ETB: +Br250.00'), findsOneWidget);
        expect(find.text('\$30.00'), findsNothing);
        await tester.tap(
          find.byKey(const Key('dashboard_toggle_debt_visibility')),
        );
        await tester.pumpAndSettle();
        expect(find.text('\$30.00'), findsWidgets);

        // Verify Friend bank accounts on owed TransactionDetail
        await tester.tap(find.text('Shared Dinner'));
        await tester.pumpAndSettle();
        expect(find.text('Pay Nadia Patel to Settle'), findsOneWidget);
        expect(find.text('Chase'), findsOneWidget);
        expect(find.text('111222333'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Cold restart preserves profile, bank accounts, and per-transaction currency
        final session2 = await E2eHarness.restartApp(tester, session1);
        final prefs2 = await session2.prefsRepo.getPreferences();
        expect(prefs2.userName, equals('Devon Brooks'));
        expect(prefs2.userEmail, equals('devon@example.com'));
        expect(prefs2.userBankAccounts.first.bankName, equals('Citi'));
        expect(prefs2.hideDebtBalance, isFalse);
      },
    );

    testWidgets(
      '11. Export & Import Round-Trip (Per-Individual CSV, Tabulated Markdown, JSON), Merge Integrity, Friend-Scoped Guard, and Cold-Restart Persistence',
      (tester) async {
        final alice = Friend(
          id: 'f_alice',
          name: 'Alice Johnson',
          email: 'alice@example.com',
          createdAt: DateTime.utc(2026, 1, 1),
        );
        final bob = Friend(
          id: 'f_bob',
          name: 'Bob Smith',
          createdAt: DateTime.utc(2026, 1, 2),
        );
        final txAlice1 = Transaction(
          id: 'tx_a1',
          friendId: 'f_alice',
          description: 'Alice Dinner',
          amountMinor: 4000,
          direction: TransactionDirection.owedToUser,
          date: DateTime.utc(2026, 5, 1),
          createdAt: DateTime.utc(2026, 5, 1),
        );
        final txBob1 = Transaction(
          id: 'tx_b1',
          friendId: 'f_bob',
          description: 'Bob Taxi',
          amountMinor: 1500,
          direction: TransactionDirection.owes,
          date: DateTime.utc(2026, 5, 2),
          createdAt: DateTime.utc(2026, 5, 2),
        );

        // Session 1: Export per-individual CSVs, tabulated Markdown, JSON, and friend-scoped CSV
        final session1 = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
          seedFriends: [alice, bob],
          seedTransactions: [txAlice1, txBob1],
        );
        await E2eHarness.launchApp(tester, session1);

        await E2eHarness.tapNavTab(tester, 'Settings');

        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_export_individual_csv_tile')),
        );
        await E2eHarness.tapDialogButton(tester, 'Export');
        expect(session1.exportWriter.exportedFiles, hasLength(2));
        expect(find.text('Exported 2 individual CSV files!'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_export_markdown_tile')),
        );
        expect(find.byKey(const Key('export_preview_text')), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('export_preview_save_button')),
        );
        await tester.tap(find.byKey(const Key('export_preview_save_button')));
        await tester.pumpAndSettle();
        final exportedMarkdown = session1.exportWriter.lastContent!;
        expect(exportedMarkdown, contains('Alice Johnson'));
        expect(exportedMarkdown, contains('Bob Smith'));
        await tester.tap(find.byKey(const Key('export_preview_close_button')));
        await tester.pumpAndSettle();

        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_export_json_tile')),
        );
        await E2eHarness.tapDialogButton(tester, 'Export');
        final exportedJson = session1.exportWriter.lastContent!;
        expect(exportedJson, contains('"schemaVersion": 1'));
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Export Alice-only CSV from Friend Detail
        await E2eHarness.tapNavTab(tester, 'Friends');
        await tester.tap(find.text('Alice Johnson'));
        await tester.pumpAndSettle();
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('friend_detail_export_button')),
        );
        await tester.tap(find.byKey(const Key('friend_export_format_csv')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('friend_export_save_button')),
        );
        await tester.tap(find.byKey(const Key('friend_export_save_button')));
        await tester.pumpAndSettle();
        final exportedAliceCsv = session1.exportWriter.lastContent!;
        expect(exportedAliceCsv, contains('FRIEND,f_alice,'));
        expect(exportedAliceCsv, contains(',f_alice,Alice Johnson,'));
        await tester.tap(find.byKey(const Key('friend_export_close_button')));
        await tester.pumpAndSettle();

        // Tear down Session 1 cleanly
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        // Session 2: Pre-existing Charlie ($100 owedToUser) + merge imports + cold restart
        final charlie = Friend(
          id: 'f_charlie',
          name: 'Charlie Brown',
          createdAt: DateTime.utc(2026, 1, 10),
        );
        final txCharlie = Transaction(
          id: 'tx_c1',
          friendId: 'f_charlie',
          description: 'Charlie Rent',
          amountMinor: 10000,
          direction: TransactionDirection.owedToUser,
          date: DateTime.utc(2026, 5, 3),
          createdAt: DateTime.utc(2026, 5, 3),
        );
        final session2 = await E2eHarness.createSession(
          initialPrefs: {'pref_onboarding_completed': true},
          seedFriends: [charlie],
          seedTransactions: [txCharlie],
        );
        await E2eHarness.launchApp(tester, session2);
        expect(find.text('+\$100.00'), findsWidgets);

        // Import Tabulated Markdown from Settings -> merges Alice (+40) & Bob (-15) with Charlie (+100) => +$125.00
        await E2eHarness.tapNavTab(tester, 'Settings');
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_import_data_tile')),
        );
        await tester.enterText(
          find.byKey(const Key('import_content_field')),
          exportedMarkdown,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('import_submit_button')),
        );
        await tester.tap(find.byKey(const Key('import_submit_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Imported 2 friends and 2 transactions.'),
          findsOneWidget,
        );
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        await E2eHarness.tapNavTab(tester, 'Home');
        expect(find.text('+\$125.00'), findsOneWidget);

        // Friend-scoped import on Alice: rejects Bob JSON, accepts new Alice tx (+$20) -> $60.00
        await E2eHarness.tapNavTab(tester, 'Friends');
        expect(find.text('Charlie Brown'), findsOneWidget);
        expect(find.text('Alice Johnson'), findsOneWidget);
        expect(find.text('Bob Smith'), findsOneWidget);

        await tester.tap(find.text('Alice Johnson'));
        await tester.pumpAndSettle();
        expect(find.text('\$40.00'), findsOneWidget);

        final exportHelper = DataExportService(session2.exportWriter);
        final bobOnlyJson = exportHelper.generateFriendBackupJson(
          friend: bob,
          transactions: [txBob1],
        );
        final aliceExtraJson = exportHelper.generateFriendBackupJson(
          friend: alice,
          transactions: [
            Transaction(
              id: 'tx_a2',
              friendId: 'f_alice',
              description: 'Alice Brunch',
              amountMinor: 2000,
              direction: TransactionDirection.owedToUser,
              date: DateTime.utc(2026, 5, 4),
              createdAt: DateTime.utc(2026, 5, 4),
            ),
          ],
        );

        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('friend_detail_import_button')),
        );
        await tester.enterText(
          find.byKey(const Key('import_content_field')),
          bobOnlyJson,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('import_submit_button')),
        );
        await tester.tap(find.byKey(const Key('import_submit_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('import_error_banner')), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('import_content_field')),
          aliceExtraJson,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('import_submit_button')),
        );
        await tester.tap(find.byKey(const Key('import_submit_button')));
        await tester.pumpAndSettle();
        expect(find.text('\$60.00'), findsOneWidget);
        expect(find.text('Alice Brunch'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        await tester.pageBack();
        await tester.pumpAndSettle();

        // Multi-part CSV import from Settings: Alice CSV (idempotent skip) + Diana CSV (+$10)
        final diana = Friend(
          id: 'f_diana',
          name: 'Diana Prince',
          createdAt: DateTime.utc(2026, 1, 12),
        );
        final txDiana = Transaction(
          id: 'tx_d1',
          friendId: 'f_diana',
          description: 'Diana Ticket',
          amountMinor: 1000,
          direction: TransactionDirection.owedToUser,
          date: DateTime.utc(2026, 5, 5),
          createdAt: DateTime.utc(2026, 5, 5),
        );
        final dianaCsv = exportHelper
            .generatePerIndividualCsvs(
              friends: [diana],
              transactions: [txDiana],
            )
            .single
            .content;

        await E2eHarness.tapNavTab(tester, 'Settings');
        await E2eHarness.scrollAndTap(
          tester,
          find.byKey(const Key('settings_import_data_tile')),
        );
        await tester.tap(find.byKey(const Key('import_format_csv')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('import_content_field')),
          exportedAliceCsv,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('import_add_csv_part_button')),
        );
        await tester.tap(find.byKey(const Key('import_add_csv_part_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('import_content_field')),
          dianaCsv,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('import_submit_button')),
        );
        await tester.tap(find.byKey(const Key('import_submit_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Imported 1 friend and 1 transaction (1 skipped).'),
          findsOneWidget,
        );

        // Cold restart: verify all 4 friends, 5 transactions, and +$155.00 net survive restart
        final session3 = await E2eHarness.restartApp(tester, session2);
        expect(find.text('+\$155.00'), findsOneWidget);

        await E2eHarness.tapNavTab(tester, 'Friends');
        expect(find.text('Alice Johnson'), findsOneWidget);
        expect(find.text('Bob Smith'), findsOneWidget);
        expect(find.text('Charlie Brown'), findsOneWidget);
        expect(find.text('Diana Prince'), findsOneWidget);

        await tester.tap(find.text('Alice Johnson'));
        await tester.pumpAndSettle();
        expect(find.text('\$60.00'), findsOneWidget);
        expect(find.text('Alice Dinner'), findsOneWidget);
        expect(find.text('Alice Brunch'), findsOneWidget);

        expect(await session3.friendsRepo.getFriends(), hasLength(4));
        expect(await session3.transactionsRepo.getTransactions(), hasLength(5));
      },
    );
  });
}
