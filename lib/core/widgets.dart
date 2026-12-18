import 'package:sqflite/sqflite.dart' show DatabaseException;

import 'ui.dart';

extension Style on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get fonts => Theme.of(this).textTheme;
  StatusColors get status => Theme.of(this).extension<StatusColors>()!;
  bool get narrow =>
      MediaQuery.sizeOf(this).width / MediaQuery.textScalerOf(this).scale(1) <
      360;
}

const gap = SizedBox(height: 16), small = SizedBox(height: 8);
const icons = <String, IconData>{
  'chai': Icons.local_cafe_rounded,
  'snacks': Icons.fastfood_rounded,
  'food': Icons.restaurant_rounded,
  'petrol': Icons.local_gas_station_rounded,
  'transport': Icons.directions_car_rounded,
  'groceries': Icons.shopping_basket_rounded,
  'shopping': Icons.shopping_bag_rounded,
  'bills': Icons.receipt_long_rounded,
  'mobile': Icons.smartphone_rounded,
  'health': Icons.medical_services_rounded,
  'entertainment': Icons.movie_rounded,
  'education': Icons.school_rounded,
  'household': Icons.home_rounded,
  'other': Icons.more_horiz,
  'pets': Icons.pets,
  'fitness': Icons.fitness_center,
  'gifts': Icons.redeem,
  'travel': Icons.flight,
  'music': Icons.music_note,
  'savings': Icons.savings_rounded,
};
const payIcons = [
  Icons.payments_outlined,
  Icons.qr_code_2,
  Icons.credit_card,
  Icons.credit_score,
  Icons.account_balance_outlined,
  Icons.more_horiz,
];
IconData payIcon(String value) => payIcons[payments.indexOf(value).clamp(0, 5)];
Color catColor(RowData r) =>
    Color(int.parse('ff${r.str('color_hex')}', radix: 16));

class BadgeIcon extends StatelessWidget {
  final RowData? category;
  final IconData? icon;
  final double size;
  const BadgeIcon(this.category, {super.key, this.icon, this.size = 44});
  @override
  Widget build(BuildContext context) {
    final c = category == null ? context.colors.primary : catColor(category!);
    final dark = context.colors.brightness == Brightness.dark;
    final ink = Color.lerp(
      c,
      dark ? Colors.white : Colors.black,
      dark ? 0.42 : .18,
    )!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: dark ? 0.23 : .12),
        borderRadius: BorderRadius.circular(size * .34),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon ??
            icons[category?.str('icon_key')] ??
            Icons.account_balance_wallet_rounded,
        color: ink,
        size: size * .54,
      ),
    );
  }
}

class Panel extends StatelessWidget {
  final List<Widget> children;
  final bool hero;
  final VoidCallback? onTap;
  final double padding;
  const Panel(
    this.children, {
    this.hero = false,
    this.onTap,
    this.padding = 16,
    super.key,
  });
  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(hero ? 24 : 16),
      side: hero
          ? BorderSide.none
          : BorderSide(color: context.colors.outlineVariant),
    );
    return Material(
      color: hero ? context.colors.primaryContainer : context.colors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      ),
    );
  }
}

class Amount extends StatelessWidget {
  final int value;
  final bool large;
  final TextAlign align;
  const Amount(
    this.value, {
    this.large = false,
    this.align = TextAlign.start,
    super.key,
  });
  @override
  Widget build(BuildContext context) => Align(
    alignment: align == TextAlign.center
        ? Alignment.center
        : align == TextAlign.end
        ? Alignment.centerRight
        : Alignment.centerLeft,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        money(value),
        style: large ? context.fonts.displaySmall : context.fonts.titleMedium,
      ),
    ),
  );
}

class Heading extends StatelessWidget {
  final String label;
  final String? action;
  final VoidCallback? onTap;
  const Heading(this.label, {this.action, this.onTap, super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.fonts.titleLarge)),
        if (action != null)
          Flexible(
            fit: FlexFit.tight,
            child: Align(
              alignment: Alignment.centerRight,

              child: TextButton(onPressed: onTap, child: Text(action!)),
            ),
          ),
      ],
    ),
  );
}

