# Verification report

Tested 18 December 2026 in the local macOS arm64 workspace. The original repository contained only Git metadata. No personal transaction data was used. Production initialization seeds 14 categories and zero transactions.

## Environment

| Component | Observed configuration |
| --- | --- |
| Flutter / Dart | Stable 3.50.0 / 3.14.0 |
| Android SDK | Platforms through 37.0, Build Tools 36.0.0, command-line tools 22.0, licences accepted |
| Platform tools | ADB 1.0.41, 33.0.2-8557947 |
| Java / Android build | Homebrew OpenJDK 23.0.2, Java 17 bytecode, Gradle wrapper 9.5.0, AGP 9.3.1 |
| Android target | Minimum 24, target 36, compile 37 |
| Android testing | Temporary Pixel 3a profile, Android 13 API 33, arm64-v8a, software graphics |
| Signing | Android debug key for development. No project upload keystore or signing properties supplied. |

Flutter Doctor reported a healthy Android toolchain. CocoaPods was missing for Apple development, outside this Android project. No physical Android device was connected. The installed emulator 31.2.10 could not initialize its macOS rendering libraries. A checksum-verified official emulator was run from temporary storage. The original AVD was opened read-only. It lacked installation space, so the app tests ran on a new disposable AVD. No changes to the user's installed SDK or existing AVD configuration were required.

## Checks

- Flutter package resolution and Dart formatting completed. Flutter analysis found no issues.
- All 21 host tests passed. Eleven domain and SQLite cases cover exact paise conversion, large and small amounts, invalid amounts and dates, calendar boundaries, leap years and short months, comparison with zero, budget states, CSV handling, schema migration with reopening, archive safety, SQL constraints, filters, alert suppression, manual and automatic bills, invalid backups and rollback.
- Ten additional cases cover onboarding, empty and populated dashboards, validation, search and filter controls, deletion and cancellation, navigation, reports, dark theme, budget creation and deactivation, notification denial, custom categories, manual bill confirmation, reminder controls, unsupported authentication and colour contrast. Widget layouts include 393 × 852 and 320 × 852 logical pixels with 1.55× text. An 852 × 393 landscape test checked that tab switching preserves search. The contrast test checks principal text, button and surface combinations in both modes.
- The in-memory host benchmark inserted 10,000 synthetic expenses across 365 dates, six payment methods and fourteen categories. The final host run took 316 ms for insertion and 53 ms for the aggregate, sorted page, text search and month query together. It asserted 50,005,000 paise, 10,000 records, highest amount, page offset, search match and monthly filtering. Timings vary by machine and are not Android performance guarantees.
- The device suite uses Android SQLite, the Flutter UI and native local notifications. The first successful API 33 run covered add, edit, explicit duplication, deletion, search, filters, budget threshold detection, automatic recording, file codec round trips, database replacement, close/reopen persistence and cancellation of scheduled requests. Android notification permission was granted on the disposable emulator for the scheduling check.
- On the final API 33 run, both Wi-Fi and mobile data were disabled. All three tests passed in 33 seconds after installation. These checked the production startup widget with private storage, the onboarding and transaction UI flow, and the native persistence, alert, reminder, backup and CSV flow. Earlier attempts exposed flaky scroll and text-field selectors. The final tests use labelled fields, wait for results and assert the duplicate exists before applying filters.
- The host suite uncovered a SQL quoting incompatibility, a missing active-budget default and a transient snackbar obstructing filter controls. All three were corrected. Test interaction helpers were updated to handle lazy rows and distinguish the amount field from the title after scrolling.

## Limits of the evidence

Persistence was checked by closing and reopening a real database. A process-kill stress test, sudden power failure and physical-device performance were not measured. Automated tests exercise the JSON and CSV codecs and transaction paths. The system document picker, third-party share targets, hardware authentication, actual delayed alert delivery, reboot and manufacturer-specific battery policies need physical-device checks. Dark rendering and enlarged text were inspected in Flutter tests. A manual TalkBack and full landscape audit remain outstanding.

Review the signed release on representative hardware before publication. In particular, verify lock and timeout behaviour with enrolled credentials, device picker permissions, offline recovery after force-stop, notification taps from a terminated process, and an export/restore cycle using the target storage provider.


## Build verification

All three final Flutter build commands succeeded. The delivery folder holds copies separate from the Flutter build cache. The development APK was checked with Android Build Tools 36.0.0. Its v2 signature verifies. The release APK and AAB are unsigned, confirmed with apksigner and jarsigner. A prior release attempt included stale development plugin metadata. Running the ordinary build commands in sequence with package processing enabled resolved that failure. The final release plugin registry excluded integration_test.

Android package inspection confirmed Daily Expense Manager 1.0.0 (1), minimum API 24, target API 36 and ARM32, ARM64 and x86-64 native libraries. The release APK contains Inter, the wallet drawable and launcher variants. The release manifest requests notification, boot, vibration and biometric permissions plus an application-specific receiver permission. It omits network, external storage, contacts, SMS, location, camera and microphone permissions. The debug APK includes internet permission for the Flutter debugging service.

The compiled release files have not been installed or submitted for publication. An authorized signing key and physical-device verification are still required before distribution.
