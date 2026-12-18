import '../../core/ui.dart';
import '../../services/notifications.dart';
import '../security/lock.dart';

class Settings extends ConsumerWidget {
  const Settings({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget link(String label, IconData icon, String path) =>
        tile(label, icon, () => context.push('/$path'));
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: PageBody([
        Panel([
          Text('Manage', style: context.fonts.titleLarge),
          small,
          link('Budgets', Icons.savings_outlined, 'budgets'),
          link('Categories', Icons.grid_view_rounded, 'categories'),
          link('Recurring bills', Icons.event_repeat, 'bills'),
          link('Reminders', Icons.alarm, 'reminders'),
        ]),
        Panel([
          Text('Settings', style: context.fonts.titleLarge),
          small,
          link('Appearance', Icons.dark_mode_outlined, 'appearance'),
          link('General preferences', Icons.tune, 'preferences'),
          link(
            'Notification preferences',
            Icons.notifications_none,
            'notifications',
          ),
          link('Privacy & app lock', Icons.lock_outline, 'privacy'),
        ]),
        Panel([
          Text('Your data', style: context.fonts.titleLarge),
          small,
          link('Backup & restore', Icons.restore, 'backup'),
          link('Import & export', Icons.import_export, 'csv'),
          link('About & privacy', Icons.info_outline, 'about'),
        ]),
        TextButton(
          onPressed: () async {
            if (!await confirm(
                  context,
                  'Reset all data?',
                  'Permanently remove all local records, settings and reminders? Make a backup first.',
                  'Reset data',
                ) ||
                !context.mounted) {
              return;
            }
            final gate = ref.read(gateProvider);
            final ctrl = ref.read(ledgerProvider.notifier);
            final ok = await attempt(context, () async {
              if (gate.timeout != null) {
                require(await gate.authenticate(), 'Verification required.');
              }
              await ctrl.change((w) => w.replace(null), true);
              if (gate.timeout != null) {
                await gate.device.write(null);
                gate.timeout = null;
              }
            });
            if (context.mounted && ok) context.go('/welcome');
          },
          style: TextButton.styleFrom(foregroundColor: context.colors.error),
          child: const Text('Reset application data'),
        ),
      ]),
    );
  }
}

class Preferences extends ConsumerWidget {
  final String page;
  const Preferences(this.page, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(ledgerProvider).prefs;
    final ctrl = ref.read(ledgerProvider.notifier);
    void save(String key, String value) =>
        attempt(context, () => ctrl.change((w) => w.preferences({key: value})));
    Widget group(String label, String key, List<String> values) => Panel([
      Text(label, style: context.fonts.titleMedium),
      small,
      choices(values, prefs[key]!, (v) => save(key, v)),
    ]);
    switch (page) {
      case 'appearance':
        return screen('Appearance', [
          group('Theme', 'theme', ['System', 'Light', 'Dark']),
          const Panel([
            Text('System follows the appearance setting on your phone.'),
          ]),
        ]);
      case 'preferences':
        return screen('Preferences', [
          Panel([
            tile(
              'Your name',
              Icons.person_outline,
              () async {
                var name = prefs['name']!;
                final v = await sheet<String>(
                  context,
                  'Your name',
                  (c) => Column(
                    children: [
                      TextFormField(
                        initialValue: name,
                        onChanged: (v) => name = v,
                      ),
                      gap,
                      action('Save', () => c.pop(name.trim())),
                    ],
                  ),
                );
                if (v != null && context.mounted) save('name', v);
              },
              subtitle: prefs['name']!.isEmpty
                  ? 'Personalize your greeting'
                  : prefs['name'],
            ),
          ]),
          group('Default payment method', 'payment', payments),
          group('Start day of the week', 'week', weekDays),
          group('Date format', 'format', formats),
          const Panel([Text('Indian rupee (₹) · English')]),
        ]);
      case 'notifications':
        final enabled = ref.read(sessionProvider).enabled;
        return screen('Notifications', [
          if (!enabled)
            Panel([
              const Text(
                'Android notifications are off or unavailable. If already denied, check Android app settings.',
              ),
              gap,
              action('Enable notifications', () async {
                await permission(context, ref);
                if (context.mounted) {
                  await attempt(context, () => ctrl.change());
                }
              }),
            ]),
          const Text(
            'Choose which alerts appear on your phone. Activity remains available inside the app.',
          ),
          Panel([
            for (final e in channels.entries)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(e.value),
                value: prefs[e.key] == 'yes',
                onChanged: (v) async {
                  if (v) await permission(context, ref);
                  if (context.mounted) save(e.key, v ? 'yes' : 'no');
                },
              ),
          ]),
          action(
            'Manage reminders',
            () => context.push('/reminders'),
            secondary: true,
          ),
        ]);
      default:
        return screen('About & privacy', [
          const Panel([
            Center(
              child: BadgeIcon(
                null,
                icon: Icons.account_balance_wallet_rounded,
                size: 80,
              ),
            ),
            gap,
            Text('Daily Expense Manager · 1.0.0', textAlign: TextAlign.center),
          ]),
          const Panel([
            Text(
              'Your data stays in local SQLite storage. There is no account, bank connection, advertising or automatic transaction retrieval. Enter UPI expenses manually.',
            ),
            gap,
            Text(
              'Uninstalling removes private app data. Exported files are unencrypted and remain where you saved them. The Android lock controls access to the app only.',
            ),
            gap,
            Text(
              'Android may delay alerts. Reopen the app after changing time zones or force-stopping it. Automatic bills reconcile when the app runs.',
            ),
          ]),
          action(
            'Open-source licenses',
            () => showLicensePage(
              context: context,
              applicationName: 'Daily Expense Manager',
              applicationVersion: '1.0.0',
            ),
            secondary: true,
          ),
        ]);
    }
  }
}
