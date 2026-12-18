import 'package:sqflite/sqflite.dart';

import '../domain/ledger.dart';
import '../domain/schedules.dart';
import 'database.dart';
import 'queries.dart';

abstract interface class LedgerRepository {
  Queries get queries;
  Future<LedgerView> refresh({
    Future<void> Function(Writer)? change,
    required DateTime now,
    required List<RowData> outgoing,
  });
  Future<Map<String, List<RowData>>> backup();
}

class SqlLedger implements LedgerRepository {
  final Database db;
  SqlLedger(this.db);
  @override
  Queries get queries => Queries(db);
  @override
  Future<LedgerView> refresh({
    Future<void> Function(Writer)? change,
    required DateTime now,
    required List<RowData> outgoing,
  }) => db.transaction((tx) async {
    final writer = Writer(tx, now, outgoing);
    await change?.call(writer);
    await writer.reconcile();
    return LedgerView.load(tx, now);
  });
  @override
  Future<Map<String, List<RowData>>> backup() => db.transaction(
    (tx) async => {for (final table in tables) table: await tx.query(table)},
  );
}

class Writer {
  final Transaction _db;
  final DateTime now;
  final List<RowData> _outgoing;
  Writer(this._db, this.now, this._outgoing);
  Future<void> preferences(Map<String, String> prefs) async {
    for (final e in prefs.entries) {
      await _db.insert('preferences', {
        'id': e.key,
        'value': e.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> save(String table, RowData values, {String? id}) async {
    require(tables.take(5).contains(table), 'Invalid record type.');
    final data = {...values, 'updated_at': stamp()};
    if (table == 'expenses') {
      require(
        !data.date('expense_date').isAfter(day(now)),
        'Expense dates cannot be in the future.',
      );
    }
    if (table == 'categories') {
      require(
        RegExp(r'^[0-9A-F]{6}$').hasMatch(data.str('color_hex')) &&
            iconKeys.contains(data.str('icon_key')),
        'Choose a valid icon and colour.',
      );
      if (!data.yes('is_archived')) {
        final existing = await _db.query(
          table,
          where: 'is_archived=0 AND id<>?',
          whereArgs: [id ?? ''],
        );
        require(
          !existing.any(
            (r) =>
                r.str('name').trim().toLowerCase() ==
                data.str('name').trim().toLowerCase(),
          ),
          'An active category already has this name.',
        );
      }
    }
    if (table == 'budgets') {
      final span = budgetSpan(data);
      require(span.days > 0, 'End date must follow the start date.');
      final overlaps = await _db.query(
        table,
        where: "is_active=1 AND id<>? AND COALESCE(category_id,'')=? AND period_type=? AND start_date<=? AND end_date>=?",
        whereArgs: [
          id ?? '',
          data.category,
          data['period_type'],
          data['end_date'],
          data['start_date'],
        ],
      );
      require(
        overlaps.isEmpty,
        'An active budget for this category and period already overlaps these dates.',
      );
    }
    if (id == null) {
      await _db.insert(table, {'id': uid(), 'created_at': stamp(), ...data});
    } else {
      require(
        await _db.update(table, data, where: 'id=?', whereArgs: [id]) == 1,
        'This record is no longer available.',
      );
    }
  }

  Future<void> toggle(String table, String id, String field, bool on) async {
    require(
      const {
            'categories': 'is_archived',
            'budgets': 'is_active',
            'recurring_expenses': 'is_active',
            'reminders': 'is_enabled',
            'notifications': 'is_read',
          }[table] ==
          field,
      'Invalid action.',
    );
    final values = {
      field: on ? 1 : 0,
      if (table != 'notifications') 'updated_at': stamp(),
    };
    await _db.update(table, values, where: 'id=?', whereArgs: [id]);
  }

  Future<void> reorder(List<RowData> categories) async {
    final batch = _db.batch();
    for (final (i, row) in categories.indexed) {
      batch.update(
        'categories',
        {'sort_order': i, 'updated_at': stamp()},
        where: 'id=?',
        whereArgs: [row.id],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> delete(String table, String id) async {
    require(
      tables.contains(table) && table != 'categories',
      'Archive this category instead.',
    );
    await _db.delete(table, where: 'id=?', whereArgs: [id]);
  }

  Future<void> clearAlerts() async {
    await _db.delete('notifications');
  }

  Future<void> readAll() async {
    await _db.update('notifications', {'is_read': 1});
  }

  Future<void> readTarget(String kind, String id) async {
    await _db.update(
      'notifications',
      {'is_read': 1},
      where: 'notification_type=? AND related_entity_id=?',
      whereArgs: [kind, id],
    );
  }

  Future<void> _event(
    String key,
    String type,
    String id,
    String title,
    String message, {
    bool push = false,
  }) async {
    if (await Queries(_db).byId('events', key) != null) return;
    await _db.insert('events', {'id': key});
    final row = {
      'id': uid(),
      'title': title,
      'message': message,
      'notification_type': type,
      'related_entity_id': id,
      'created_at': stamp(),
    };
    await _db.insert('notifications', row);
    if (push) _outgoing.add(row);
  }

  Future<void> pay(String id, String expectedDue) async {
    final r = await Queries(_db).byId('recurring_expenses', id);
    require(
      r != null && r.yes('is_active') && r.str('next_due_date') == expectedDue,
      'This payment has changed. Please check its due date.',
    );
    await _record(r!, r.date('next_due_date'), day(now));
  }

  Future<void> _record(RowData r, DateTime due, DateTime paid) async {
    final key = '${r.id}/${iso(due)}';
    final exists = await _db.query(
      'expenses',
      where: 'recurring_occurrence_key=?',
      whereArgs: [key],
      limit: 1,
    );
    if (exists.isEmpty) {
      final expense = uid();
      await save('expenses', {
        'id': expense,
        for (final k in [
          'title',
          'amount_minor',
          'category_id',
          'payment_method',
          'merchant_name',
          'notes',
        ])
          k: r[k],
        'expense_date': iso(paid),
        'recurring_expense_id': r.id,
        'recurring_occurrence_key': key,
      });
      if (r.yes('auto_record')) {
        await _event(
          'record/$key',
          'expense',
          expense,
          r.title,
          'Recorded ${money(r.amount)} for ${iso(due)}.',
        );
      }
    }
    final next = nextBill(r, due);
    final done = r['end_date'] != null && next.isAfter(r.date('end_date'));
    await _db.update(
      'recurring_expenses',
      {
        'next_due_date': iso(next),
        'is_active': done ? 0 : 1,
        'updated_at': stamp(),
      },
      where: 'id=?',
      whereArgs: [r.id],
    );
  }

  Future<void> reconcile() async {
    for (final b in await _db.query(
      'recurring_expenses',
      where: 'is_active=1',
    )) {
      var due = b.date('next_due_date');
      if (b.yes('auto_record')) {
        while (!due.isAfter(day(now)) &&
            (b['end_date'] == null || !due.isAfter(b.date('end_date')))) {
          await _record(b, due, due);
          due = nextBill(b, due);
        }
      }
      if (b.yes('reminder_enabled') &&
          (b['end_date'] == null || !due.isAfter(b.date('end_date'))) &&
          !billAlarm(b, due).isAfter(now)) {
        await _event(
          'due/${b.id}/${iso(due)}',
          'bill',
          b.id,
          b.title,
          'Payment due on ${iso(due)}.',
        );
      }
    }
    for (final r in await _db.query('reminders', where: 'is_enabled=1')) {
      final time = reminderTime(r, now, previous: true);
      if (time != null) {
        await _event(
          'remind/${r.id}/${time.toIso8601String()}',
          'reminder',
          r.id,
          r.title,
          r.str('description'),
        );
      }
    }
    for (final b in await Queries(_db).budgets()) {
      if (!b.yes('is_active') ||
          !b.yes('alerts') ||
          !budgetSpan(b).contains(now)) {
        continue;
      }
      final used = b.numAt('spent'), warning = b.numAt('alert_threshold');
      for (final threshold in {warning, 100}) {
        if (used * 100 >= b.amount * threshold) {
          await _event(
            'budget/${b.id}/${b['start_date']}/${b['end_date']}/$threshold',
            'budget',
            b.id,
            b.str('name'),
            'Reached $threshold% of your ${money(b.amount)} limit.',
            push: true,
          );
        }
      }
    }
  }

  Future<void> replace(Map<String, List<RowData>>? backup) async {
    for (final table in tables.reversed) {
      await _db.delete(table);
    }
    if (backup == null) {
      await seed(_db);
      return;
    }
    final batch = _db.batch();
    for (final table in tables) {
      for (final r in backup[table]!) {
        batch.insert(table, r);
      }
    }
    await batch.commit(noResult: true);
  }

  Future<void> insertExpenses(List<RowData> rows) async {
    final batch = _db.batch();
    final date = stamp();
    for (final row in rows) {
      batch.insert('expenses', {
        'id': uid(),
        ...row,
        'created_at': date,
        'updated_at': date,
      });
    }
    await batch.commit(noResult: true);
  }
}
