import 'dart:io';
import 'dart:ui' as ui;

import 'package:daily_expense_manager/app/app.dart';
import 'package:daily_expense_manager/core/ui.dart';
import 'package:daily_expense_manager/data/database.dart';
import 'package:daily_expense_manager/data/repository.dart';
import 'package:daily_expense_manager/features/budgets/budgets.dart';
import 'package:daily_expense_manager/features/security/lock.dart';
import 'package:daily_expense_manager/services/notifications.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart'
    show databaseFactoryFfiNoIsolate, sqfliteFfiInit, inMemoryDatabasePath;

class Denied implements Alerts, DeviceKey {
  @override
  Future<bool> request() async => false;
  @override
  Future<bool> sync(
    LedgerView v,
    List<RowData> events, {
    bool clear = false,
  }) async => false;
  @override
  Future<bool> verify() async => false;
  @override
  Future<int?> read() async => null;
  @override
  Future<void> write(int? value) async {}
}

Future<void> press(WidgetTester t, String text) async {
  for (int i = 0; i < 8 && find.text(text).evaluate().isEmpty; i++) {
    await t.drag(find.byType(ListView).last, const Offset(0, -350));
    await t.pumpAndSettle();
  }
  final target = find.text(text).last;
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

final boundary = GlobalKey();
Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('PREVIEW')) return;
  final render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await t.runAsync(() async {
    final image = await render.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final previews = await Directory('build/previews').create(recursive: true);
    await File('${previews.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> load(
  WidgetTester t, {
  bool first = false,
  bool populated = false,
  double width = 393,
  double scale = 1,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 852);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  final db = await openLedger(
    factory: databaseFactoryFfiNoIsolate,
    location: inMemoryDatabasePath,
  );
  addTearDown(db.close);
  final repo = SqlLedger(db);
  final now = DateTime.now();
  final month = period('This Month', now);
  await repo.refresh(
    now: now,
    outgoing: [],
    change: (w) async {
      if (!first) await w.preferences({'onboarded': 'yes'});
      if (populated) {
        await w.save('budgets', {
          'name': 'Monthly',
          'amount_minor': 500000,
          'period_type': 'Monthly',
          'start_date': iso(month.start),
          'end_date': iso(month.end),
          'alert_threshold': 80,
        });
        for (final (i, id) in [
          'chai',
          'groceries',
          'petrol',
          'snacks',
        ].indexed) {
          await w.save('expenses', {
            'title': 'Item $i',
            'amount_minor': [2550, 90000, 105000, 5800][i],
            'expense_date': iso(shift(now, -i)),
            'category_id': id,
            'payment_method': 'Cash',
          });
        }
      }
    },
  );
  final session = await Session.start(repo, Denied());
  await t.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: ProviderScope(
        overrides: [
          sessionProvider.overrideWithValue(session),
          gateProvider.overrideWithValue(Gate(Denied(), null)),
        ],
        child: const ExpenseApp(),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  sqfliteFfiInit();
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    final fonts = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await fonts.load();
  });
  testWidgets('Welcome and empty dashboard, quick validation and save', (
    t,
  ) async {
    await load(t, first: true);
    expect(find.text('Every rupee counts.'), findsOneWidget);
    await capture(t, 'welcome');
    await press(t, 'Skip');
    await press(t, 'Set Up Later');
    expect(find.text('Total Spending'), findsOneWidget);
    await capture(t, 'empty');
    await press(t, 'Chai');
    await t.enterText(find.byType(TextField).first, '0');
    await press(t, 'Save Expense');
    expect(find.text('Enter an amount above zero.'), findsWidgets);
    await t.enterText(find.byType(TextField).first, '25.50');
    await t.enterText(find.byType(TextField).at(1), 'Morning tea');
    await press(t, 'Save Expense');
    expect(find.text('₹25.50'), findsWidgets);
    await press(t, 'Expenses');
    expect(find.text('Morning tea'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'missing');
    await t.pump(const Duration(milliseconds: 320));
    await t.pumpAndSettle();
    expect(find.text('No expenses match these filters.'), findsOneWidget);
    await press(t, 'Clear filters');
    await t.tap(find.byTooltip('Search & Filter'));
    await t.pumpAndSettle();
    await press(t, 'Highest');
    await press(t, 'Apply Filters');
    expect(find.text('Morning tea'), findsOneWidget);
    await press(t, 'Morning tea');
    await press(t, 'Delete Expense');
    await press(t, 'Cancel');
    expect(find.text('Expense Details'), findsOneWidget);
    await press(t, 'Delete Expense');
    await press(t, 'Delete');
    expect(find.text('Morning tea'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Populated budget, navigation, trend and dark appearance', (
    t,
  ) async {
    await load(t, populated: true);
    expect(find.byType(BudgetProgress), findsOneWidget);
    await capture(t, 'home');
    await press(t, 'Reports');
    expect(find.text('Daily breakdown'), findsOneWidget);
    await capture(t, 'reports');
    await press(t, 'This Week');
    await press(t, 'More');
    await press(t, 'Appearance');
    await press(t, 'Dark');
    expect(Theme.of(t.element(find.text('Dark'))).brightness, Brightness.dark);
    await t.pageBack();
    await t.pumpAndSettle();
    await press(t, 'Home');
    await capture(t, 'dark');
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Small display and large text, empty state, expense form', (
    t,
  ) async {
    await load(t, width: 320, scale: 1.55);
    await capture(t, 'small');
    await press(t, 'Add Expense');
    expect(find.text('Select category'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '9.999');
    await press(t, 'Save Expense');
    expect(find.textContaining('2 decimal places'), findsWidgets);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Budget creation, notification denial and deactivation', (
    t,
  ) async {
    await load(t);
    await press(t, 'More');
    await press(t, 'Budgets');
    await press(t, 'Add Budget');
    await t.enterText(find.byType(TextField).first, 'New budget');
    await t.enterText(find.byType(TextField).at(1), '1500');
    await press(t, 'Create Budget');
    await press(t, 'Continue');
    expect(find.text('New budget'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await press(t, 'New budget');
    await press(t, 'Deactivate Budget');
    expect(find.text('Activate Budget'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Category creation and choosing a category from a full form', (
    t,
  ) async {
    await load(t);
    await press(t, 'Add Expense');
    await press(t, 'Select category');
    await press(t, 'Add New');
    await t.enterText(find.byType(TextField).last, 'Pet supplies');
    await press(t, 'Save Category');
    await press(t, 'Pet supplies');
    expect(find.widgetWithText(ListTile, 'Pet supplies'), findsOneWidget);
    await t.drag(find.byType(ListView).last, const Offset(0, 500));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('expenseAmount')), '85');
    await press(t, 'Save Expense');

    expect(find.text('₹85'), findsWidgets);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Manual bill, mark as paid and view expense', (t) async {
    await load(t);
    await press(t, 'More');
    await press(t, 'Recurring bills');
    await press(t, 'Add Bill');
    await t.enterText(find.byType(TextField).first, 'Rent');
    await t.enterText(find.byType(TextField).at(1), '2300');
    await press(t, 'Select category');
    await press(t, 'Household');
    await press(t, 'Save Bill');
    await press(t, 'Rent');
    await press(t, 'Mark as Paid');
    await press(t, 'Mark as Paid');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await press(t, 'Expenses');
    expect(find.text('Rent'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Reminder creation and disabling without OS access', (t) async {
    await load(t);
    await press(t, 'More');
    await press(t, 'Reminders');
    await press(t, 'Add Reminder');
    await t.enterText(find.byType(TextField).first, 'Check receipts');
    await press(t, 'Weekly');
    await press(t, 'Save Reminder');
    await press(t, 'Cancel');
    expect(find.text('Check receipts'), findsOneWidget);
    await t.tap(find.byType(Switch).first);
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.byType(Switch).first).value, isFalse);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Landscape navigation keeps an in-progress search', (t) async {
    await load(t, populated: true);
    t.view.physicalSize = const Size(852, 393);
    await t.pumpAndSettle();
    await press(t, 'Expenses');
    await t.enterText(find.byType(TextField).first, 'Item 0');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    await press(t, 'More');
    await press(t, 'Expenses');
    expect(
      t.widget<TextField>(find.byType(TextField).first).controller!.text,
      'Item 0',
    );
    await t.pumpWidget(const SizedBox.shrink());
  });
  test('Financial text and button colour contrast', () {
    for (final dark in [false, true]) {
      final theme = appTheme(dark);
      final colors = theme.colorScheme;
      for (final (ink, paper) in [
        (colors.onSurface, colors.surface),
        (colors.onSurfaceVariant, theme.scaffoldBackgroundColor),
        (colors.onPrimary, colors.primary),
        (colors.onSurface, colors.primaryContainer),
        (colors.primary, colors.surface),
      ]) {
        final a = ink.computeLuminance() + 0.05,
            b = paper.computeLuminance() + 0.05;
        expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5));
      }
    }
  });
  test('Unsupported authentication leaves protected data locked', () async {
    final gate = Gate(Denied(), 0);
    expect(await gate.authenticate(), false);
    expect(gate.locked, isTrue);
  });
}
