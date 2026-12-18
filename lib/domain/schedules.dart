import 'ledger.dart';

int stableId(String value) {
  var hash = 17;
  for (final c in value.codeUnits) {
    hash = (hash * 31 + c) & 0x7fffffff;
  }
  return hash;
}

DateTime? reminderTime(RowData r, DateTime now, {bool previous = false}) {
  final first = DateTime.parse(r.str('scheduled_at'));
  if (first.isAfter(now)) return previous ? null : first;
  final rule = r.str('recurrence_rule');
  if (rule == 'Once') return previous ? first : null;
  final steps = switch (rule) {
    'Monthly' => (now.year - first.year) * 12 + now.month - first.month,
    'Weekly' => distance(first, now) ~/ 7,
    _ => distance(first, now),
  };
  DateTime at(int i) {
    final d = advance(first, rule, i, first.day);
    return DateTime(d.year, d.month, d.day, first.hour, first.minute);
  }

  final last = at(steps).isAfter(now) ? steps - 1 : steps;
  return at(previous ? last : last + 1);
}

DateTime billAlarm(RowData r, DateTime due) =>
    DateTime(due.year, due.month, due.day - r.numAt('reminder_offset'), 9);
typedef Alarm = ({
  int id,
  String kind,
  String title,
  String message,
  String target,
  DateTime time,
  String repeat,
});
List<Alarm> alarms(
  List<RowData> reminders,
  List<RowData> bills,
  Map<String, String> prefs,
  DateTime now,
) {
  final result = <Alarm>[];
  for (final r in reminders) {
    final kind = r.str('reminder_type');
    if (!r.yes('is_enabled') || prefs[kind] != 'yes') continue;
    var when = reminderTime(r, now);
    final rule = r.str('recurrence_rule');
    for (var i = 0; i < 12 && when != null; i++) {
      result.add((
        id: i == 0 ? r.numAt('notification_id') : stableId('${r.id}-$i'),
        kind: kind,
        title: r.title,
        message: r.str('description'),
        target: '/reminder/${r.id}',
        time: when,
        repeat: rule,
      ));
      if (rule != 'Monthly') break;
      when = reminderTime(r, when);
    }
  }
  if (prefs['bill'] == 'yes') {
    for (final b in bills.where(
      (r) => r.yes('is_active') && r.yes('reminder_enabled'),
    )) {
      var due = b.date('next_due_date');
      for (var i = 0; i < 12; i++) {
        if (b['end_date'] != null && due.isAfter(b.date('end_date'))) break;
        final when = billAlarm(b, due);
        if (when.isAfter(now)) {
          result.add((
            id: stableId('${b.id}/${iso(due)}'),
            kind: 'bill',
            title: b.title,
            message: 'Payment due on ${iso(due)}',
            target: '/bill/${b.id}',
            time: when,
            repeat: 'Once',
          ));
        }
        if (!b.yes('auto_record')) break;
        due = nextBill(b, due);
      }
    }
  }
  result.sort((a, b) => a.time.compareTo(b.time));
  return result.take(200).toList();
}
