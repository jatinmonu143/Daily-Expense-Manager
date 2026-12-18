import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;

import '../domain/ledger.dart';

const tables = [
  'categories',
  'recurring_expenses',
  'expenses',
  'budgets',
  'reminders',
  'notifications',
  'preferences',
  'events',
];
const schemaVersion = 2;
const _audit = 'created_at TEXT NOT NULL, updated_at TEXT NOT NULL';
const _amount =
    "amount_minor INTEGER NOT NULL CHECK(typeof(amount_minor)='integer' AND amount_minor BETWEEN 1 AND $maxAmount)";
const _payment =
    "payment_method TEXT NOT NULL CHECK(payment_method IN ('Cash','UPI','Debit Card','Credit Card','Bank Transfer','Other'))";
const _entry =
    '''id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL CHECK(length(trim(title))>0),
 $_amount, category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT, $_payment,
 merchant_name TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '' ''';
final _v1 = [
  '''CREATE TABLE categories(id TEXT PRIMARY KEY NOT NULL,name TEXT NOT NULL CHECK(length(trim(name))>0),
 icon_key TEXT NOT NULL,color_hex TEXT NOT NULL,is_default INTEGER NOT NULL DEFAULT 0 CHECK(is_default IN(0,1)),
 is_archived INTEGER NOT NULL DEFAULT 0 CHECK(is_archived IN(0,1)),sort_order INTEGER NOT NULL, $_audit)''',
  'CREATE UNIQUE INDEX category_active ON categories(lower(trim(name))) WHERE is_archived=0',
  '''CREATE TABLE recurring_expenses($_entry,frequency TEXT NOT NULL CHECK(frequency IN ('Daily','Weekly','Monthly','Yearly','Custom')),
 interval_value INTEGER NOT NULL CHECK(interval_value BETWEEN 1 AND 365),
 start_date TEXT NOT NULL, next_due_date TEXT NOT NULL, end_date TEXT,
 auto_record INTEGER NOT NULL CHECK(auto_record IN (0,1)), reminder_enabled INTEGER NOT NULL CHECK(reminder_enabled IN(0,1)),
 reminder_offset INTEGER NOT NULL CHECK(reminder_offset BETWEEN 0 AND 31),
 is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN(0,1)), $_audit,
 CHECK(start_date<=next_due_date AND (end_date IS NULL OR end_date>=start_date)))''',
  '''CREATE TABLE expenses($_entry,currency_code TEXT NOT NULL DEFAULT 'INR' CHECK(currency_code='INR'),
 expense_date TEXT NOT NULL,recurring_expense_id TEXT REFERENCES recurring_expenses(id) ON DELETE SET NULL,
 recurring_occurrence_key TEXT UNIQUE, $_audit)''',
  'CREATE INDEX by_date ON expenses(expense_date DESC,created_at DESC)',
  'CREATE INDEX by_category ON expenses(category_id,expense_date)',
  'CREATE INDEX by_payment ON expenses(payment_method,expense_date)',
  '''CREATE TABLE budgets(id TEXT PRIMARY KEY NOT NULL,name TEXT NOT NULL CHECK(length(trim(name))>0),category_id TEXT REFERENCES categories(id) ON DELETE RESTRICT,
 $_amount,period_type TEXT NOT NULL CHECK(period_type IN ('Weekly','Monthly','Custom')),start_date TEXT NOT NULL,end_date TEXT NOT NULL,
 alert_threshold INTEGER NOT NULL CHECK(alert_threshold BETWEEN 1 AND 100),alerts INTEGER NOT NULL DEFAULT 1 CHECK(alerts IN(0,1)),is_active INTEGER NOT NULL DEFAULT 1 CHECK(is_active IN(0,1)),$_audit,CHECK(start_date<=end_date))''',
  for (final action in ['INSERT', 'UPDATE'])
    '''CREATE TRIGGER budget_${action.toLowerCase()} BEFORE $action ON budgets WHEN NEW.is_active=1 AND EXISTS(
 SELECT 1 FROM budgets WHERE id<>NEW.id AND is_active=1 AND category_id IS NEW.category_id AND period_type=NEW.period_type
 AND start_date<=NEW.end_date AND end_date>=NEW.start_date)
 BEGIN SELECT RAISE(ABORT,'overlapping budget'); END''',
  '''CREATE TABLE reminders(id TEXT PRIMARY KEY NOT NULL,title TEXT NOT NULL CHECK(length(trim(title))>0),description TEXT NOT NULL,
 reminder_type TEXT NOT NULL CHECK(reminder_type IN('daily','custom','bill')),related_entity_id TEXT,scheduled_at TEXT NOT NULL,
 recurrence_rule TEXT NOT NULL CHECK(recurrence_rule IN('Once','Daily','Weekly','Monthly')),notification_id INTEGER NOT NULL UNIQUE,
 is_enabled INTEGER NOT NULL CHECK(is_enabled IN(0,1)),$_audit)''',
  'CREATE INDEX by_schedule ON reminders(scheduled_at)',
  '''CREATE TABLE notifications(id TEXT PRIMARY KEY NOT NULL,title TEXT NOT NULL,message TEXT NOT NULL,notification_type TEXT NOT NULL,
 related_entity_id TEXT,is_read INTEGER NOT NULL DEFAULT 0 CHECK(is_read IN (0,1)),created_at TEXT NOT NULL)''',
  'CREATE TABLE preferences(id TEXT PRIMARY KEY NOT NULL,value TEXT NOT NULL)',
];
const _v2 = [
  'CREATE TABLE events(id TEXT PRIMARY KEY NOT NULL)',
  'CREATE INDEX by_due ON recurring_expenses(is_active,next_due_date)',
  'CREATE INDEX by_event ON notifications(created_at DESC)',
];
Future<void> seed(DatabaseExecutor db) async {
  final now = stamp();
  for (final (i, (id, name, color)) in seeds.indexed) {
    await db.insert('categories', {
      'id': id,
      'name': name,
      'icon_key': id,
      'color_hex': color,
      'is_default': 1,
      'sort_order': i,
      'created_at': now,
      'updated_at': now,
    });
  }
}

Future<void> migrate(DatabaseExecutor db, int old, int version) async {
  if (old < 1) {
    for (final sql in _v1) {
      await db.execute(sql);
    }
    await seed(db);
  }
  if (old < 2 && version >= 2) {
    for (final sql in _v2) {
      await db.execute(sql);
    }
  }
}

Future<Database> openLedger({
  DatabaseFactory? factory,
  String? location,
  int version = schemaVersion,
}) async {
  final f = factory ?? databaseFactory;
  return f.openDatabase(
    location ?? path.join(await f.getDatabasesPath(), 'daily.db'),
    options: OpenDatabaseOptions(
      version: version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys=ON'),
      onCreate: (db, v) => migrate(db, 0, v),
      onUpgrade: migrate,
    ),
  );
}