class Empty extends StatelessWidget {
  final String message;
  final IconData icon;
  const Empty(
    this.message, {
    this.icon = Icons.receipt_long_outlined,
    super.key,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
    child: Column(
      children: [
        BadgeIcon(null, icon: icon, size: 56),
        gap,
        Text(
          message,
          textAlign: TextAlign.center,
          style: context.fonts.bodyLarge,
        ),
      ],
    ),
  );
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  final double spacing;
  const PageBody(this.children, {this.spacing = 16, super.key});
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
          children: [
            for (final (i, w) in children.indexed) ...[
              if (i > 0) SizedBox(height: spacing),
              w,
            ],
          ],
        ),
      ),
    ),
  );
}

Widget screen(String title, List<Widget> children, {List<Widget>? actions}) =>
    Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: PageBody(children),
    );
Widget pair(BuildContext context, Widget first, Widget second) => context.narrow
    ? Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, small, second],
      )
    : Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 12),
          Expanded(child: second),
        ],
      );
Widget line(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(flex: 2, child: Text(label)),
      Expanded(
        flex: 3,
        child: Text(
          value.isEmpty ? '—' : value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ],
  ),
);
Widget tile(
  String title,
  IconData icon,
  VoidCallback? tap, {
  String? subtitle,
  Widget? trailing,
  RowData? category,
}) => ListTile(
  leading: BadgeIcon(category, icon: category == null ? icon : null),
  title: Text(title),
  subtitle: subtitle == null ? null : Text(subtitle),
  trailing: trailing ?? (tap == null ? null : const Icon(Icons.chevron_right)),
  onTap: tap,
);
Widget choices(
  List<String> values,
  String selected,
  ValueChanged<String> onSelect,
) => Wrap(
  spacing: 8,
  runSpacing: 4,
  children: [
    for (final v in values)
      ChoiceChip(
        label: Text(v),
        selected: selected == v,
        showCheckmark: false,
        onSelected: (_) => onSelect(v),
      ),
  ],
);
Widget horizontal(List<Widget> children) => SingleChildScrollView(
  scrollDirection: Axis.horizontal,
  child: Row(
    children: [
      for (final w in children)
        Padding(padding: const EdgeInsets.only(right: 8), child: w),
    ],
  ),
);
Widget field(
  TextEditingController ctrl,
  String label, {
  bool number = false,
  int lines = 1,
  String? hint,
  ValueChanged<String>? changed,
}) => TextField(
  controller: ctrl,
  onChanged: changed,
  maxLines: lines,
  keyboardType: number
      ? const TextInputType.numberWithOptions(decimal: true)
      : lines > 1
      ? TextInputType.multiline
      : TextInputType.text,
  decoration: InputDecoration(labelText: label, hintText: hint),
);
Widget action(
  String label,
  VoidCallback? tap, {
  bool secondary = false,
  bool danger = false,
}) => secondary
    ? OutlinedButton(onPressed: tap, child: Text(label))
    : Builder(
        builder: (ctx) => FilledButton(
          onPressed: tap,
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: ctx.colors.error,
                  foregroundColor: ctx.colors.onError,
                )
              : null,
          child: Text(label, textAlign: TextAlign.center),
        ),
      );
void toast(BuildContext ctx, String msg) {
  if (!ctx.mounted) return;
  ScaffoldMessenger.of(ctx)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
}

String errorText(Object e) {
  if (e is InputError) return e.message;
  if (e is DatabaseException) {
    if (e.toString().contains('overlapping budget')) {
      return 'An equivalent budget overlaps this period.';
    }
    if (e.isUniqueConstraintError()) {
      return 'This record already exists. Check the name or date.';
    }
  }
  return 'Could not complete this action. Check the details and available storage.';
}

Future<bool> attempt(BuildContext ctx, Future<void> Function() run) async {
  try {
    await run();
    return true;
  } catch (e) {
    if (ctx.mounted) toast(ctx, errorText(e));
    return false;
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String verb,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => c.pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: () => c.pop(true), child: Text(verb)),
        ],
      ),
    ) ??
    false;
