# SQLite storage

The schema and ordered migrations are in [database.dart](../lib/data/database.dart). Production opens `daily.db` under Android's app-private database directory. Each connection enables foreign keys. Sqflite manages the schema version and wraps creation and upgrades in transactions. The app does not use a destructive downgrade handler.

## Records

| Table | Key and contents | Invariants |
| --- | --- | --- |
| categories | Stable text ID, name, icon key, six-digit RGB, default/archive flags, sort order | A partial unique index covers trimmed, lowercased active names. The UI archives referenced categories. |
| expenses | UUID, title, amount_minor, currency_code, category_id, payment_method, merchant_name, notes, expense_date, optional template and occurrence key | Positive integer paise, INR only. A unique occurrence key prevents the same automatic payment twice. Deleting a template clears its foreign key while preserving the expense. |
| budgets | UUID, name, nullable category_id, amount_minor, period_type, start_date, end_date, alert_threshold, alerts, is_active | Inclusive period. Insert and update triggers reject overlapping active periods with the same scope and period type. |
| recurring_expenses | UUID, common expense fields, frequency, interval_value, start_date, next_due_date, optional end_date, auto_record, reminder_enabled, reminder_offset, is_active | The anchor day comes from start_date. Intervals are positive. Templates contribute zero until recorded. |
| reminders | UUID, title, description, reminder_type, optional related_entity_id, scheduled_at, recurrence_rule, unique notification_id, is_enabled | Local wall time, independent of Android permission. |
| notifications | UUID, title, message, notification_type, related_entity_id, is_read, created_at | Application activity. A deleted target opens an unavailable state. |
| preferences | Setting name and value | Allowlisted non-secret strings. Defaults live in the domain module. |
| events | Stable text event ID | Prevents repeat budget alerts and re-adding reconciled activity after the user clears history. |

The first five tables have UTC creation and modification timestamps. Expenses use local calendar days formatted as YYYY-MM-DD. Reminders keep local wall time and are converted to the current IANA time zone during scheduling. SQL indexes cover dates, category/date, payment/date, due bills, reminder times, unique occurrences and activity times.

## Changes and recovery

- Schema 1 creates the core tables, overlap triggers and 14 default categories. Schema 2 adds the event ledger and due/activity indexes. The migration test opens a populated version 1 database with version 2 and checks the original expense.
- The repository serializes writes. Each write, recurring reconciliation, event generation and metadata refresh shares one SQLite transaction. OS scheduling runs after commit. On failure SQLite rolls back the whole write. A scheduling failure leaves saved data available.
- Automatic occurrences use the template ID and scheduled day. The next due date advances in the same transaction. Manual payments verify the expected due date and use the day marked paid. Removing a recorded expense does not rewind its template.
- Budget amounts use independent sums of matching expenses. A warning can fire once for each budget ID, date range and percentage, including the 100% milestone. Multiple scopes never increase the spending total.
- The JSON backup format version is independent of the schema version. The importer validates field sets, value types, relationships, currency, dates, categories, preference values and identifiers before showing a preview. SQLite constraints run again during replacement. Tables are cleared child-first and imported parent-first. The event ledger is included. Device authentication settings stay in secure storage.

