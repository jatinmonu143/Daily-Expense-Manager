import '../../core/ui.dart';

Future<void> quickExpense(BuildContext context, RowData category) => sheet(
  context,
  'Quick Expense',
  (c) => ExpenseForm(quick: true, draft: {'category_id': category.id}),
);

class ExpenseForm extends ConsumerStatefulWidget {
  final RowData? row, draft;
  final bool quick;
  const ExpenseForm({this.row, this.draft, this.quick = false, super.key});
  @override
  ConsumerState<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<ExpenseForm> {
  late final RowData data = widget.row ?? widget.draft ?? {};
  late final title = TextEditingController(text: data.title),
      amount = TextEditingController(
        text: data.amount == 0 ? '' : decimal(data.amount),
      ),
      merchant = TextEditingController(text: data.str('merchant_name')),
      notes = TextEditingController(text: data.str('notes'));
  late DateTime date = data.containsKey('expense_date')
      ? data.date('expense_date')
      : day(DateTime.now());
  late String category = data.category;
  late String payment =
      data['payment_method'] as String? ??
      ref.read(ledgerProvider).prefs['payment']!;
  bool busy = false, expanded = false;
  String? error;
  @override
  void dispose() {
    for (final c in [title, amount, merchant, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save(bool another) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = paise(amount.text);
      final cat = ref.read(ledgerProvider).categoryMap[category];
      require(
        cat != null &&
            (!cat.yes('is_archived') || widget.row?.category == category),
        'Choose an active category.',
      );
      require(payments.contains(payment), 'Choose a payment method.');
      final values = {
        'title': title.text.trim().isEmpty
            ? cat!.str('name')
            : title.text.trim(),
        'category_id': category,
        'amount_minor': value,
        'payment_method': payment,
        'expense_date': iso(date),
        'merchant_name': merchant.text.trim(),
        'notes': notes.text.trim(),
      };
      await ref
          .read(ledgerProvider.notifier)
          .change((w) => w.save('expenses', values, id: widget.row?.id));
      if (!mounted) return;
      toast(
        context,
        '${money(value)} expense ${widget.row == null ? 'saved' : 'updated'}.',
      );
      if (!another) {
        context.pop();
        return;
      }
      for (final c in [title, amount, merchant, notes]) {
        c.clear();
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = errorText(e));
        toast(context, error!);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ledgerProvider);
    final cat = state.categoryMap[category];
    final quick = widget.quick && !expanded;
    final fields = <Widget>[
      Panel([
        Text('Amount', style: context.fonts.titleMedium),
        TextField(
          key: const ValueKey('expenseAmount'),
          controller: amount,

          autofocus: widget.quick,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: context.fonts.displaySmall,
          decoration: InputDecoration(
            prefixIcon: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '₹',
                style: context.fonts.displaySmall?.copyWith(
                  color: context.colors.primary,
                ),
              ),
            ),

            hintText: '0',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            prefixStyle: context.fonts.displaySmall?.copyWith(
              color: context.colors.primary,
            ),
          ),
        ),
      ], hero: true),
      field(
        title,
        'Expense title',
        hint: cat?.str('name') ?? 'What did you buy?',
      ),
      Panel([
        tile(
          cat?.str('name') ?? 'Select category',
          Icons.grid_view,
          () async {
            final c = await pickCategory(context);
            if (c != null && mounted) setState(() => category = c);
          },
          subtitle: 'Category',
          category: cat,
        ),
        const Divider(),
        tile('Payment method', payIcon(payment), () async {
          final p = await pickPayment(context, payment);
          if (p != null && mounted) setState(() => payment = p);
        }, subtitle: payment),
        if (!quick)
          horizontal([
            for (final p in payments)
              ChoiceChip(
                label: Text(p),
                selected: payment == p,
                showCheckmark: false,
                onSelected: (_) => setState(() => payment = p),
              ),
          ]),
        const Divider(),
        tile(
          DateFormat(state.prefs['format']).format(date),
          Icons.calendar_today_outlined,
          () async {
            final d = await pickDate(context, date, past: true);
            if (d != null && mounted) setState(() => date = d);
          },
          subtitle: 'Expense date',
        ),
      ]),
      if (quick)
        TextButton(
          onPressed: () => setState(() => expanded = true),
          child: const Text('Add Details'),
        )
      else ...[
        field(merchant, 'Merchant name (optional)'),
        field(notes, 'Notes (optional)', lines: 2),
      ],
      if (error != null)
        Semantics(
          liveRegion: true,
          child: Text(error!, style: TextStyle(color: context.colors.error)),
        ),
      action(
        widget.row == null ? 'Save Expense' : 'Update Expense',
        busy ? null : () => save(false),
      ),
      if (widget.row == null && !quick)
        action(
          'Save & Add Another',
          busy ? null : () => save(true),
          secondary: true,
        ),
    ];
    if (widget.quick) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final w in fields) ...[w, small],
        ],
      );
    }
    return screen(widget.row == null ? 'Add Expense' : 'Edit Expense', fields);
  }
}

class ExpenseDetails extends ConsumerWidget {
  final RowData row;
  const ExpenseDetails(this.row, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    final cat = s.categoryMap[row.category];
    String audit(String field) =>
        DateFormat('d MMM y, h:mm a')
            .format(DateTime.parse(row.str(field)).toLocal());
    return screen('Expense Details', [
      Panel([
        Center(child: BadgeIcon(cat, size: 64)),
        gap,
        Text(
          row.title,
          textAlign: TextAlign.center,
          style: context.fonts.titleLarge,
        ),
        small,
        Amount(row.amount, large: true, align: TextAlign.center),
      ], hero: true),
      Panel([
        line('Category', cat?.str('name') ?? ''),
        line('Payment', row.str('payment_method')),
        line(
          'Date',
          DateFormat(s.prefs['format']).format(row.date('expense_date')),
        ),
        line('Merchant', row.str('merchant_name')),
        line('Notes', row.str('notes')),
        const Divider(),
        line('Created', audit('created_at')),
        line('Updated', audit('updated_at')),
      ]),
      action('Edit Expense', () => context.push('/edit/expense', extra: row)),
      action(
        'Duplicate Expense',
        () => context.push(
          '/add',
          extra: {...row, 'expense_date': iso(DateTime.now())},
        ),
        secondary: true,
      ),
      TextButton.icon(
        onPressed: () async {
          if (!await confirm(
                context,
                'Delete expense?',
                'Remove ${row.title} from your history?',
                'Delete',
              ) ||
              !context.mounted) {
            return;
          }
          final ok = await attempt(
            context,
            () => ref
                .read(ledgerProvider.notifier)
                .change((w) => w.delete('expenses', row.id)),
          );
          if (ok && context.mounted) {
            context.pop();
            toast(context, 'Expense deleted.');
          }
        },
        icon: const Icon(Icons.delete_outline),
        label: const Text('Delete Expense'),
        style: TextButton.styleFrom(foregroundColor: context.colors.error),
      ),
    ]);
  }
}
