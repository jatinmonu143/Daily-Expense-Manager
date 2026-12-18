import 'package:daily_expense_manager/app/app.dart';
import 'package:daily_expense_manager/main.dart' show Startup;
import 'package:daily_expense_manager/core/ui.dart';
import 'package:daily_expense_manager/data/database.dart';
import 'package:daily_expense_manager/data/repository.dart';
import 'package:daily_expense_manager/features/security/lock.dart';
import 'package:daily_expense_manager/features/transfer/codec.dart';
import 'package:daily_expense_manager/services/notifications.dart';
import 'package:daily_expense_manager/domain/schedules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

Future<void> press(WidgetTester t, String text) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
  final match = find.text(text);
  for (int i = 0; i < 20 && match.evaluate().isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 150));
    if (i >= 4 && i % 3 == 1 && match.evaluate().isEmpty) {
      final scroll = find.byWidgetPredicate(
        (w) => w is ScrollView && w.scrollDirection == Axis.vertical,
      );
      if (scroll.evaluate().isNotEmpty) {
        await t.drag(scroll.last, const Offset(0, -285));
        await t.pumpAndSettle();
      }
    }
  }
  expect(match, findsWidgets, reason: 'Expected action or row $text');
  final target = find.text(text).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Boot the Android entry point with private storage', (t) async {
    await t.pumpWidget(const Startup());
    await t.pumpAndSettle();
    expect(find.text('Every rupee counts.'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
  testWidgets('First run, record, edit, duplicate, filter and delete offline', (
    t,
  ) async {
    final db = await openLedger(location: inMemoryDatabasePath);
    final repo = SqlLedger(db);
    final alerts = AndroidAlerts();
    await alerts.init();
    expect(alerts.ready, true);
    final session = await Session.start(repo, alerts);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWithValue(session),
          gateProvider.overrideWithValue(Gate(AndroidKey(), null)),
        ],
        child: const ExpenseApp(),
      ),
    );
    await t.pumpAndSettle();
    await press(t, 'Skip');
    await press(t, 'Set Up Later');
    await press(t, 'Chai');
    final amountField = find.byKey(const ValueKey('expenseAmount'));
    final titleField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Expense title',
    );
    await t.enterText(amountField, '25.50');
    await t.enterText(titleField, 'Tea break');
    await press(t, 'Save Expense');
    await press(t, 'Expenses');
    await press(t, 'Tea break');
    await press(t, 'Edit Expense');
    await t.enterText(amountField, '32');
    await press(t, 'Update Expense');
    await press(t, 'Duplicate Expense');
    await t.enterText(titleField, 'More tea');
    await press(t, 'Save Expense');
    expect((await repo.queries.totals(filter())).total, 6400);
    expect((await repo.queries.totals(filter(search: 'More'))).count, 1);
    await t.pageBack();
    await t.pumpAndSettle();
    final historySearch = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Search expenses',
    );
    await t.enterText(historySearch, 'More');
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    expect(find.text('Tea break'), findsNothing);
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Search & Filter'));
    await t.pumpAndSettle();
    await press(t, 'Highest');
    await press(t, 'Apply Filters');
    expect(find.text('Highest'), findsOneWidget);
    expect(t.widget<TextField>(historySearch).controller!.text, 'More');
    await press(t, 'More tea');
    await press(t, 'Delete Expense');
    await press(t, 'Delete');
    expect((await repo.queries.totals(filter())).count, 1);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    await db.close();
  });
  testWidgets(
    'Native persistence, budget, recurring payment, reminders, backup and CSV',
    (t) async {
      final path = '${await getDatabasesPath()}/integration-${uid()}.db';
      final db = await openLedger(location: path);
      final repo = SqlLedger(db);
      final now = DateTime.now(), events = <RowData>[];
      final month = period('This Month', now);
      final next = now.add(const Duration(hours: 2));
      final state = await repo.refresh(
        now: now,
        outgoing: events,
        change: (w) async {
          await w.save('budgets', {
            'name': 'Monthly',
            'amount_minor': 10000,
            'period_type': 'Monthly',
            'start_date': iso(month.start),
            'end_date': iso(month.end),
            'alert_threshold': 80,
          });
          await w.save('recurring_expenses', {
            'title': 'Subscription',
            'amount_minor': 8200,
            'category_id': 'bills',
            'payment_method': 'Cash',
            'frequency': 'Monthly',
            'interval_value': 1,
            'next_due_date': iso(now),
            'start_date': iso(now),
            'auto_record': 1,
            'reminder_enabled': 0,
            'reminder_offset': 0,
            'is_active': 1,
          });
          await w.save('reminders', {
            'title': 'Record expenses',
            'description': 'Daily log',
            'reminder_type': 'daily',
            'scheduled_at': next.toIso8601String(),
            'recurrence_rule': 'Daily',
            'notification_id': 12345,
            'is_enabled': 1,
          });
        },
      );
      expect(events.single['notification_type'], 'budget');
      expect(
        alarms(state.reminders, state.bills, state.prefs, now).single.id,
        12345,
      );
      final alerts = AndroidAlerts();
      await alerts.init();
      expect(alerts.ready, true);
      final enabled = await alerts.android.areNotificationsEnabled() == true;
      expect(await alerts.sync(state, []), enabled);
      if (enabled) {
        expect(
          (await alerts.plugin.pendingNotificationRequests()).single.id,
          12345,
        );
      }
      final data = decodeBackup(encodeBackup(await repo.backup()));
      final csv = encodeCsv(await repo.queries.history(filter()));
      final plan = parseCsv(csv, state.categories, []);
      expect(plan.valid.single.amount, 8200);
      final cleared = await repo.refresh(
        change: (w) => w.replace(null),
        now: now,
        outgoing: [],
      );
      await alerts.sync(cleared, [], clear: true);
      expect(await alerts.plugin.pendingNotificationRequests(), isEmpty);
      await repo.refresh(
        change: (w) => w.insertExpenses(plan.valid),
        now: now,
        outgoing: [],
      );
      expect((await repo.queries.totals(filter())).total, 8200);
      await repo.refresh(
        change: (w) => w.replace(data),
        now: now,
        outgoing: [],
      );
      await db.close();
      final reopened = await openLedger(location: path);
      expect((await reopened.query('expenses')).single.amount, 8200);
      expect(
        (await reopened.query('reminders')).single.title,
        'Record expenses',
      );
      await reopened.close();
      await deleteDatabase(path);
    },
  );
}
