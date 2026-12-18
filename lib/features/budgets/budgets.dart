import '../../core/ui.dart';

class BudgetProgress extends StatelessWidget {
  final RowData row;
  const BudgetProgress(this.row, {super.key});
  @override
  Widget build(BuildContext context) {
    final n = row.numAt('spent'),
        limit = row.amount,
        warning = row.numAt('alert_threshold');
    final status = budgetStatus(n, limit, warning);
    final color = n > limit
        ? context.colors.error
        : n >= limit
        ? context.status.info
        : n * 100 >= limit * warning
        ? context.status.warning
        : context.colors.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinearProgressIndicator(
          value: (n / limit).clamp(0, 1),
          minHeight: 9,
          borderRadius: BorderRadius.circular(9),
          color: color,
          backgroundColor: context.colors.onSurface.withValues(alpha: 0.09),
          semanticsLabel: status,
        ),
        small,
        Text(
          '${(100 * n / limit).toStringAsFixed(1)}% of ${money(limit)} · ${money((limit - n).abs())} ${n > limit ? 'over' : 'left'}',
          style: context.fonts.labelLarge,
        ),
        Text(
          status,
          style: context.fonts.bodySmall?.copyWith(
            color: context.colors.onSurface,
          ),
        ),
      ],
    );
  }
}