Future<T?> sheet<T>(BuildContext context, String title, WidgetBuilder builder) {
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(title, style: ctx.fonts.headlineSmall)),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => ctx.pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              gap,
              builder(ctx),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<DateTime?> pickDate(
  BuildContext ctx,
  DateTime date, {
  bool past = false,
}) => showDatePicker(
  context: ctx,
  initialDate: date,
  firstDate: DateTime(1900),
  lastDate: past ? DateTime.now() : DateTime(2199, 12, 31),
);
Future<Span?> pickRange(BuildContext ctx, Span initial) {
  var from = initial.start, to = initial.end;
  return sheet(
    ctx,
    'Custom Date Range',
    (ctx) => StatefulBuilder(
      builder: (context, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final start in [true, false])
            tile(
              start ? 'Start date' : 'End date',
              Icons.calendar_today_outlined,
              () async {
                final result = await pickDate(context, start ? from : to);
                if (result != null && context.mounted) {
                  set(() {
                    if (start) {
                      from = result;
                    } else {
                      to = result;
                    }
                  });
                }
              },
              subtitle: DateFormat.yMMMd().format(start ? from : to),
            ),
          if (from.isAfter(to))
            Text(
              'End date must follow start date.',
              style: TextStyle(color: context.colors.error),
            ),
          gap,
          action(
            'Apply Date Range',
            from.isAfter(to) ? null : () => context.pop((start: from, end: to)),
          ),
        ],
      ),
    ),
  );
}

Future<String?> pickPayment(BuildContext ctx, String selected) => sheet(
  ctx,
  'Select Payment Method',
  (c) => Column(
    children: [
      for (final p in payments)
        tile(
          p,
          payIcon(p),
          () => c.pop(p),
          trailing: Icon(
            p == selected ? Icons.radio_button_checked : Icons.radio_button_off,
          ),
        ),
    ],
  ),
);
Future<String?> pickCategory(BuildContext ctx, {bool all = false}) {
  var query = '';
  return sheet(
    ctx,
    'Select Category',
    (c) => Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(ledgerProvider);
        return StatefulBuilder(
          builder: (context, set) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search categories',
                ),
                onChanged: (v) => set(() => query = v.toLowerCase()),
              ),
              if (!all)
                TextButton.icon(
                  onPressed: () => context.push('/category/new'),
                  icon: const Icon(Icons.add),
                  label: const Text('Add New'),
                ),
              for (final r in all ? state.categories : state.active)
                if (r.str('name').toLowerCase().contains(query))
                  tile(
                    r.str('name'),
                    Icons.category,
                    () => context.pop(r.id),
                    category: r,
                    subtitle: r.yes('is_archived') ? 'Archived' : null,
                  ),
            ],
          ),
        );
      },
    ),
  );
}

Widget asyncView<T>(
  AsyncValue<T> value,
  Widget Function(T) content, {
  VoidCallback? retry,
}) => value.when(
  data: content,
  skipLoadingOnReload: true,
  loading: () => const Center(
    child: Padding(
      padding: EdgeInsets.all(12),
      child: CircularProgressIndicator(),
    ),
  ),
  error: (e, _) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(errorText(e)),
      if (retry != null)
        TextButton(onPressed: retry, child: const Text('Retry')),
    ],
  ),
);

class RecordPage extends ConsumerWidget {
  final String table, id;
  final Widget Function(RowData) builder;
  const RecordPage(this.table, this.id, this.builder, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = recordProvider((table, id));
    return asyncView(
      ref.watch(key),
      (r) => r == null
          ? screen('Unavailable', [
              const Empty('This record is no longer available.'),
            ])
          : builder(r),
      retry: () => ref.invalidate(key),
    );
  }
}

class ExpenseTile extends ConsumerWidget {
  final RowData row;
  const ExpenseTile(this.row, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = ref.watch(
      ledgerProvider.select((s) => s.categoryMap[row.category]),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.title, style: context.fonts.titleMedium),
        Text(
          "${row.str('category_name')} · ${row.str('payment_method')}",
          style: context.fonts.bodySmall,
        ),
        if (context.narrow) Amount(row.amount),
      ],
    );
    return InkWell(
      onTap: () => context.push('/expense/${row.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            BadgeIcon(category),
            const SizedBox(width: 12),
            Expanded(flex: 3, child: info),
            if (!context.narrow)
              Flexible(
                flex: 2,
                child: Amount(row.amount, align: TextAlign.end),
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> permission(BuildContext context, WidgetRef ref) async {
  final session = ref.read(sessionProvider);
  if (session.enabled) return true;
  if (!await confirm(
    context,
    'Allow reminders?',
    'Android needs notification access to show reminders and budget alerts. You can still use the in-app activity centre.',
    'Continue',
  )) {
    return false;
  }
  final ok = await session.alerts.request();
  if (!ok && context.mounted) {
    toast(
      context,
      'Android notifications are off. Enable them in system settings.',
    );
  }
  return ok;
}
