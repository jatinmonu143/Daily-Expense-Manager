# Daily Expense Manager

An offline Android expense tracker in Flutter. It records Indian rupees, groups transactions by calendar day, and keeps data in private SQLite storage. Cash, UPI, debit card, credit card, bank transfer and other payments are entered manually. No account or bank connection is needed.

[Architecture and design](docs/architecture.md) · [Database and migrations](docs/database.md) · [QA report](docs/qa.md) · [Checklist](docs/checklist.md)

## Local delivery

The packaged handoff is in `deliverables/` alongside the source checkout. Use the file ending in `-debug.apk` for local installation. The `-unsigned.apk` and `-unsigned.aab` artifacts require release signing. The source ZIP includes the Android wrapper, lockfile, assets, tests and documentation. It excludes machine-specific paths, build caches, credentials and binary outputs. Verify packaged files from that folder with `shasum -a 256 -c SHA256SUMS`.

## Using the app

- **Home** shows spending, today's total, the current week, a monthly budget, six quick actions, category filters, recent expenses and the next bill. Tap a shortcut for a preselected expense or use **Add Expense** for the full form.
- **Expenses** searches title, notes, merchant and category. Use the filter icon for dates, amounts, payment type, category and sort order. Tap a row to edit, duplicate or delete it. Duplicates require an explicit save.
- **Reports** offers today, this or last week, this or last month, this year and custom dates. Choose a day, trend point, donut segment, category or payment method to explore it. The export icon uses the current report filters.
- **More** contains budgets, recurring bills, categories, reminders, notification preferences, appearance, general preferences, privacy controls and data tools.

Figures in the following widget-test previews use temporary test data. A new installation only seeds the category list.

| Home | Reports | Dark theme |
| --- | --- | --- |
| ![Home](docs/previews/home.png) | ![Reports](docs/previews/reports.png) | ![Dark theme](docs/previews/dark.png) |

## Install and develop

Use Flutter stable 3.50.0 with Dart 3.14, Android platform 37, Build Tools 36.0.0 and a Java runtime compatible with the wrapper. This checkout was tested with JDK 23, Gradle 9.5.0 and Android Gradle Plugin 9.3.1. Android 7.0 (API 24) is the minimum. The app targets API 36. The project uses Kotlin's Java 17 bytecode target and core library desugaring.

Install the Flutter and Android SDKs, accept Android SDK licences and start an Android device or emulator. The initial dependency download needs network access on the development machine. Run these commands from the repository root.

```sh
flutter doctor -v
flutter pub get
flutter devices
flutter run
```

To install a built development APK on a test device with USB debugging enabled, run `adb install -r build/app/outputs/flutter-apk/app-debug.apk`. The Flutter debug and profile manifests allow developer tooling to connect. The main manifest does not request internet access. A shipping build should use a private release key.

## Development checks

```sh
dart format .
flutter analyze
flutter test
flutter test integration_test -d emulator-5554
```

Use a clean disposable Android test profile, substituting the ID from `flutter devices`. The cold-start check expects first launch. The integration runner installs test code under the app ID and may remove the package on completion. Never run it against a personal expense ledger. For test-only preview PNGs use `flutter test test/widgets_test.dart --dart-define=PREVIEW=true` and inspect `build/previews`. The host SQLite workload inserts 10,000 test records into an in-memory database.

## Data and behaviour

The entry point is `lib/main.dart`. Routes and state live in `lib/app`, shared presentation in `lib/core`, business rules in `lib/domain`, storage in `lib/data`, Android alerts in `lib/services` and screens in `lib/features`. Assets, Android configuration, tests and integration tests are in `assets`, `android`, `test` and `integration_test`.

The version 2 database stores categories, expenses, budgets, recurring templates, reminders, notifications, ordinary preferences and alert deduplication keys. [Schema details](docs/database.md) cover constraints and upgrades. Amounts use integer paise. For example, ₹25.50 is 2550. Individual amounts allow ten whole digits and up to two decimal places. The default week starts on Monday. Periods include both endpoints. Current daily averages divide by elapsed days, including today. Prior comparisons use the preceding calendar week, month or year, or the preceding equal number of days for custom ranges.

