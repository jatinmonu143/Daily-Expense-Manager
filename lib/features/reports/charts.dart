import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';

import '../../core/ui.dart';

class DailyBars extends StatefulWidget {
  final Totals totals;
  final Span range;
  final String? category, payment;
  const DailyBars(
    this.totals,
    this.range, {
    super.key,
    this.category,
    this.payment,
  });
  @override
  State<DailyBars> createState() => _DailyBarsState();
}

class _DailyBarsState extends State<DailyBars> {
  ScrollController? scroll;
  @override
  void dispose() {
    scroll?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DailyBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.range != widget.range ||
        oldWidget.category != widget.category ||
        oldWidget.payment != widget.payment) {
      scroll?.dispose();
      scroll = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final DailyBars(:totals, :range, :category, :payment) = widget;
    final max = totals.daily.values.fold<int>(1, math.max);
    final days = range.days;
    return SizedBox(
      height: 172,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = math.max(48.0, box.maxWidth / days);
          final latest = totals.daily.keys.lastOrNull;
          final last = latest == null
              ? 0
              : distance(range.start, parseDay(latest));
          scroll ??= ScrollController(
            keepScrollOffset: false,
            initialScrollOffset: ((last + 1) * width - box.maxWidth).clamp(
              0.0,
              double.infinity,
            ),
          );
          return ListView.builder(
            controller: scroll,
            scrollDirection: Axis.horizontal,
            itemExtent: width,
            itemCount: days,
            itemBuilder: (ctx, i) {
              final d = shift(range.start, i);
              final amount = totals.daily[iso(d)] ?? 0;
              final today = iso(d) == iso(DateTime.now());
              final date = DateFormat(days <= 7 ? 'EEE' : 'd MMM').format(d);
              final label =
                  '${DateFormat.yMMMEd().format(d)}, ${money(amount)}';
              return Semantics(
                label: label,
                button: true,
                child: Tooltip(
                  message: label,
                  child: InkWell(
                    onTap: () => ctx.push(
                      '/history',
                      extra: filter(
                        range: (start: d, end: d),
                        category: category,
                        payment: payment,
                      ),
                    ),
                    child: ExcludeSemantics(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (amount == max || today)
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  money(amount),
                                  style: ctx.fonts.bodySmall,
                                ),
                              ),
                            ),
                          small,
                          Container(
                            height: amount == 0
                                ? 4
                                : math.max(6, 100 * amount / max),
                            width: 24,
                            decoration: BoxDecoration(
                              color: amount == 0
                                  ? ctx.colors.surfaceContainerHighest
                                  : ctx.colors.primary.withValues(
                                      alpha: today ? 1 : 0.68,
                                    ),
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                          small,
                          SizedBox(
                            width: width - 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(date, style: ctx.fonts.bodySmall),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class Trend extends StatelessWidget {
  final Totals totals;
  final Span span;
  final String? category, payment;
  const Trend(this.totals, this.span, {super.key, this.category, this.payment});
  @override
  Widget build(BuildContext context) {
    final width = (span.days / 60).ceil();
    final amounts = List<int>.filled((span.days / width).ceil(), 0);
    for (final e in totals.daily.entries) {
      amounts[distance(span.start, parseDay(e.key)) ~/ width] += e.value;
    }
    final max = amounts.reduce(math.max);
    final peak = shift(span.start, amounts.indexOf(max) * width);
    final label =
        'Peak ${width == 1 ? 'day' : '$width-day period starting'} ${DateFormat.MMMd().format(peak)} · ${money(max)}';
    return Panel([
      Text('Spending trend', style: context.fonts.titleLarge),
      small,
      Text(label),
      gap,
      SizedBox(
        height: 120,
        child: LineChart(
          LineChartData(
            minY: 0,
            maxY: math.max(1, max * 1.1),
            minX: 0,
            maxX: math.max(1, amounts.length - 1).toDouble(),
            titlesData: const FlTitlesData(show: false),
            borderData: FlBorderData(show: false),
            gridData: const FlGridData(drawVerticalLine: false),
            lineTouchData: LineTouchData(
              enabled: true,
              handleBuiltInTouches: false,
              touchCallback: (event, response) {
                if (event is! FlTapUpEvent ||
                    response?.lineBarSpots?.isNotEmpty != true) {
                  return;
                }
                final start = shift(
                  span.start,
                  response!.lineBarSpots!.first.spotIndex * width,
                );
                final end = shift(start, width - 1);
                context.push(
                  '/history',
                  extra: filter(
                    range: (
                      start: start,
                      end: end.isAfter(span.end) ? span.end : end,
                    ),
                    category: category,
                    payment: payment,
                  ),
                );
              },
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (final (i, n) in amounts.indexed)
                    FlSpot(i.toDouble(), n.toDouble()),
                ],
                color: context.colors.primary,
                barWidth: 3,
                dotData: FlDotData(show: amounts.length < 10),
                belowBarData: BarAreaData(
                  show: true,
                  color: context.colors.primary.withValues(alpha: 0.1),
                ),
              ),
            ],
          ),
          duration: Duration.zero,
        ),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(DateFormat.MMMd().format(span.start)),
          Text(DateFormat.MMMd().format(span.end)),
        ],
      ),
    ]);
  }
}

class Donut extends StatelessWidget {
  final Totals totals;
  final LedgerView view;
  final ValueChanged<String> select;
  const Donut(this.totals, this.view, this.select, {super.key});
  @override
  Widget build(BuildContext context) {
    final entries = totals.categories.entries.toList();
    return Semantics(
      label: 'Spending by category. Totals and percentages below.',
      child: SizedBox(
        height: 200,
        child: Stack(
          alignment: Alignment.center,
          children: [
            PieChart(
              PieChartData(
                startDegreeOffset: -90,
                sectionsSpace: 2,
                centerSpaceRadius: 62,
                pieTouchData: PieTouchData(
                  touchCallback: (event, response) {
                    final i =
                        response?.touchedSection?.touchedSectionIndex ?? -1;
                    if (event is FlTapUpEvent && i >= 0 && i < entries.length) {
                      select(entries[i].key);
                    }
                  },
                ),
                sections: [
                  for (final e in entries)
                    PieChartSectionData(
                      color: catColor(view.categoryMap[e.key]!),
                      radius: 26,
                      value: e.value.toDouble(),
                      showTitle: false,
                    ),
                ],
              ),
              duration: Duration.zero,
            ),
            IgnorePointer(
              child: SizedBox(
                width: 106,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Total'),
                    Amount(totals.total, align: TextAlign.center),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
