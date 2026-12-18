import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

typedef RowData = Map<String, Object?>;

extension RowValues on RowData {
  String str(String key) => this[key] as String? ?? '';
  int numAt(String key) => this[key] as int? ?? 0;
  String get id => str('id');
  String get title => str('title');
  int get amount => numAt('amount_minor');
  String get category => str('category_id');
  bool yes(String key) => this[key] == 1;
  DateTime date(String key) => parseDay(str(key));
}

String uid() => const Uuid().v4();
String stamp() => DateTime.now().toUtc().toIso8601String();
const payments = [
  'Cash',
  'UPI',
  'Debit Card',
  'Credit Card',
  'Bank Transfer',
  'Other',
];
const frequencies = ['Daily', 'Weekly', 'Monthly', 'Yearly', 'Custom'];
const repeatOptions = ['Once', 'Daily', 'Weekly', 'Monthly'];
const periods = [
  'Today',
  'This Week',
  'Last Week',
  'This Month',
  'Last Month',
  'This Year',
  'Custom',
];
const budgetPeriods = ['Weekly', 'Monthly', 'Custom'];
const weekDays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const formats = ['d MMM yyyy', 'dd/MM/yyyy', 'yyyy-MM-dd'];
const defaults = <String, String>{
  'theme': 'System',
  'week': 'Monday',
  'payment': 'UPI',
  'format': 'd MMM yyyy',
  'onboarded': 'no',
  'name': '',
  'daily': 'yes',
  'bill': 'yes',
  'budget': 'yes',
  'custom': 'yes',
};
const seeds = [
  ('chai', 'Chai & Coffee', 'A16207'),
  ('snacks', 'Snacks', 'EA580C'),
  ('food', 'Food & Dining', 'DC2626'),
  ('petrol', 'Petrol & Fuel', '2563EB'),
  ('transport', 'Transport', '0891B2'),
  ('groceries', 'Groceries', '16A34A'),
  ('shopping', 'Shopping', '9333EA'),
  ('bills', 'Bills & Utilities', '475569'),
  ('mobile', 'Mobile & Internet', '4F46E5'),
  ('health', 'Health & Medical', 'DB2777'),
  ('entertainment', 'Entertainment', '7C3AED'),
  ('education', 'Education', '0D9488'),
  ('household', 'Household', '64748B'),
  ('other', 'Other', '78716C'),
];
const iconKeys = [
  'chai',
  'snacks',
  'food',
  'petrol',
  'transport',
  'groceries',
  'shopping',
  'bills',
  'mobile',
  'health',
  'entertainment',
  'education',
  'household',
  'other',
  'pets',
  'fitness',
  'gifts',
  'travel',
  'music',
  'savings',
];

class InputError implements Exception {
  final String message;
  const InputError(this.message);
  @override
  String toString() => message;
}

void require(bool ok, String message) {
  if (!ok) throw InputError(message);
}

const maxAmount = 999999999999;
int paise(String value, {bool zero = false}) {
  final parts = value.trim().split('.');
  require(
    RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(value.trim()),
    'Enter up to 10 digits and 2 decimal places.',
  );
  final result =
      int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
  require(zero || result > 0, 'Enter an amount above zero.');
  return result;
}

String decimal(int value) =>
    "${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}";
final _rupees = NumberFormat.decimalPattern('en_IN');
String money(int value) {
  final n = value.abs();
  return "${value < 0 ? '−' : ''}₹${_rupees.format(n ~/ 100)}${n % 100 == 0 ? '' : '.${(n % 100).toString().padLeft(2, '0')}'}";
}

DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
String iso(DateTime d) => d.toIso8601String().substring(0, 10);
DateTime parseDay(String text) {
  final d = DateTime.tryParse(text);
  require(
    d != null && d.year >= 1900 && d.year <= 2200 && iso(d) == text,
    'Invalid calendar date.',
  );
  return d!;
}

DateTime shift(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);
int distance(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
typedef Span = ({DateTime start, DateTime end});

extension SpanInfo on Span {
  int get days => distance(start, end) + 1;
  bool contains(DateTime d) => !day(d).isBefore(start) && !day(d).isAfter(end);
  String get label => days == 1
      ? DateFormat.yMMMd().format(start)
      : '${DateFormat(start.year == end.year ? 'd MMM' : 'd MMM y').format(start)} – ${DateFormat('d MMM y').format(end)}';
}

Span period(String key, DateTime at, [int week = 1]) {
  final d = day(at);
  switch (key) {
    case 'This Week':
    case 'Last Week':
      final first = shift(
        d,
        -((d.weekday - week) % 7) - (key == 'Last Week' ? 7 : 0),
      );
      return (start: first, end: shift(first, 6));
    case 'This Month':
    case 'Last Month':
      final m = d.month - (key == 'Last Month' ? 1 : 0);
      return (start: DateTime(d.year, m), end: DateTime(d.year, m + 1, 0));
    case 'This Year':
      return (start: DateTime(d.year), end: DateTime(d.year + 1, 1, 0));
    default:
      return (start: d, end: d);
  }
}

Span prior(Span s, String key) {
  if (key.endsWith('Month')) return period('Last Month', s.start);
  if (key == 'This Year') return period(key, DateTime(s.start.year - 1));
  return (start: shift(s.start, -s.days), end: shift(s.start, -1));
}

DateTime advance(DateTime current, String frequency, int every, int anchor) {
  if (frequency == 'Monthly' || frequency == 'Yearly') {
    final month = current.month + every * (frequency == 'Yearly' ? 12 : 1);
    return DateTime(
      current.year,
      month,
      anchor.clamp(1, DateTime(current.year, month + 1, 0).day),
    );
  }
  return shift(current, (frequency == 'Weekly' ? 7 : 1) * every);
}

DateTime nextBill(RowData bill, DateTime due) => advance(
  due,
  bill.str('frequency'),
  bill.numAt('interval_value'),
  bill.date('start_date').day,
);
Span budgetSpan(RowData r) =>
    (start: r.date('start_date'), end: r.date('end_date'));
String budgetStatus(int spent, int limit, int warning) => spent > limit
    ? 'Budget exceeded'
    : spent == limit
    ? 'Budget reached'
    : spent * 100 >= limit * warning
    ? 'Approaching limit'
    : 'Within budget';
String comparison(int total, int previous) => previous == 0
    ? (total == 0 ? 'No change' : 'No previous spending')
    : total == previous
    ? 'No change'
    : '${((total - previous).abs() * 100 / previous).toStringAsFixed(1)}% ${total < previous ? 'less' : 'more'}';
typedef Filter = ({
  Span? range,
  String? category,
  String? payment,
  String search,
  int? min,
  int? max,
  String sort,
});
Filter filter({
  Span? range,
  String? category,
  String? payment,
  String search = '',
  int? min,
  int? max,
  String sort = 'Newest',
}) => (
  range: range,
  category: category,
  payment: payment,
  search: search,
  min: min,
  max: max,
  sort: sort,
);

class Totals {
  final int total, count, highest;
  final Map<String, int> categories, methods, daily;
  const Totals(
    this.total,
    this.count,
    this.highest,
    this.categories,
    this.methods,
    this.daily,
  );
  int get average => count == 0 ? 0 : (total / count).round();
  int perDay(Span span, DateTime now) =>
      (total / (span.contains(now) ? distance(span.start, now) + 1 : span.days))
          .round();
  String? get top => categories.keys.firstOrNull;
}
