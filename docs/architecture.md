# Architecture and design

## Runtime

Android starts a FlutterFragmentActivity. The entry point loads secure lock configuration, opens the database, initializes the Android notification adapter and reconciles due records. Startup failures expose retry without deleting any data. A Riverpod ProviderScope injects the session and device lock.

| Folder | Responsibility |
| --- | --- |
| lib/app | GoRouter routes, four persistent stateful branches, lifecycle handling, Material theme and Riverpod queries |
| lib/core | Shared panels, badges, forms, picker sheets, confirmations, loading and error states |
| lib/domain | Money, calendar intervals, immutable record filters, recurrence, schedules and report rules |
| lib/data | Database schema, migrations, repository interface, transactional writes and parameterized queries |
| lib/features | Onboarding, dashboard, expenses, reports, budgets, bills, categories, reminders, settings, security and file transfer |
| lib/services | Android notification channels, time zones, permission state and schedule reconciliation |
| android/app/src/main/res | Native splash, vector icons, adaptive and monochrome resources |
| assets/fonts | Inter variable font and SIL Open Font License |

The state notifier publishes a new view after writes. Dependent queries react through Riverpod families. Views hold small configuration lists and activity, while transaction pages read 50 records at a time with one row of context for date headers. Filters share a parameterized predicate. Search uses a 280 ms debounce. Report totals group matching rows by calendar day, method and category. CSV and JSON conversions run in Dart isolates.

## Dependencies

The lockfile pins resolved versions. This SDK's generated Material package is `material_ui`. Riverpod supplies state and injection, GoRouter manages navigation, sqflite handles Android SQL and sqflite_common_ffi drives host tests. Path locates the database, synchronized serializes mutations, uuid supplies IDs, intl formats dates and Indian grouping, and fl_chart provides the donut and trend line. Native Flutter controls build the daily bars and their accessible tap targets.

[flutter_local_notifications](https://pub.dev/packages/flutter_local_notifications) handles channels, boot recovery and inexact scheduling with timezone and flutter_timezone. [local_auth](https://pub.dev/packages/local_auth) supplies the Android verification prompt. flutter_secure_storage stores the lock timeout. The CSV codec, [file_picker](https://pub.dev/packages/file_picker) and [share_plus](https://pub.dev/packages/share_plus) handle scoped file access and sharing. Preferences use SQLite for atomic restores. Native vector resources and icon glyphs remove the need for runtime image or font downloads.

## Stitch implementation

The supplied design system, all 24 HTML references and the wallet JPEG were reviewed. The app uses native Flutter layouts. Inter, tabular amounts, emerald surfaces, neutral outlines, category colours and the 4 dp spacing rhythm follow the supplied system. The wallet and rupee coin are expressed as Android vector paths. Onboarding uses layered local Material glyphs. Additional management screens extend the same controls.

- Weekly and monthly reports use one period-aware view. Category and payment details reuse the drill-down route. Both the detailed form and shortcut sheet use one expense editor.
- The initial dashboard is empty. Example transactions, static dates and placeholder percentages from the references are excluded.
- The quick sheet expands in place. If a user omits a title, the selected category supplies it. The history tab starts on all dates. The report filter supports custom ranges using native date dialogs.
- Small screens stack figures and reduce navigation labels. Long charts and chip rows scroll horizontally. The text breakdown supports reading or selecting chart entries without relying on colour.
- Registration, external clients, SMS access, background polling and external font providers are absent. This is a manual cash and payment ledger.

