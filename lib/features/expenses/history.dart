import 'dart:async';

import '../../core/ui.dart';

class History extends ConsumerStatefulWidget {
  final Filter? initial;
  const History({this.initial, super.key});
  @override
  ConsumerState<History> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<History> {
  late Filter f = widget.initial ?? filter();
  late final search = TextEditingController(text: f.search);
  Timer? debounce;
  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  void apply(Filter next) {
    debounce?.cancel();
    if (search.text != next.search) search.text = next.search;
    setState(() => f = next);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    final total = totalsProvider(f);
    final active = [
      if (f.range != null) f.range!.label,
      if (f.category != null)
        s.categoryMap[f.category]?.str('name') ?? 'Category',
      ?f.payment,
      if (f.min != null) 'From ${money(f.min!)}',
      if (f.max != null) 'Up to ${money(f.max!)}',
      if (f.sort != 'Newest') f.sort,
    ];
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search expenses',
            suffixIcon: IconButton(
              tooltip: 'Search & Filter',
              onPressed: () async {
                final result = await sheet<Filter>(
                  context,
                  'Search & Filter',
                  (c) => Filters(f),
                );
                if (result != null && mounted) apply(result);
              },
              icon: Badge(
                isLabelVisible: active.isNotEmpty,
                child: const Icon(Icons.tune),
              ),
            ),
          ),
          onChanged: (text) {
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 280), () {
              if (mounted) {
                setState(
                  () => f = filter(
                    range: f.range,
                    category: f.category,
                    payment: f.payment,
                    min: f.min,
                    max: f.max,
                    sort: f.sort,
                    search: text,
                  ),
                );
              }
            });
          },
        ),
        small,
        if (active.isNotEmpty || f.search.isNotEmpty)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              for (final label in active) Chip(label: Text(label)),
              TextButton(
                onPressed: () => apply(filter()),
                child: const Text('Clear filters'),
              ),
            ],
          ),
        horizontal([
          for (final c in <RowData?>[null, ...s.active])
            ChoiceChip(
              label: Text(c?.str('name') ?? 'All'),
              selected: c?.id == f.category,
              showCheckmark: false,
              onSelected: (_) => apply(
                filter(
                  range: f.range,
                  category: c?.id,
                  payment: f.payment,
                  min: f.min,
                  max: f.max,
                  sort: f.sort,
                  search: search.text,
                ),
              ),
            ),
        ]),
        small,
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initial == null ? 'Expenses' : 'Transactions'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(child: header),
                ),
                ...ref
                    .watch(total)
                    .when<List<Widget>>(
                      data: (totals) => [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverToBoxAdapter(
                            child: Panel([
                              Text(f.range?.label ?? 'All dates'),
                              Amount(totals.total, large: true),
                              Text('${totals.count} transactions'),
                            ], hero: true),
                          ),
                        ),
                        if (totals.count == 0)
                          SliverToBoxAdapter(
                            child: Empty(
                              f == filter()
                                  ? 'No expenses yet. Add your first expense.'
                                  : 'No expenses match these filters.',
                            ),
                          ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
                          sliver: SliverList.builder(
                            itemCount: totals.count,
                            itemBuilder: (ctx, i) => _HistoryRow(f, totals, i),
                          ),
                        ),
                      ],
                      loading: () => [
                        const SliverToBoxAdapter(
                          child: LinearProgressIndicator(),
                        ),
                      ],
                      error: (_, _) => [
                        SliverToBoxAdapter(
                          child: action(
                            'Retry loading expenses',
                            () => ref.invalidate(total),
                          ),
                        ),
                      ],
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryRow extends ConsumerWidget {
  final Filter f;
  final Totals totals;
  final int index;
  const _HistoryRow(this.f, this.totals, this.index);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const size = 50;
    final start = index ~/ size * size;
    final key = pageProvider((
      f: f,
      offset: start == 0 ? 0 : start - 1,
      count: size + 1,
    ));
    final format = ref.watch(ledgerProvider.select((s) => s.prefs['format']));
    return ref
        .watch(key)
        .when(
          loading: () => const SizedBox(height: 64),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(key),
            child: const Text('Retry'),
          ),
          data: (rows) {
            final i = index - start + (start > 0 ? 1 : 0);
            if (i >= rows.length) return const SizedBox.shrink();
            final r = rows[i];
            final date = r.str('expense_date');
            final group = i == 0 || rows[i - 1]['expense_date'] != date;
            return Column(
              children: [
                if (group)
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            DateFormat(format).format(parseDay(date)),
                            style: context.fonts.titleMedium,
                          ),
                        ),
                        Flexible(
                          child: Amount(
                            totals.daily[date]!,
                            align: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                  ),
                ExpenseTile(r),
                Divider(height: 1, color: context.colors.outlineVariant),
              ],
            );
          },
        );
  }
}

class Filters extends ConsumerStatefulWidget {
  final Filter initial;
  const Filters(this.initial, {super.key});
  @override
  ConsumerState<Filters> createState() => _FiltersState();
}

class _FiltersState extends ConsumerState<Filters> {
  late Span? range = widget.initial.range;
  late String? category = widget.initial.category,
      payment = widget.initial.payment;
  late String sort = widget.initial.sort;
  late final min = TextEditingController(
        text: widget.initial.min == null ? '' : decimal(widget.initial.min!),
      ),
      max = TextEditingController(
        text: widget.initial.max == null ? '' : decimal(widget.initial.max!),
      );
  String? error;
  @override
  void dispose() {
    min.dispose();
    max.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile(range?.label ?? 'All dates', Icons.date_range, () async {
          final v = await pickRange(context, range ?? s.span('This Month'));
          if (v != null && mounted) setState(() => range = v);
        }),
        horizontal([
          for (final p in periods.take(6))
            ActionChip(
              label: Text(p),
              onPressed: () => setState(() => range = s.span(p)),
            ),
        ]),
        tile(
          s.categoryMap[category]?.str('name') ?? 'All categories',
          Icons.category_outlined,
          () async {
            final c = await pickCategory(context, all: true);
            if (c != null && mounted) setState(() => category = c);
          },
        ),
        tile(
          payment ?? 'All payment methods',
          Icons.payments_outlined,
          () async {
            final p = await pickPayment(context, payment ?? '');
            if (p != null && mounted) setState(() => payment = p);
          },
        ),
        gap,
        pair(
          context,
          field(min, 'Min amount', number: true),
          field(max, 'Max amount', number: true),
        ),
        gap,
        Text('Sort by', style: context.fonts.titleMedium),
        choices(
          ['Newest', 'Oldest', 'Highest', 'Lowest'],
          sort,
          (s) => setState(() => sort = s),
        ),
        if (error != null)
          Text(error!, style: TextStyle(color: context.colors.error)),
        gap,
        action('Apply Filters', () {
          try {
            final a = min.text.isEmpty ? null : paise(min.text, zero: true),
                b = max.text.isEmpty ? null : paise(max.text, zero: true);
            require(
              a == null || b == null || a <= b,
              'Minimum exceeds maximum.',
            );
            context.pop(
              filter(
                range: range,
                category: category,
                payment: payment,
                min: a,
                max: b,
                sort: sort,
                search: widget.initial.search,
              ),
            );
          } catch (e) {
            setState(() => error = errorText(e));
          }
        }),
        TextButton(
          onPressed: () => context.pop(filter()),
          child: const Text('Reset Filters'),
        ),
      ],
    );
  }
}
