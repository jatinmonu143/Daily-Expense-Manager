import 'package:sqflite/sqflite.dart';

import '../domain/ledger.dart';

class Queries {
  final DatabaseExecutor db;
  const Queries(this.db);
  (String, List<Object?>) _condition(Filter f) {
    final args = <Object?>[];
    final tests = <String>[];
    void add(String field, Object? arg) {
      if (arg != null) {
        tests.add(field);
        args.add(arg);
      }
    }

    add('expense_date >= ?', f.range == null ? null : iso(f.range!.start));
    add('expense_date <= ?', f.range == null ? null : iso(f.range!.end));
    add('category_id = ?', f.category);
    add('payment_method = ?', f.payment);
    add('amount_minor >= ?', f.min);
    add('amount_minor <= ?', f.max);
    if (f.search.isNotEmpty) {
      add(
        "instr(lower(title||' '||merchant_name||' '||notes||' '||c.name),lower(?))>0",
        f.search.trim(),
      );
    }
    return (tests.isEmpty ? '1' : tests.join(' AND '), args);
  }

  static const _from =
      'FROM expenses e JOIN categories c ON c.id=e.category_id';
  Future<List<RowData>> history(Filter f, {int? limit, int offset = 0}) {
    final (where, args) = _condition(f);
    final order = switch (f.sort) {
      'Highest' => 'amount_minor DESC,expense_date DESC',
      'Lowest' => 'amount_minor ASC,expense_date DESC',
      'Oldest' => 'expense_date ASC, e.created_at ASC',
      _ => 'expense_date DESC, e.created_at DESC',
    };
    return db.rawQuery(
      'SELECT e.*,c.name AS category_name $_from WHERE $where ORDER BY $order,e.id LIMIT ? OFFSET ?',
      [...args, limit ?? -1, offset],
    );
  }

  Future<Totals> totals(Filter f) async {
    final (where, args) = _condition(f);
    final rows = await db.rawQuery(
      'SELECT expense_date,category_id,payment_method,sum(amount_minor) s,max(amount_minor) hi,count(*) n $_from WHERE $where GROUP BY expense_date,category_id,payment_method ORDER BY expense_date',
      args,
    );
    int total = 0, count = 0, highest = 0;
    final cat = <String, int>{}, pay = <String, int>{}, daily = <String, int>{};
    for (final row in rows) {
      final s = row.numAt('s');
      total += s;
      count += row.numAt('n');
      if (row.numAt('hi') > highest) highest = row.numAt('hi');
      void accumulate(Map<String, int> m, String key) {
        m[key] = (m[key] ?? 0) + s;
      }

      accumulate(cat, row.category);
      accumulate(pay, row.str('payment_method'));
      accumulate(daily, row.str('expense_date'));
    }
    Map<String, int> sorted(Map<String, int> m) => Map.fromEntries(
      m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    );
    return Totals(total, count, highest, sorted(cat), sorted(pay), daily);
  }

  Future<List<RowData>> budgets() => db.rawQuery(
    '''SELECT b.*, COALESCE((SELECT SUM(e.amount_minor) FROM expenses e
 WHERE e.expense_date BETWEEN b.start_date AND b.end_date AND (b.category_id IS NULL OR e.category_id=b.category_id)),0) spent
 FROM budgets b ORDER BY is_active DESC,start_date DESC,category_id''',
  );
  Future<RowData?> byId(String table, String id) async =>
      (await db.query(table, where: 'id=?', whereArgs: [id])).firstOrNull;
}

class LedgerView {
  final List<RowData> categories, budgets, bills, reminders, alerts;
  final Map<String, String> prefs;
  final DateTime today;
  LedgerView(
    this.categories,
    this.budgets,
    this.bills,
    this.reminders,
    this.alerts,
    this.prefs,
    this.today,
  );
  late final categoryMap = {for (final row in categories) row.id: row};
  List<RowData> get active =>
      categories.where((c) => !c.yes('is_archived')).toList();
  int get week => weekDays.indexOf(prefs['week']!) + 1;
  Span span(String key) => period(key, today, week);
  RowData? get monthly => budgets
      .where(
        (b) =>
            b.yes('is_active') &&
            b.category == '' &&
            b.str('period_type') == 'Monthly' &&
            budgetSpan(b).contains(today),
      )
      .firstOrNull;
  static Future<LedgerView> load(DatabaseExecutor db, DateTime now) async {
    final categories = await db.query(
      'categories',
      orderBy: 'sort_order,created_at',
    );
    final budgets = await Queries(db).budgets();
    final bills = await db.query(
      'recurring_expenses',
      orderBy: 'is_active DESC,next_due_date',
    );
    final reminders = await db.query('reminders', orderBy: 'scheduled_at');
    final alerts = await db.query('notifications', orderBy: 'created_at DESC');
    final prefs = {
      ...defaults,
      for (final p in await db.query('preferences')) p.id: p.str('value'),
    };
    return LedgerView(
      categories,
      budgets,
      bills,
      reminders,
      alerts,
      prefs,
      day(now),
    );
  }
}