Weekly and monthly budgets apply to the selected calendar window. Create a new budget for a later window. Category and overall budgets can coexist and never add duplicate spending. The default warning is 80%. Marking a bill paid records it on the payment date. Automatic bills record due occurrences on their scheduled dates when the app runs. Resuming an automatic bill catches up missed payments. Monthly and yearly dates clamp to the last valid day and return to the original anchor when possible. Templates never transfer money.

## Reminders

Create a reminder or enable bill or budget alerts to see the Android permission explanation. Four channels separate daily recording, bills, custom reminders and budget alerts. Review **More → Notification preferences** and Android's per-app notification settings if alerts are disabled. The bell displays app activity and due reminders. It is not proof that Android displayed each notification.

The app schedules inexact alarms in local time. No exact alarm permission is requested. Daily and weekly reminders use repeating schedules. Monthly reminders and automatic bills queue up to 12 future occurrences each, with the earliest 200 requests scheduled across the app. Manual bills track their next payment. Open the app periodically to replenish schedules and after changing time zones. The boot receiver restores pending alarms when Android permits. Changes to reminders cancel obsolete schedules.

[Android alarm behaviour](https://developer.android.com/develop/background-work/services/alarms/schedule) allows delays. Doze, vendor battery rules, force-stop, reboot state, permission changes and clock changes can affect delivery. Android does not guarantee background database execution. Reconciliation runs at startup, on resume, on writes and while the foreground app remains open.

## Backups and CSV

**More → Backup & restore** creates a version 1 JSON file with a UTC creation time and all ledger tables, including preferences and activity. Save it to a private destination with the Android document picker or use the share sheet. To restore, select a compatible file, review the record counts and confirm replacement. Existing local records are replaced transactionally. A failed database operation rolls back. After success the app reconciles bills and reschedules reminders. Secure credentials and lock configuration are excluded.

**More → Import & export** accepts UTF-8 CSV files with this exact header and order.

```csv
date,title,amount,category,payment_method,merchant,notes
2026-01-02,Morning chai,25.50,Chai & Coffee,UPI,Tea stall,
```

Use YYYY-MM-DD dates through today. Enter positive rupee amounts without grouping commas or a currency symbol. Use an active category name and one of `Cash`, `UPI`, `Debit Card`, `Credit Card`, `Bank Transfer` or `Other`. Merchant and notes may be empty. Quote cells containing commas, quotes or newlines. Spreadsheet-sensitive text is escaped on export. The preview identifies invalid rows and flags equal dates, titles, amounts, categories, payment methods, merchants and notes as duplicates. Duplicates are skipped by default. Import results report added and skipped counts. JSON preserves category identities and template links. CSV transfers individual expenses only. Imports are capped at 50 MiB.

## Privacy and limits

Financial data stays on this device unless you export it. The optional lock uses Android biometric or device credentials with immediate, 1, 5 or 15 minute timeouts. Configure an Android screen lock first. The timeout is stored in secure storage. SQLite itself is unencrypted. Device compromise, privileged access or an unlocked device may expose records. Android backups are disabled and the activity requests secure window protection. Exports are plaintext and may remain in the target location or receiving app after reset. Verify a private backup before resetting or uninstalling.

## Android builds and signing

```sh
flutter build apk --debug
flutter build apk --release
flutter build appbundle --release
```

Outputs live under `build/app/outputs/flutter-apk`, `build/app/outputs/apk/release` and `build/app/outputs/bundle/release`. Without signing configuration the release artifacts are unsigned. The debug build uses the Android development key. Application ID is `in.jatinkumar.daily_expense_manager`. Confirm ownership and uniqueness before publication.

For distribution, provision your own upload keystore outside the repository. If creating a new upload key, run `keytool -genkeypair -v -keystore "$HOME/daily-upload.jks" -alias daily-upload -keyalg RSA -keysize 3072 -validity 10000` and follow its prompts. Keep a protected backup. For an existing Play app, use its authorized upload key.

Create the ignored file `android/key.properties` on the build machine. Populate these fields locally using protected secrets.

```properties
storeFile=/absolute/path/to/upload.jks
keyAlias=daily-upload
storePassword=<local keystore password>
keyPassword=<local key password>
```

Rebuild both release targets. Verify APK signatures with `apksigner verify --verbose` and bundle signatures with `jarsigner -verify`. Keep keys and passwords out of version control. Test the signed build on representative physical devices before distribution.

