import 'dart:async';

import '../core/ui.dart';
import '../features/security/lock.dart';
import '../features/home/dashboard.dart';
import '../features/onboarding/welcome.dart';
import '../features/expenses/expense.dart';
import '../features/expenses/history.dart';
import '../features/categories/categories.dart';
import '../features/reports/reports.dart';
import '../features/budgets/budgets.dart';
import '../features/recurring/bills.dart';
import '../features/reminders/reminders.dart';
import '../features/settings/settings.dart';
import '../features/transfer/files.dart';
import '../services/notifications.dart';

class ExpenseApp extends ConsumerStatefulWidget {
  const ExpenseApp({super.key});
  @override
  ConsumerState<ExpenseApp> createState() => _ExpenseAppState();
}

class _ExpenseAppState extends ConsumerState<ExpenseApp>
    with WidgetsBindingObserver {
  late final GoRouter router;
  Timer? tick;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final session = ref.read(sessionProvider);
    router = createRouter(session.initial.prefs['onboarded'] == 'yes');
    final alerts = session.alerts;
    if (alerts is AndroidAlerts) {
      alerts.onTap = openAlert;
      if (alerts.initial != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) openAlert(alerts.initial!);
        });
      }
    }
    tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        refresh();
      }
    });
  }

  void openAlert(String target) {
    if (!mounted) return;
    if (RegExp(r'^/(bill|budget|expense|reminder)/[a-zA-Z0-9_-]+$')
        .hasMatch(target)) {
      final parts = target.split('/');
      unawaited(markTarget(parts[1], parts[2]));
      router.push(target);
    } else {
      router.push('/alerts');
    }
  }

  Future<void> markTarget(String type, String id) async {
    try {
      await ref
          .read(ledgerProvider.notifier)
          .change((w) => w.readTarget(type, id));
    } catch (_) {
      // Keep navigation available if updating the read flag failed.
    }
  }

  Future<void> refresh() async {
    try {
      await ref.read(ledgerProvider.notifier).change();
    } catch (_) {
      final context = router.routerDelegate.navigatorKey.currentContext;
      if (context != null && context.mounted) {
        toast(
          context,
          'Could not refresh your records. Reopen the app to retry.',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(gateProvider).lifecycle(state);
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(ledgerProvider.select((s) => s.prefs['theme']));
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'Daily Expense Manager',
      theme: appTheme(false),
      darkTheme: appTheme(true),
      themeMode: switch (theme) {
        'Light' => ThemeMode.light,
        'Dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      routerConfig: router,
      builder: (ctx, child) => Protected(child!),
    );
  }
}

GoRouter createRouter(bool ready) {
  final tabs = <String, Widget>{
    '/': const Dashboard(),
    '/expenses': const History(),
    '/reports': const Reports(),
    '/more': const Settings(),
  };
  final pages = <String, Widget>{
    '/welcome': const Welcome(),
    '/setup': const Setup(),
    '/categories': const Categories(),
    '/budgets': const Budgets(),
    '/bills': const Bills(),
    '/reminders': const Reminders(),
    '/alerts': const NotificationCenter(),
    '/privacy': const Privacy(),
    '/backup': const FilesPage(backup: true),
    '/csv': const FilesPage(backup: false),
    for (final name in ['appearance', 'preferences', 'notifications', 'about'])
      '/$name': Preferences(name),
  };
  return GoRouter(
    initialLocation: ready ? '/' : '/welcome',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) => Shell(shell),
        branches: [
          for (final entry in tabs.entries)
            StatefulShellBranch(
              routes: [
                GoRoute(path: entry.key, builder: (c, s) => entry.value),
              ],
            ),
        ],
      ),
      for (final entry in pages.entries)
        GoRoute(path: entry.key, builder: (c, s) => entry.value),
      GoRoute(
        path: '/history',
        builder: (c, s) => History(initial: s.extra as Filter?),
      ),
      GoRoute(
        path: '/analytics',
        builder: (c, s) => Reports(request: s.extra as ReportRequest?),
      ),
      GoRoute(
        path: '/add',
        builder: (c, s) => ExpenseForm(draft: s.extra as RowData?),
      ),
      GoRoute(
        path: '/expense/:id',
        builder: (c, s) => RecordPage(
          'expenses',
          s.pathParameters['id']!,
          (r) => ExpenseDetails(r),
        ),
      ),
      GoRoute(
        path: '/category/:id',
        builder: (c, s) => s.pathParameters['id'] == 'new'
            ? const CategoryForm()
            : RecordPage(
                'categories',
                s.pathParameters['id']!,
                (r) => CategoryForm(row: r),
              ),
      ),
      GoRoute(
        path: '/budget/:id',
        builder: (c, s) => s.pathParameters['id'] == 'new'
            ? const BudgetForm()
            : BudgetDetails(s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/bill/:id',
        builder: (c, s) => s.pathParameters['id'] == 'new'
            ? const BillForm()
            : RecordPage(
                'recurring_expenses',
                s.pathParameters['id']!,
                (r) => BillDetails(r),
              ),
      ),
      GoRoute(
        path: '/reminder/:id',
        builder: (c, s) => s.pathParameters['id'] == 'new'
            ? const ReminderForm()
            : RecordPage(
                'reminders',
                s.pathParameters['id']!,
                (r) => ReminderForm(row: r),
              ),
      ),
      for (final type in ['expense', 'budget', 'bill'])
        GoRoute(
          path: '/edit/$type',
          builder: (c, s) {
            final row = s.extra as RowData;
            return switch (type) {
              'budget' => BudgetForm(row: row),
              'bill' => BillForm(row: row),
              _ => ExpenseForm(row: row),
            };
          },
        ),
    ],
  );
}

class Shell extends StatelessWidget {
  final StatefulNavigationShell shell;
  const Shell(this.shell, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: shell,
    floatingActionButton: shell.currentIndex == 3
        ? null
        : FloatingActionButton.extended(
            tooltip: 'Record an expense',
            onPressed: () => context.push('/add'),
            icon: const Icon(Icons.add),
            label: const Text('Add Expense'),
          ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: shell.currentIndex,
      onDestinationSelected: (i) => shell.goBranch(i),
      labelBehavior: context.narrow
          ? NavigationDestinationLabelBehavior.onlyShowSelected
          : NavigationDestinationLabelBehavior.alwaysShow,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon: Icon(Icons.receipt_long),
          label: 'Expenses',
        ),
        NavigationDestination(
          icon: Icon(Icons.bar_chart_rounded),
          label: 'Reports',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded),
          label: 'More',
        ),
      ],
    ),
  );
}
