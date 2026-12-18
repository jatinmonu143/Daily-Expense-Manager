import 'dart:convert';

import 'package:csv/csv.dart';

import '../../data/database.dart';
import '../../domain/ledger.dart';

typedef Backup = Map<String, List<RowData>>;
String encodeBackup(Backup data) => jsonEncode({
  'format': 'daily-expense-manager',
  'version': 1,
  'created_at': stamp(),
  'data': data,
});
const _common = 'id created_at updated_at';
const _entry =
    '$_common title category_id payment_method merchant_name notes amount_minor';
const _columns = {
  'categories':
      '$_common name icon_key color_hex is_default is_archived sort_order',
  'expenses':
      '$_entry currency_code expense_date recurring_expense_id recurring_occurrence_key',
  'recurring_expenses':
      '$_entry frequency interval_value start_date next_due_date end_date auto_record reminder_enabled reminder_offset is_active',
  'budgets':
      '$_common name category_id amount_minor period_type start_date end_date alert_threshold alerts is_active',
  'reminders':
      '$_common title description reminder_type related_entity_id scheduled_at recurrence_rule notification_id is_enabled',
  'notifications':
      'id title message notification_type related_entity_id is_read created_at',
  'preferences': 'id value',
  'events': 'id',
};
const _bits = {
  'is_default',
  'is_archived',
  'auto_record',
  'reminder_enabled',
  'is_active',
  'alerts',
  'is_enabled',
  'is_read',
};
const _numbers = {
  'sort_order',
  'amount_minor',
  'interval_value',
  'reminder_offset',
  'alert_threshold',
  'notification_id',
};
const _nullable = {
  'expenses.recurring_expense_id',
  'expenses.recurring_occurrence_key',
  'budgets.category_id',
  'recurring_expenses.end_date',
  'reminders.related_entity_id',
  'notifications.related_entity_id',
};
bool _identifier(String s) => RegExp(r'^[A-Za-z0-9_-]{1,100}$').hasMatch(s);
void _check(bool ok) {
  require(
    ok,
    'Invalid backup. Check its format, fields and referenced records.',
  );
}

Backup decodeBackup(String text) {
  try {
    final obj = jsonDecode(text) as RowData;
    require(
      obj['version'] == 1 && obj['format'] == 'daily-expense-manager',
      'Unsupported backup version or format.',
    );
    _check(DateTime.tryParse(obj.str('created_at')) != null);
    final data = obj['data'] as RowData;
    final result = <String, List<RowData>>{};
    final keys = <String, Set<String>>{};
    final names = <String>{}, occurrences = <String>{};
    final notificationIds = <int>{};
    for (final table in tables) {
      final fields = _columns[table]!.split(' ');
      final rows = (data[table] as List).cast<RowData>();
      keys[table] = {};
      for (final r in rows) {
        _check(
          r.length == fields.length &&
              fields.every(r.containsKey) &&
              keys[table]!.add(r.id),
        );
        if (table != 'events') _check(_identifier(r.id));
        for (final k in fields) {
          final v = r[k];
          if (v == null && _nullable.contains('$table.$k')) continue;
          if (_bits.contains(k)) {
            _check(v is int && (v == 0 || v == 1));
          } else if (_numbers.contains(k)) {
            _check(v is int && v >= 0 && v <= maxAmount);
          } else {
            _check(v is String);
            if (k.endsWith('_date')) parseDay(r.str(k));
            if (k.endsWith('_at')) _check(DateTime.tryParse(r.str(k)) != null);
            if (k == 'title' || k == 'name') _check(r.str(k).trim().isNotEmpty);
          }
        }
        if (r['category_id'] != null) {
          _check(keys['categories']!.contains(r.category));
        }
        if (r.containsKey('amount_minor')) _check(r.amount > 0);
        if (r.containsKey('payment_method')) {
          _check(payments.contains(r.str('payment_method')));
        }
        switch (table) {
          case 'categories':
            _check(
              iconKeys.contains(r.str('icon_key')) &&
                  RegExp(r'^[0-9A-F]{6}$').hasMatch(r.str('color_hex')),
            );
            if (!r.yes('is_archived')) {
              _check(names.add(r.str('name').toLowerCase().trim()));
            }
          case 'expenses':
            _check(r['currency_code'] == 'INR');
            if (r['recurring_expense_id'] != null) {
              _check(
                keys['recurring_expenses']!.contains(
                  r.str('recurring_expense_id'),
                ),
              );
            }
            if (r['recurring_occurrence_key'] != null) {
              _check(occurrences.add(r.str('recurring_occurrence_key')));
            }
          case 'recurring_expenses':
            _check(
              frequencies.contains(r['frequency']) &&
                  r.numAt('interval_value') >= 1 &&
                  r.numAt('interval_value') <= 365 &&
                  r.numAt('reminder_offset') <= 31 &&
                  !r.date('next_due_date').isBefore(r.date('start_date')),
            );
            if (r['end_date'] != null) {
              _check(
                !r.date('end_date').isBefore(r.date('start_date')) &&
                    (!r.yes('is_active') ||
                        !r.date('end_date').isBefore(r.date('next_due_date'))),
              );
            }
          case 'budgets':
            _check(
              budgetPeriods.contains(r['period_type']) &&
                  budgetSpan(r).days > 0 &&
                  r.numAt('alert_threshold') >= 1 &&
                  r.numAt('alert_threshold') <= 100,
            );
          case 'reminders':
            final time = DateTime.parse(r.str('scheduled_at'));
            _check(
              !time.isUtc &&
                  time.year >= 1900 &&
                  time.year < 2200 &&
                  repeatOptions.contains(r['recurrence_rule']) &&
                  ['daily', 'custom', 'bill'].contains(r['reminder_type']) &&
                  notificationIds.add(r.numAt('notification_id')) &&
                  r.numAt('notification_id') <= 0x7fffffff,
            );
          case 'notifications':
            _check(
              [
                    'expense',
                    'budget',
                    'reminder',
                    'bill',
                  ].contains(r['notification_type']) &&
                  _identifier(r.str('related_entity_id')),
            );
          case 'preferences':
            _check(defaults.containsKey(r.id));
            final valid = switch (r.id) {
              'payment' => payments,
              'week' => weekDays,
              'theme' => ['System', 'Light', 'Dark'],
              'format' => formats,
              'name' => [r.str('value')],
              _ => ['yes', 'no'],
            };
            _check(valid.contains(r['value']));
        }
      }
      result[table] = rows;
    }
    _check(result['categories']!.isNotEmpty);
    return result;
  } on InputError {
    rethrow;
  } catch (_) {
    throw const InputError('Unreadable or incomplete JSON backup.');
  }
}

