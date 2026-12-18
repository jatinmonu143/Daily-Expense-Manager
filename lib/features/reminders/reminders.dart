import '../../core/ui.dart';
import '../../domain/schedules.dart';

class Reminders extends ConsumerWidget {
  const Reminders({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    return screen('Reminders', [
      action('Add Reminder', () => context.push('/reminder/new')),
      if (!ref.read(sessionProvider).enabled)
        TextButton(
          onPressed: () => context.push('/notifications'),
          child: const Text('Android notifications are off or unavailable'),
        ),
      if (s.reminders.isEmpty)
        const Empty(
          'Create a daily, weekly or one-time reminder.',
          icon: Icons.notifications_outlined,
        ),
      for (final r in s.reminders)
        Panel([
          tile(
            r.title,
            Icons.alarm,
            () => context.push('/reminder/${r.id}'),
            subtitle:
                "${r.str('recurrence_rule')} · ${DateFormat('d MMM y, h:mm a').format(reminderTime(r, DateTime.now()) ?? DateTime.parse(r.str('scheduled_at')))}",
            trailing: Switch(
              value: r.yes('is_enabled'),
              onChanged: (v) async {
                if (v) await permission(context, ref);
                if (context.mounted) {
                  await attempt(
                    context,
                    () => ref
                        .read(ledgerProvider.notifier)
                        .change(
                          (w) => w.toggle('reminders', r.id, 'is_enabled', v),
                        ),
                  );
                }
              },
            ),
          ),
        ]),
    ]);
  }
}

class ReminderForm extends ConsumerStatefulWidget {
  final RowData? row;
  const ReminderForm({this.row, super.key});
  @override
  ConsumerState<ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends ConsumerState<ReminderForm> {
  late final r = widget.row;
  late final name = TextEditingController(text: r?.title),
      message = TextEditingController(text: r?.str('description'));
  late String kind = r?.str('reminder_type') ?? 'custom',
      rule = r?.str('recurrence_rule') ?? 'Once';
  late DateTime when = r == null
      ? DateTime.now().add(const Duration(hours: 1))
      : DateTime.parse(r!.str('scheduled_at'));
  late bool enabled = r?.yes('is_enabled') ?? true;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ref.read(ledgerProvider.notifier);
    return screen(r == null ? 'Add Reminder' : 'Edit Reminder', [
      choices(
        ['Custom', 'Daily log', 'Bill'],
        {'custom': 'Custom', 'daily': 'Daily log', 'bill': 'Bill'}[kind]!,
        (v) => setState(() {
          kind = {'Custom': 'custom', 'Daily log': 'daily', 'Bill': 'bill'}[v]!;
          if (kind == 'daily') {
            rule = 'Daily';
            if (name.text.isEmpty) name.text = 'Log today’s expenses';
          }
        }),
      ),
      field(name, 'Reminder title'),
      field(message, 'Description', lines: 2),
      Panel([
        tile('Date', Icons.event, () async {
          final d = await pickDate(context, when);
          if (d != null && mounted) {
            setState(
              () => when = DateTime(
                d.year,
                d.month,
                d.day,
                when.hour,
                when.minute,
              ),
            );
          }
        }, subtitle: DateFormat.yMMMd().format(when)),
        tile('Time', Icons.schedule, () async {
          final v = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(when),
          );
          if (v != null && mounted) {
            setState(
              () => when = DateTime(
                when.year,
                when.month,
                when.day,
                v.hour,
                v.minute,
              ),
            );
          }
        }, subtitle: DateFormat.jm().format(when)),
        if (kind != 'daily')
          choices(repeatOptions, rule, (v) => setState(() => rule = v)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enabled'),
          value: enabled,
          onChanged: (v) => setState(() => enabled = v),
        ),
      ]),
      action(
        'Save Reminder',
        busy
            ? null
            : () async {
                setState(() => busy = true);
                final ok = await attempt(context, () async {
                  require(
                    name.text.trim().isNotEmpty,
                    'Enter a reminder title.',
                  );
                  require(
                    !enabled || rule != 'Once' || when.isAfter(DateTime.now()),
                    'Select a future date and time.',
                  );
                  if (enabled) await permission(context, ref);
                  if (!mounted) return;
                  await ctrl.change(
                    (w) => w.save('reminders', {
                      'title': name.text.trim(),
                      'description': message.text.trim(),
                      'reminder_type': kind,
                      'scheduled_at': when.toIso8601String(),
                      'recurrence_rule': rule,
                      'notification_id':
                          r?['notification_id'] ?? stableId(uid()),
                      'is_enabled': enabled ? 1 : 0,
                    }, id: r?.id),
                  );
                });
                if (!context.mounted) return;
                setState(() => busy = false);
                if (ok) {
                  toast(
                    context,
                    ref.read(sessionProvider).enabled
                        ? 'Reminder saved.'
                        : 'Saved. Android notifications are unavailable.',
                  );
                  context.pop();
                }
              },
      ),
      if (r != null)
        action('Delete Reminder', () async {
          final router = GoRouter.of(context);
          if (await confirm(
                context,
                'Delete reminder?',
                'Future alerts for it will be cancelled.',
                'Delete',
              ) &&
              context.mounted &&
              await attempt(
                context,
                () => ctrl.change((w) => w.delete('reminders', r!.id)),
              )) {
            router.pop();
          }
        }, danger: true),
    ]);
  }
}

