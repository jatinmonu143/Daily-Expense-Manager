import 'dart:io';

import 'package:daily_expense_manager/data/database.dart';
import 'package:daily_expense_manager/data/repository.dart';
import 'package:daily_expense_manager/domain/ledger.dart';
import 'package:daily_expense_manager/domain/schedules.dart';
import 'package:daily_expense_manager/features/transfer/codec.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const expense = {
  'title': 'Chai',
  'amount_minor': 2550,
  'category_id': 'chai',
  'payment_method': 'UPI',
  'expense_date': '2024-03-01',
};
const budget = {
  'name': 'March',
  'amount_minor': 3000,
  'period_type': 'Monthly',
  'alert_threshold': 80,
  'start_date': '2024-03-01',
  'end_date': '2024-03-31',
};
const bill = {
  'id': 'rent',
  'title': 'Rent',
  'amount_minor': 5000,
  'category_id': 'household',
  'payment_method': 'Cash',
  'frequency': 'Monthly',
  'interval_value': 1,
  'next_due_date': '2024-01-31',
  'start_date': '2024-01-31',
  'auto_record': 1,
  'reminder_enabled': 1,
  'reminder_offset': 1,
  'is_active': 1,
};
final now = DateTime(2024, 3, 31, 12);
void main() {
  sqfliteFfiInit();
  test('Exact minor units, en_IN grouping and invalid amounts', () {
    expect(paise('25.5'), 2550);
    expect(paise('0.01'), 1);
    expect(money(123456789), '₹12,34,567.89');
    expect(paise(decimal(maxAmount)), maxAmount);
    for (final invalid in [
      '0',
      '-4',
      '2.005',
      '4.',
      '1e2',
      'NaN',
      '99999999999',
    ]) {
      expect(() => paise(invalid), throwsA(isA<InputError>()));
    }
  });
  test('Week boundaries, leap months and comparisons', () {
    expect(
      iso(period('This Week', DateTime(2024, 1, 1), 7).start),
      '2023-12-31',
    );
    expect(period('Last Month', now).days, 29);
    expect(period('This Year', now).days, 366);
    expect(prior(period('This Month', now), 'This Month').days, 29);
    expect(comparison(1, 0), 'No previous spending');
    expect(comparison(50, 100), '50.0% less');
    expect(() => parseDay('2023-02-29'), throwsA(isA<InputError>()));
  });
  test('Short months preserve the original due day and local clock', () {
    for (final d in [29, 30, 31]) {
      final feb = advance(DateTime(2023, 1, d), 'Monthly', 1, d);
      expect(feb.day, 28);
      expect(advance(feb, 'Monthly', 1, d).day, d);
    }
    expect(
      advance(DateTime(2024, 2, 29), 'Yearly', 1, 29),
      DateTime(2025, 2, 28),
    );
    final r = {
      'scheduled_at': '2024-01-31T08:30:00.000',
      'recurrence_rule': 'Monthly',
      'is_enabled': 1,
      'reminder_type': 'daily',
      'notification_id': 5,
      'id': 'x',
    };
    final list = alarms([r], [], defaults, DateTime(2024, 2));
    expect(list.first.time, DateTime(2024, 2, 29, 8, 30));
    expect(list[1].time, DateTime(2024, 3, 31, 8, 30));
    expect(alarms([r], [], {...defaults, 'daily': 'no'}, now), isEmpty);
  });
  test('Budget states', () {
    expect([79, 80, 100, 101].map((n) => budgetStatus(n, 100, 80)), [
      'Within budget',
      'Approaching limit',
      'Budget reached',
      'Budget exceeded',
    ]);
  });
  test(
    'CSV formula escaping, round trip, duplicate detection and row errors',
    () {
      final row = {
        ...expense,
        'title': '=1+2',
        'category_name': 'Chai & Coffee',
        'notes': 'a,b\nline',
        'merchant_name': ' @SUM(A)',
      };
      final csv = encodeCsv([row, row]);
      expect(csv, contains("'=1+2"));
      expect(csv, contains("' @SUM"));
      final plan = parseCsv(
        '$csv\r\n2024-02-30,x,1,Chai & Coffee,Cash,,\n2024-03-01,y,2,X,UPI,,',
        [
          {'id': 'chai', 'name': 'Chai & Coffee'},
        ],
        [],
      );
      expect(plan.valid.single.title, '=1+2');
      expect(plan.valid.single['notes'], 'a,b\nline');
      expect(plan.duplicates.length, 1);
      expect(plan.errors.length, 2);
      expect(() => parseCsv('bad,header', [], []), throwsA(isA<InputError>()));
    },
  );
  test('Migration keeps persisted expenses across a reopen', () async {
    final dir = Directory.systemTemp.createTempSync('daily-test');
    final path = '${dir.path}/test.db';
    final old = await openLedger(
      factory: databaseFactoryFfi,
      location: path,
      version: 1,
    );
    await old.insert('expenses', {
      'id': 'migration',
      ...expense,
      'created_at': stamp(),
      'updated_at': stamp(),
    });
    await old.close();
    final db = await openLedger(factory: databaseFactoryFfi, location: path);
    expect((await db.query('expenses')).single.amount, 2550);
    expect(await db.getVersion(), 2);
    expect(await db.query('events'), isEmpty);
    await db.close();
    dir.deleteSync(recursive: true);
  });
  group('SQLite', () {
    late Database db;
    late SqlLedger repo;
    final events = <RowData>[];
    Future<void> write(Future<void> Function(Writer) action) async {
      await repo.refresh(change: action, now: now, outgoing: events);
    }

    setUp(() async {
      events.clear();
      db = await openLedger(
        factory: databaseFactoryFfi,
        location: inMemoryDatabasePath,
      );
      repo = SqlLedger(db);
    });
    tearDown(() async => db.close());
    test('Empty seed, archive, search, totals and constraints', () async {
      expect((await db.query('categories')).length, 14);
      expect(await db.query('expenses'), isEmpty);
      await write((w) => w.save('expenses', expense));
      await write((w) => w.toggle('categories', 'chai', 'is_archived', true));
      expect((await repo.queries.history(filter(search: 'coffee'))).length, 1);
      final t = await repo.queries.totals(
        filter(payment: 'UPI', range: period('This Month', now)),
      );
      expect(t.average, 2550);
      expect(t.top, 'chai');
      expect(t.perDay(period('This Month', now), now), 82);
      expect((await repo.queries.history(filter(min: 2551))), isEmpty);
      await expectLater(
        db.delete('categories', where: 'id=?', whereArgs: ['chai']),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        write((w) => w.save('expenses', {...expense, 'amount_minor': 0})),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        write(
          (w) => w.save('expenses', {...expense, 'expense_date': '2024-04-01'}),
        ),
        throwsA(isA<InputError>()),
      );
    });
    test(
      'Overlaps rejected and clearing history does not reissue alerts',
      () async {
        await write((w) => w.save('budgets', budget));
        await expectLater(
          write((w) => w.save('budgets', budget)),
          throwsA(isA<InputError>()),
        );
        await write((w) => w.save('expenses', expense));
        expect(events.length, 1);
        await write((w) => w.clearAlerts());
        expect(events.length, 1);
        await write((w) => w.save('expenses', expense));
        expect(events.length, 2);
      },
    );
    test('Catch-up and manual payments are idempotent', () async {
      await write((w) => w.save('recurring_expenses', bill));
      await write((w) => w.preferences({'week': 'Sunday'}));
      final rows = await repo.queries.history(filter());
      expect(rows.map((e) => e['expense_date']), [
        '2024-03-31',
        '2024-02-29',
        '2024-01-31',
      ]);
      await write(
        (w) => w.save('recurring_expenses', {
          ...bill,
          'id': 'manual',
          'auto_record': 0,
        }),
      );
      await write((w) => w.pay('manual', '2024-01-31'));
      await expectLater(
        write((w) => w.pay('manual', '2024-01-31')),
        throwsA(isA<InputError>()),
      );
      expect((await db.query('expenses')).length, 4);
    });
    test('Restore is validated and rolls back on failure', () async {
      await write((w) async {
        await w.save('expenses', expense);
        await w.save('budgets', budget);
        await w.save('recurring_expenses', bill);
        await w.preferences({'theme': 'Dark'});
      });
      final json = encodeBackup(await repo.backup());
      expect(
        () => decodeBackup(json.replaceFirst('"INR"', '"USD"')),
        throwsA(isA<InputError>()),
      );
      expect(() => decodeBackup('{}'), throwsA(isA<InputError>()));
      final data = decodeBackup(json);
      await write((w) => w.replace(null));
      expect(await db.query('expenses'), isEmpty);
      await write((w) => w.replace(data));
      expect((await db.query('expenses')).length, 4);
      final broken = {
        ...data,
        'expenses': [...data['expenses']!, data['expenses']!.first],
      };
      await expectLater(
        write((w) => w.replace(broken)),
        throwsA(isA<DatabaseException>()),
      );
      expect((await db.query('expenses')).length, 4);
    });
    test('10,000 rows, indexed ranges, text search and paginated history', () async {
      final rows = [
        for (var i = 0; i < 10000; i++)
          {
            ...expense,
            'title': 'Tea $i',
            'amount_minor': i + 1,
            'category_id': seeds[i % 14].$1,
            'expense_date': iso(shift(now, -(i % 365))),
            'payment_method': payments[i % 6],
          },
      ];
      final watch = Stopwatch()..start();
      await write((w) => w.insertExpenses(rows));
      final inserted = watch.elapsedMilliseconds;
      final t = await repo.queries.totals(filter());
      expect(t.count, 10000);
      expect(t.total, 50005000);
      expect(t.highest, 10000);
      expect(
        (await repo.queries.history(
          filter(sort: 'Highest'),
          limit: 50,
          offset: 100,
        )).first.amount,
        9900,
      );
      expect(
        (await repo.queries.history(filter(search: 'Tea 9999'))).length,
        1,
      );
      final month = await repo.queries.totals(
        filter(range: period('This Month', now)),
      );
      expect(month.count, greaterThan(800));
      debugPrint(
        '10k fixture insert $inserted ms, aggregate + page + search + month ${watch.elapsedMilliseconds - inserted} ms.',
      );
    });
  });
}