class Budgets extends ConsumerWidget {
  const Budgets({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    return screen('Budgets', [
      action('Add Budget', () => context.push('/budget/new')),
      if (s.budgets.isEmpty)
        const Panel([
          Empty(
            'Set an overall or category budget to track your spending.',
            icon: Icons.savings_outlined,
          ),
        ]),
      for (final b in s.budgets)
        Panel(
          [
            tile(
              b.str('name'),
              Icons.savings_outlined,
              null,
              category: s.categoryMap[b.category],
              subtitle:
                  "${b.yes('is_active') ? b.str('period_type') : 'Inactive'} · ${budgetSpan(b).label}",
            ),
            Amount(b.numAt('spent')),
            small,
            BudgetProgress(b),
          ],
          hero: s.monthly == b,
          onTap: () => context.push('/budget/${b.id}'),
        ),
    ]);
  }
}

class BudgetDetails extends ConsumerWidget {
  final String id;
  const BudgetDetails(this.id, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    final b = s.budgets.where((r) => r.id == id).firstOrNull;
    if (b == null) {
      return screen('Budgets', [
        const Empty('This budget is no longer available.'),
      ]);
    }
    final f = filter(
      range: budgetSpan(b),
      category: b['category_id'] as String?,
    );
    final ctrl = ref.read(ledgerProvider.notifier);
    return screen('Budget Details', [
      Panel([
        Text(b.str('name'), style: context.fonts.titleLarge),
        gap,
        Amount(b.numAt('spent'), large: true),
        gap,
        BudgetProgress(b),
      ], hero: true),
      Panel([
        line('Category', s.categoryMap[b.category]?.str('name') ?? 'Overall'),
        line('Period', budgetSpan(b).label),
        line(
          'Alert threshold',
          b.yes('alerts')
              ? "${b['alert_threshold']}% · ${money((b.amount * b.numAt('alert_threshold') / 100).ceil())}"
              : 'Off',
        ),
      ]),
      Panel([
        Heading(
          'Recent expenses',
          action: 'View All',
          onTap: () => context.push('/history', extra: f),
        ),
        asyncView(
          ref.watch(pageProvider((f: f, offset: 0, count: 4))),
          (rows) => rows.isEmpty
              ? const Text('No expenses in this period.')
              : Column(children: [for (final r in rows) ExpenseTile(r)]),
        ),
      ]),
      action('Edit Budget', () => context.push('/edit/budget', extra: b)),
      action(
        b.yes('is_active') ? 'Deactivate Budget' : 'Activate Budget',
        () => attempt(
          context,
          () => ctrl.change(
            (w) => w.toggle('budgets', id, 'is_active', !b.yes('is_active')),
          ),
        ),
        secondary: true,
      ),
      action('Delete Budget', () async {
        if (!await confirm(
              context,
              'Delete budget?',
              'Your expenses will be kept.',
              'Delete',
            ) ||
            !context.mounted) {
          return;
        }
        if (await attempt(
              context,
              () => ctrl.change((w) => w.delete('budgets', id)),
            ) &&
            context.mounted) {
          context.pop();
        }
      }, danger: true),
    ]);
  }
}

class BudgetForm extends ConsumerStatefulWidget {
  final RowData? row;
  const BudgetForm({this.row, super.key});
  @override
  ConsumerState<BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends ConsumerState<BudgetForm> {
  late final b = widget.row;
  late final name = TextEditingController(text: b?.str('name')),
      amount = TextEditingController(text: b == null ? '' : decimal(b!.amount));
  late String type = b?.str('period_type') ?? 'Monthly';
  late String? category = b?['category_id'] as String?;
  late bool alerts = b?.yes('alerts') ?? true;
  late double warning = (b?.numAt('alert_threshold') ?? 80).toDouble();
  late Span span = b == null
      ? period('This Month', DateTime.now())
      : budgetSpan(b!);
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    Span calculate(DateTime at) =>
        period(type == 'Weekly' ? 'This Week' : 'This Month', at, s.week);
    return screen(b == null ? 'Add Budget' : 'Edit Budget', [
      field(name, 'Budget name'),
      field(amount, 'Budget limit in ₹', number: true),
      Panel([
        tile(
          s.categoryMap[category]?.str('name') ?? 'Overall budget',
          Icons.category_outlined,
          () async {
            final c = await pickCategory(context);
            if (mounted && c != null) setState(() => category = c);
          },
          category: s.categoryMap[category],
          subtitle: 'Tap to select a category',
        ),
        if (category != null)
          TextButton(
            onPressed: () => setState(() => category = null),
            child: const Text('Use overall budget'),
          ),
      ]),
      Panel([
        Text('Budget period', style: context.fonts.titleMedium),
        choices(
          budgetPeriods,
          type,
          (t) => setState(() {
            type = t;
            if (type != 'Custom') span = calculate(DateTime.now());
          }),
        ),
        tile(span.label, Icons.date_range, () async {
          if (type == 'Custom') {
            final v = await pickRange(context, span);
            if (v != null && mounted) setState(() => span = v);
          } else {
            final d = await pickDate(context, span.start);
            if (d != null && mounted) setState(() => span = calculate(d));
          }
        }, subtitle: 'Applies to these dates only'),
      ]),
      Panel([
        Text(
          'Alert threshold · ${warning.round()}%',
          style: context.fonts.titleMedium,
        ),
        Slider(
          value: warning,
          onChanged: (v) => setState(() => warning = v),
          min: 1,
          max: 100,
          divisions: 99,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: alerts,
          title: const Text('Budget alerts'),
          onChanged: (v) => setState(() => alerts = v),
        ),
      ]),
      action(
        b == null ? 'Create Budget' : 'Save Changes',
        busy
            ? null
            : () async {
                setState(() => busy = true);
                final ok = await attempt(context, () async {
                  final limit = paise(amount.text);
                  require(name.text.trim().isNotEmpty, 'Enter a budget name.');
                  if (alerts) await permission(context, ref);
                  if (!mounted) return;
                  await ref
                      .read(ledgerProvider.notifier)
                      .change(
                        (w) => w.save('budgets', {
                          'name': name.text.trim(),
                          'category_id': category,
                          'amount_minor': limit,
                          'period_type': type,
                          'start_date': iso(span.start),
                          'end_date': iso(span.end),
                          'alert_threshold': warning.round(),
                          'alerts': alerts ? 1 : 0,
                        }, id: b?.id),
                      );
                });
                if (context.mounted) {
                  setState(() => busy = false);
                  if (ok) context.pop();
                }
              },
      ),
    ]);
  }
}
