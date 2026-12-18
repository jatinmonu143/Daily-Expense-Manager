import '../../core/ui.dart';
import '../expenses/expense.dart';
import '../reports/charts.dart';
import '../reports/reports.dart';
import '../budgets/budgets.dart';

class Dashboard extends ConsumerStatefulWidget {
  const Dashboard({super.key});
  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard> {
  String selected = 'This Month';
  String? category;
  Span? custom;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    final span = selected == 'Custom' ? custom! : s.span(selected);
    final f = filter(range: span, category: category);
    final t = totalsProvider(f),
        today = totalsProvider(filter(range: s.span('Today'))),
        weekly = totalsProvider(filter(range: s.span('This Week')));
    final recent = pageProvider((f: f, offset: 0, count: 5));
    final bill = s.bills.where((b) => b.yes('is_active')).firstOrNull;
    final hour = DateTime.now().hour;
    final name = s.prefs['name']!;
    const shortcuts = {
      'chai': 'Chai',
      'snacks': 'Snacks',
      'petrol': 'Petrol',
      'groceries': 'Grocery',
      'shopping': 'Shop',
      'bills': 'Bills',
    };
    final quick = shortcuts.keys.where(
      (k) => s.categoryMap[k]?.yes('is_archived') == false,
    );
    final monthly = s.monthly;
    void report([String? id]) => context.push(
      '/analytics',
      extra: ReportRequest(selected, span, category: id ?? category),
    );
    return PageBody([
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Good ${hour < 12
                      ? 'morning'
                      : hour < 17
                      ? 'afternoon'
                      : 'evening'}${name.isEmpty ? '' : ', $name'}!",
                  style: context.fonts.headlineSmall,
                ),
                Text(
                  DateFormat('EEEE, d MMMM y').format(s.today),
                  style: context.fonts.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/alerts'),
            icon: Badge(
              isLabelVisible: s.alerts.any((n) => !n.yes('is_read')),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.go('/more'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      Panel(
        [
          Row(
            children: [
              Expanded(
                child: Text('Total Spending', style: context.fonts.titleMedium),
              ),
              Flexible(
                child: TextButton.icon(
                  onPressed: () async {
                    final key = await sheet<String>(
                      context,
                      'Reporting period',
                      (c) => Column(
                        children: [
                          for (final p in periods)
                            ListTile(
                              title: Text(p),
                              onTap: () => c.pop(p),
                              trailing: p == selected
                                  ? const Icon(Icons.check)
                                  : null,
                            ),
                        ],
                      ),
                    );
                    if (key == null || !context.mounted) return;
                    if (key == 'Custom') {
                      final result = await pickRange(context, span);
                      if (result == null || !context.mounted) return;
                      custom = result;
                    }
                    setState(() => selected = key);
                  },
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.expand_more),
                  label: Text(
                    selected == 'This Month'
                        ? DateFormat('MMM y').format(s.today)
                        : selected,
                  ),
                ),
              ),
            ],
          ),
          if (category != null)
            Text(s.categoryMap[category]?.str('name') ?? ''),
          if (selected == 'Custom') Text(span.label),
          asyncView(
            ref.watch(t),
            (v) => Amount(v.total, large: true),
            retry: () => ref.invalidate(t),
          ),
          if (monthly != null &&
              selected == 'This Month' &&
              category == null) ...[
            gap,
            BudgetProgress(monthly),
          ] else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.push('/budgets'),
                icon: const Icon(Icons.savings_outlined),
                label: Text(monthly == null ? 'Set a budget' : 'View budgets'),
              ),
            ),
        ],
        hero: true,
        onTap: () => context.push('/budgets'),
      ),
      pair(
        context,
        asyncView(
          ref.watch(today),
          (v) => _Stat(
            'Today',
            Icons.today,
            v.total,
            "${v.count} ${v.count == 1 ? 'expense' : 'expenses'}",
            () =>
                context.push('/history', extra: filter(range: s.span('Today'))),
          ),
        ),
        asyncView(
          ref.watch(weekly),
          (v) => _Stat(
            'This Week',
            Icons.date_range,
            v.total,
            '${DateFormat.MMMd().format(s.span('This Week').start)} – ${DateFormat.MMMd().format(s.span('This Week').end)}',
            () => context.push(
              '/history',
              extra: filter(range: s.span('This Week')),
            ),
          ),
        ),
      ),
      if (quick.isNotEmpty) ...[
        Row(
          children: [
            Expanded(child: Text('Quick Add', style: context.fonts.titleLarge)),
            Text('Tap to log', style: context.fonts.bodySmall),
          ],
        ),
        LayoutBuilder(
          builder: (context, box) => Wrap(
            runSpacing: 12,
            children: [
              for (final key in quick)
                SizedBox(
                  width: box.maxWidth / (context.narrow ? 3 : 6),
                  child: InkWell(
                    onTap: () => quickExpense(context, s.categoryMap[key]!),
                    child: Column(
                      children: [
                        BadgeIcon(s.categoryMap[key], size: 48),
                        small,
                        Text(
                          s.categoryMap[key]!.str('name') ==
                                  seeds.firstWhere((c) => c.$1 == key).$2
                              ? shortcuts[key]!
                              : s.categoryMap[key]!.str('name'),
                          style: context.fonts.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      Panel([
        Heading(
          'Weekly Spending',
          action: 'View Report',
          onTap: () => context.push(
            '/analytics',
            extra: ReportRequest('This Week', s.span('This Week')),
          ),
        ),
        Text(s.span('This Week').label, style: context.fonts.bodySmall),
        asyncView(
          ref.watch(weekly),
          (v) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DailyBars(v, s.span('This Week')),
              small,
              Text(
                'Daily average · ${money(v.perDay(s.span('This Week'), s.today))}',
                style: context.fonts.bodySmall,
              ),
            ],
          ),
        ),
      ]),
      horizontal([
        for (final c in <RowData?>[null, ...s.categories])
          ChoiceChip(
            label: Text(c?.str('name') ?? 'All categories'),
            selected: category == c?.id,
            showCheckmark: false,
            onSelected: (_) => setState(() => category = c?.id),
          ),
      ]),
      asyncView(
        ref.watch(t),
        (v) => v.count == 0
            ? const Panel([
                Empty(
                  'No spending in this period. Use Quick Add or Add Expense to get started.',
                ),
              ])
            : Panel([
                Heading(
                  'Top Categories',
                  action: 'View All',
                  onTap: () => report(),
                ),
                for (final e in v.categories.entries.take(3))
                  tile(
                    s.categoryMap[e.key]!.str('name'),
                    Icons.category,
                    () => report(e.key),
                    category: s.categoryMap[e.key],
                    trailing: SizedBox(
                      width: 100,
                      child: Amount(e.value, align: TextAlign.end),
                    ),
                  ),
              ]),
      ),
      Panel([
        Heading(
          'Recent Expenses',
          action: 'View All',
          onTap: () => context.push('/history', extra: f),
        ),
        asyncView(
          ref.watch(recent),
          (rows) => rows.isEmpty
              ? const Text('No recent expenses.')
              : Column(children: [for (final r in rows) ExpenseTile(r)]),
        ),
      ]),
      Panel([
        Heading(
          'Upcoming Bills',
          action: bill == null ? 'Add Bill' : 'View All',
          onTap: () => context.push(bill == null ? '/bill/new' : '/bills'),
        ),
        if (bill != null)
          tile(
            bill.title,
            Icons.event,
            () => context.push('/bill/${bill.id}'),
            category: s.categoryMap[bill.category],
            subtitle:
                "Due ${DateFormat.yMMMd().format(bill.date('next_due_date'))} · ${money(bill.amount)}",
          )
        else
          const Text('Add a recurring payment to track its next due date.'),
      ]),
    ]);
  }
}

class _Stat extends StatelessWidget {
  final String label, note;
  final IconData icon;
  final int amount;
  final VoidCallback open;
  const _Stat(this.label, this.icon, this.amount, this.note, this.open);
  @override
  Widget build(BuildContext context) => Panel([
    Row(
      children: [
        Icon(icon, size: 20, color: context.colors.primary),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: context.fonts.labelLarge)),
      ],
    ),
    small,
    Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(money(amount), style: context.fonts.headlineSmall),
      ),
    ),
    small,
    Text(note, style: context.fonts.bodySmall),
  ], onTap: open);
}