class NotificationCenter extends ConsumerWidget {
  const NotificationCenter({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(ledgerProvider).alerts;
    final ctrl = ref.read(ledgerProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Notification preferences',
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: alerts.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return alerts.isEmpty
                  ? const Empty(
                      'No activity yet.',
                      icon: Icons.notifications_outlined,
                    )
                  : Column(
                      children: [
                        const Text(
                          'App activity and due reminders. Android delivery can vary.',
                        ),
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: () => attempt(
                                context,
                                () => ctrl.change((w) => w.readAll()),
                              ),
                              child: const Text('Mark all as read'),
                            ),
                            TextButton(
                              onPressed: () async {
                                if (await confirm(
                                      context,
                                      'Clear history?',
                                      'This removes all activity messages.',
                                      'Clear',
                                    ) &&
                                    context.mounted) {
                                  await attempt(
                                    context,
                                    () => ctrl.change((w) => w.clearAlerts()),
                                  );
                                }
                              },
                              child: const Text('Clear history'),
                            ),
                          ],
                        ),
                      ],
                    );
            }
            final n = alerts[i - 1], type = n.str('notification_type');
            final read = n.yes('is_read');
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(
                [
                  Row(
                    children: [
                      Badge(
                        isLabelVisible: !read,
                        child: BadgeIcon(
                          null,
                          icon: switch (type) {
                            'bill' => Icons.event_repeat,
                            'budget' => Icons.savings_outlined,
                            'expense' => Icons.receipt_long,
                            _ => Icons.alarm,
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(n.title, style: context.fonts.titleMedium),
                      ),
                      IconButton(
                        tooltip: read ? 'Mark unread' : 'Mark read',
                        onPressed: () => attempt(
                          context,
                          () => ctrl.change(
                            (w) => w.toggle(
                              'notifications',
                              n.id,
                              'is_read',
                              !read,
                            ),
                          ),
                        ),
                        icon: Icon(
                          read
                              ? Icons.mark_email_unread_outlined
                              : Icons.mark_email_read_outlined,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete notification',
                        onPressed: () async {
                          if (await confirm(
                                context,
                                'Delete notification?',
                                n.title,
                                'Delete',
                              ) &&
                              context.mounted) {
                            await attempt(
                              context,
                              () => ctrl.change(
                                (w) => w.delete('notifications', n.id),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                  small,
                  Text(n.str('message')),
                  small,
                  Text(
                    DateFormat('d MMM y, h:mm a')
                        .format(DateTime.parse(n.str('created_at')).toLocal()),
                    style: context.fonts.bodySmall,
                  ),
                ],
                onTap: () async {
                  final router = GoRouter.of(context);
                  await attempt(
                    context,
                    () => ctrl.change(
                      (w) => w.toggle('notifications', n.id, 'is_read', true),
                    ),
                  );
                  router.push('/$type/${n.str('related_entity_id')}');
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
