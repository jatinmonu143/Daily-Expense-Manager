import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;

import 'core/ui.dart';
import 'data/database.dart';
import 'data/repository.dart';
import 'features/security/lock.dart';
import 'services/notifications.dart';
import 'app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Inter',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(const Startup());
}

class Startup extends StatefulWidget {
  const Startup({super.key});
  @override
  State<Startup> createState() => _StartupState();
}

class _StartupState extends State<Startup> {
  late Future<Widget> future = start();
  Future<Widget> start() async {
    final key = AndroidKey();
    final gate = Gate(key, await key.read());
    final repo = SqlLedger(await openLedger());
    final alerts = AndroidAlerts();
    await alerts.init();
    final session = await Session.start(repo, alerts);
    return ProviderScope(
      overrides: [
        sessionProvider.overrideWithValue(session),
        gateProvider.overrideWithValue(gate),
      ],
      child: const ExpenseApp(),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: future,
    builder: (context, result) {
      if (result.hasData) return result.data!;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(false),
        darkTheme: appTheme(true),
        home: Scaffold(
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BadgeIcon(
                    null,
                    icon: Icons.account_balance_wallet,
                    size: 88,
                  ),
                  gap,
                  const Text(
                    'Daily Expense Manager',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
                  ),
                  small,
                  const Text('Small expenses. Smarter spending.'),
                  gap,
                  if (result.hasError) ...[
                    const Text(
                      'Could not open private storage. Check device storage and unlock your phone.',
                    ),
                    gap,
                    action('Retry', () => setState(() => future = start())),
                  ] else
                    const LinearProgressIndicator(),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