const csvHeader = [
  'date',
  'title',
  'amount',
  'category',
  'payment_method',
  'merchant',
  'notes',
];
final _unsafe = RegExp(r"^(?:[\t\r\n]|\s*[=+@\-'＝＋－＠])");
String safeCell(String s) => _unsafe.hasMatch(s) ? "'$s" : s;
String _text(String s) =>
    s.startsWith("'") && _unsafe.hasMatch(s.substring(1)) ? s.substring(1) : s;
String encodeCsv(List<RowData> rows) => const ListToCsvConverter().convert([
  csvHeader,
  for (final r in rows)
    [
      r.str('expense_date'),
      safeCell(r.title),
      decimal(r.amount),
      safeCell(r.str('category_name')),
      r.str('payment_method'),
      safeCell(r.str('merchant_name')),
      safeCell(r.str('notes')),
    ],
]);
String signature(RowData r) => jsonEncode([
  r['expense_date'],
  r.title,
  r.amount,
  r.category,
  r['payment_method'],
  r['merchant_name'],
  r['notes'],
]);

class ImportPlan {
  final List<RowData> valid = [], duplicates = [];
  final List<String> errors = [];
  int get count => valid.length + duplicates.length + errors.length;
}

ImportPlan parseCsv(
  String content,
  List<RowData> categories,
  List<RowData> existing,
) {
  final rows =
      const CsvToListConverter(
        shouldParseNumbers: false,
        allowInvalid: false,
        eol: '\n',
      ).convert<String>(
        content.replaceFirst('\ufeff', '').replaceAll('\r\n', '\n'),
      );
  require(
    rows.isNotEmpty && jsonEncode(rows.first) == jsonEncode(csvHeader),
    'Expected CSV header ${csvHeader.join(',')}.',
  );
  final names = {
    for (final c in categories)
      if (!c.yes('is_archived')) c.str('name').toLowerCase(): c.id,
  };
  final seen = existing.map(signature).toSet();
  final plan = ImportPlan();
  for (final (i, cells) in rows.skip(1).indexed) {
    try {
      require(cells.length == 7, 'Expected 7 columns.');
      final [date, title, value, category, payment, merchant, notes] = cells
          .map(_text)
          .toList();
      require(title.trim().isNotEmpty, 'Missing title.');
      require(!parseDay(date).isAfter(day(DateTime.now())), 'Future date.');
      require(payments.contains(payment), 'Unknown payment method.');
      final id = names[category.trim().toLowerCase()];
      require(id != null, 'Unknown or archived category.');
      final row = {
        'title': title.trim(),
        'expense_date': date,
        'amount_minor': paise(value),
        'category_id': id,
        'payment_method': payment,
        'merchant_name': merchant,
        'notes': notes,
      };
      if (seen.add(signature(row))) {
        plan.valid.add(row);
      } else {
        plan.duplicates.add(row);
      }
    } on InputError catch (e) {
      plan.errors.add('Row ${i + 2} · ${e.message}');
    }
  }
  return plan;
}
