import '../../core/ui.dart';
import '../transfer/files.dart';
import 'charts.dart';

class ReportRequest {
  final String period;
  final Span span;
  final String? category, payment;
  const ReportRequest(this.period, this.span, {this.category, this.payment});
}

class Reports extends ConsumerStatefulWidget {
  final ReportRequest? request;
  const Reports({super.key, this.request});
  @override
  ConsumerState<Reports> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<Reports> {
  late String keyName = widget.request?.period ?? 'This Month';
  late Span? fixed = widget.request?.span;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    final span = fixed ?? s.span(keyName);
    final category = widget.request?.category,
        payment = widget.request?.payment;
    final f = filter(range: span, category: category, payment: payment);
    final previous = prior(span, keyName);
    final key = totalsProvider(f);
    final old = ref.watch(
      totalsProvider(
        filter(range: previous, category: category, payment: payment),
      ),
    );
    void open({String? id, String? method}) => context.push(
      '/analytics',
      extra: ReportRequest(
        keyName,
        span,
        category: id ?? category,
        payment: method ?? payment,
      ),
    );
    void history() => context.push('/history', extra: f);
    final name = s.categoryMap[category]?.str('name') ?? payment ?? 'Reports';
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          IconButton(
            tooltip: 'Export report',
            onPressed: () => exportReport(context, ref, f),
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: PageBody([
        horizontal([
          for (final p in [
            'This Week',
            'This Month',
            'Custom',
            'Today',
            'Last Week',
            'Last Month',
            'This Year',
          ])
            ChoiceChip(
              label: Text(p),
              showCheckmark: false,
              selected: keyName == p,
              onSelected: (_) async {
                final chosen = p == 'Custom'
                    ? await pickRange(context, span)
                    : null;
                if (mounted && (p != 'Custom' || chosen != null)) {
                  setState(() {
                    keyName = p;
                    fixed = chosen;
                  });
                }
              },
            ),
        ]),
        asyncView(ref.watch(key), (v) {
          void select(String id) => open(id: id);
          Widget breakdown(
            String label,
            int amount,
            IconData icon,
            VoidCallback? tap, [
            RowData? cat,
          ]) => tile(
            label,
            icon,
            tap,
            category: cat,
            subtitle:
                '${(amount * 100 / v.total).toStringAsFixed(1)}% · ${money(amount)}',
          );
          return Column(
            spacing: 16,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                [
                  Text(span.label, style: context.fonts.titleMedium),
                  small,
                  Amount(v.total, large: true),
                  small,
                  asyncView(
                    old,
                    (o) => Text(
                      '${comparison(v.total, o.total)} · vs ${previous.label}',
                    ),
                  ),
                  gap,
                  line('Daily average', money(v.perDay(span, s.today))),
                  line('Transactions', '${v.count}'),
                  if (category != null || payment != null)
                    line('Average expense', money(v.average)),
                  line('Highest expense', money(v.highest)),
                  if (v.top != null)
                    line('Top category', s.categoryMap[v.top]!.str('name')),
                ],
                hero: true,
                onTap: history,
              ),
              if (v.count == 0)
                const Panel([
                  Empty(
                    'No transactions for this period. Choose another date range.',
                    icon: Icons.bar_chart_rounded,
                  ),
                ])
              else ...[
                Panel([
                  Text('Daily breakdown', style: context.fonts.titleLarge),
                  DailyBars(v, span, category: category, payment: payment),
                  small,
                  Text(
                    'Tap a day to see transactions.',
                    style: context.fonts.bodySmall,
                  ),
                ]),
                Trend(v, span, category: category, payment: payment),
                if (category == null)
                  Panel([
                    Text('By category', style: context.fonts.titleLarge),
                    Donut(v, s, select),
                    for (final e in v.categories.entries)
                      breakdown(
                        s.categoryMap[e.key]!.str('name'),
                        e.value,
                        Icons.category,
                        () => select(e.key),
                        s.categoryMap[e.key],
                      ),
                  ]),
                if (payment == null)
                  Panel([
                    Text('Payment methods', style: context.fonts.titleLarge),
                    for (final p in payments)
                      breakdown(
                        p,
                        v.methods[p] ?? 0,
                        payIcon(p),
                        () => open(method: p),
                      ),
                  ]),
                Panel([
                  Heading('Transactions', action: 'View All', onTap: history),
                  asyncView(
                    ref.watch(pageProvider((f: f, offset: 0, count: 5))),
                    (rows) => Column(
                      children: [for (final r in rows) ExpenseTile(r)],
                    ),
                  ),
                ]),
              ],
            ],
          );
        }, retry: () => ref.invalidate(key)),
      ]),
    );
  }
}
