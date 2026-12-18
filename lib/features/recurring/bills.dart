import '../../core/ui.dart';

class Bills extends ConsumerWidget {
  const Bills({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    return screen('Recurring bills', [
      action('Add Bill', () => context.push('/bill/new')),
      if (s.bills.isEmpty)
        const Empty(
          'Add rent, subscriptions or regular bills to track due dates.',
          icon: Icons.event_repeat,
        ),
      for (final r in s.bills)
        Panel([
          tile(
            r.title,
            Icons.repeat,
            () => context.push('/bill/${r.id}'),
            category: s.categoryMap[r.category],
            subtitle:
                "${r.yes('is_active') ? 'Due ${DateFormat(s.prefs['format']).format(r.date('next_due_date'))}' : 'Paused or ended'} · ${money(r.amount)}\n${r.str('frequency')} · ${r.yes('auto_record') ? 'Automatic' : 'Manual'}",
          ),
        ]),
    ]);
  }
}

class BillDetails extends ConsumerWidget {
  final RowData r;
  const BillDetails(this.r, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    final ctrl = ref.read(ledgerProvider.notifier);
    final active = r.yes('is_active'), auto = r.yes('auto_record');
    final end = r['end_date'] == null ? null : r.date('end_date');
    final ended = end != null && end.isBefore(r.date('next_due_date'));
    return screen('Bill Details', [
      Panel([
        Text(r.title, style: context.fonts.titleLarge),
        Amount(r.amount, large: true),
        small,
        Text(
          ended
              ? 'Schedule ended'
              : active
              ? 'Next due · ${r['next_due_date']}'
              : 'Paused',
        ),
      ], hero: true),
      Panel([
        line('Category', s.categoryMap[r.category]!.str('name')),
        line('Payment', r.str('payment_method')),
        line(
          'Frequency',
          r['frequency'] == 'Custom'
              ? 'Every ${r['interval_value']} days'
              : r.str('frequency'),
        ),
        line('Ends', r.str('end_date')),
        line('Recording', auto ? 'Automatic' : 'Manual'),
        line(
          'Reminder',
          r.yes('reminder_enabled')
              ? '${r['reminder_offset']} days before'
              : 'Off',
        ),
        line('Merchant', r.str('merchant_name')),
        line('Notes', r.str('notes')),
      ]),
      if (active && !auto)
        action('Mark as Paid', () async {
          if (!await confirm(
                context,
                'Record payment?',
                'Add ${money(r.amount)} to today’s expenses for the bill due ${r['next_due_date']}?',
                'Mark as Paid',
              ) ||
              !context.mounted) {
            return;
          }
          await attempt(
            context,
            () => ctrl.change((w) => w.pay(r.id, r.str('next_due_date'))),
          );
        }),
      action(
        'Edit Bill',
        () => context.push('/edit/bill', extra: r),
        secondary: true,
      ),
      if (!ended)
        action(active ? 'Pause' : 'Resume', () async {
          if (!active &&
              auto &&
              (!await confirm(
                    context,
                    'Resume automatic recording?',
                    'All missed payments since ${r['next_due_date']} will be recorded.',
                    'Resume',
                  ) ||
                  !context.mounted)) {
            return;
          }
          await attempt(
            context,
            () => ctrl.change(
              (w) => w.toggle('recurring_expenses', r.id, 'is_active', !active),
            ),
          );
        }, secondary: true),
      action('Delete Bill', () async {
        final router = GoRouter.of(context);
        if (!await confirm(
              context,
              'Delete bill?',
              'Past payments will stay in your history.',
              'Delete',
            ) ||
            !context.mounted) {
          return;
        }
        if (await attempt(
          context,
          () => ctrl.change((w) => w.delete('recurring_expenses', r.id)),
        )) {
          router.pop();
        }
      }, danger: true),
    ]);
  }
}

class BillForm extends ConsumerStatefulWidget {
  final RowData? row;
  const BillForm({this.row, super.key});
  @override
  ConsumerState<BillForm> createState() => _BillFormState();
}

class _BillFormState extends ConsumerState<BillForm> {
  late final r = widget.row;
  late final name = TextEditingController(text: r?.title),
      amount = TextEditingController(text: r == null ? '' : decimal(r!.amount)),
      interval = TextEditingController(
        text: r?.numAt('interval_value').toString() ?? '1',
      ),
      merchant = TextEditingController(text: r?.str('merchant_name')),
      notes = TextEditingController(text: r?.str('notes'));
  late String category = r?.category ?? '',
      payment =
          r?.str('payment_method') ??
          ref.read(ledgerProvider).prefs['payment']!,
      frequency = r?.str('frequency') ?? 'Monthly';
  late DateTime due = r?.date('next_due_date') ?? day(DateTime.now());
  late DateTime? end = r?['end_date'] == null ? null : r!.date('end_date');
  late bool auto = r?.yes('auto_record') ?? false,
      remind = r?.yes('reminder_enabled') ?? false;
  late int offset = r?.numAt('reminder_offset') ?? 1;
  bool busy = false;
  @override
  void dispose() {
    for (final c in [name, amount, interval, merchant, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await attempt(context, () async {
      final value = paise(amount.text);
      final every = frequency == 'Custom'
          ? int.tryParse(interval.text) ?? 0
          : 1;
      require(
        every >= 1 && every <= 365,
        'Choose an interval of 1 to 365 days.',
      );
      require(
        name.text.trim().isNotEmpty && category.isNotEmpty,
        'Enter a bill title and choose a category.',
      );
      require(
        end == null || !end!.isBefore(due),
        'End date must be on or after the next due date.',
      );
      if (auto && !due.isAfter(day(DateTime.now()))) {
        require(
          await confirm(
            context,
            'Record past payments?',
            'Every due occurrence from ${iso(due)} through today will be added to expenses.',
            'Record',
          ),
          'Bill was not saved.',
        );
      }
      if (!mounted) return;
      if (remind) await permission(context, ref);
      if (!mounted) return;
      final anchor =
          r != null &&
              r!['next_due_date'] == iso(due) &&
              r!['frequency'] == frequency
          ? r!['start_date']
          : iso(due);
      await ref
          .read(ledgerProvider.notifier)
          .change(
            (w) => w.save('recurring_expenses', {
              'title': name.text.trim(),
              'amount_minor': value,
              'merchant_name': merchant.text.trim(),
              'notes': notes.text.trim(),
              'category_id': category,
              'payment_method': payment,
              'frequency': frequency,
              'interval_value': every,
              'start_date': anchor,
              'next_due_date': iso(due),
              'end_date': end == null ? null : iso(end!),
              'auto_record': auto ? 1 : 0,
              'reminder_enabled': remind ? 1 : 0,
              'reminder_offset': offset,
              'is_active': r?['is_active'] ?? 1,
            }, id: r?.id),
          );
    });
    if (mounted) {
      setState(() => busy = false);
      if (ok) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    return screen(r == null ? 'Add Bill' : 'Edit Bill', [
      field(name, 'Bill title'),
      field(amount, 'Amount in ₹', number: true),
      Panel([
        tile(
          s.categoryMap[category]?.str('name') ?? 'Select category',
          Icons.category,
          () async {
            final c = await pickCategory(context);
            if (c != null && mounted) setState(() => category = c);
          },
          category: s.categoryMap[category],
        ),
        tile(payment, payIcon(payment), () async {
          final v = await pickPayment(context, payment);
          if (v != null && mounted) setState(() => payment = v);
        }, subtitle: 'Payment method'),
      ]),
      Panel([
        Text('Frequency', style: context.fonts.titleMedium),
        choices(frequencies, frequency, (v) => setState(() => frequency = v)),
        if (frequency == 'Custom')
          field(interval, 'Repeat every N days', number: true),
        tile('Next due date', Icons.event, () async {
          final d = await pickDate(context, due);
          if (d != null && mounted) setState(() => due = d);
        }, subtitle: iso(due)),
        tile(
          'End date',
          Icons.event_busy,
          () async {
            final d = await pickDate(context, end ?? due);
            if (d != null && mounted) setState(() => end = d);
          },
          subtitle: end == null ? 'No end date' : iso(end!),
          trailing: end == null
              ? null
              : IconButton(
                  tooltip: 'Clear end date',
                  onPressed: () => setState(() => end = null),
                  icon: const Icon(Icons.close),
                ),
        ),
      ]),
      Panel([
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Record automatically'),
          subtitle: const Text(
            'Records due expenses when the app runs. No money is transferred.',
          ),
          value: auto,
          onChanged: (v) => setState(() => auto = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bill reminder'),
          value: remind,
          onChanged: (v) => setState(() => remind = v),
        ),
        if (remind) ...[
          Text('$offset days before · around 9 am'),
          Slider(
            value: offset.toDouble(),
            max: 31,
            divisions: 31,
            onChanged: (v) => setState(() => offset = v.round()),
          ),
        ],
      ]),
      field(merchant, 'Merchant (optional)'),
      field(notes, 'Notes (optional)'),
      action('Save Bill', busy ? null : save),
    ]);
  }
}
