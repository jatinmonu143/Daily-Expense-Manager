import '../../core/ui.dart';
import '../../domain/schedules.dart';

const stories = [
  (
    'Every rupee counts.',
    'Log morning chai, snacks, petrol, groceries and manual UPI payments in just a few taps.',
    Icons.account_balance_wallet_rounded,
    Icons.local_cafe_rounded,
    Icons.currency_rupee_rounded,
  ),
  (
    'Know where your money goes.',
    'See weekly and monthly trends, top categories and cash versus UPI spending at a glance.',
    Icons.pie_chart_rounded,
    Icons.bar_chart_rounded,
    Icons.calendar_month_rounded,
  ),
  (
    'Spend smarter, every day.',
    'Set budgets and get gentle bill reminders. Your records stay private and offline on this device.',
    Icons.savings_rounded,
    Icons.notifications_active_rounded,
    Icons.shield_rounded,
  ),
];

class Welcome extends ConsumerStatefulWidget {
  const Welcome({super.key});
  @override
  ConsumerState<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends ConsumerState<Welcome> {
  int index = 0;
  final pager = PageController();
  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        TextButton(
          onPressed: () => context.go('/setup'),
          child: const Text('Skip'),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: pager,
              itemCount: stories.length,
              onPageChanged: (i) => setState(() => index = i),
              itemBuilder: (ctx, i) {
                final (title, body, icon, left, right) = stories[i];
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        ExcludeSemantics(
                          child: SizedBox(
                            width: 264,
                            height: 244,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CircleAvatar(
                                  radius: 108,
                                  backgroundColor: ctx.colors.primaryContainer,
                                ),
                                CircleAvatar(
                                  radius: 82,
                                  backgroundColor: ctx.colors.surface,
                                  child: Icon(
                                    icon,
                                    size: 108,
                                    color: ctx.colors.primary,
                                  ),
                                ),
                                Positioned(
                                  left: 8,
                                  bottom: 34,
                                  child: Transform.rotate(
                                    angle: -.18,
                                    child: CircleAvatar(
                                      radius: 33,
                                      backgroundColor: const Color(0xffffe8be),
                                      child: Icon(
                                        left,
                                        color: const Color(0xff975907),
                                        size: 34,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 14,
                                  top: 12,
                                  child: Transform.rotate(
                                    angle: .18,
                                    child: CircleAvatar(
                                      radius: 32,
                                      backgroundColor: ctx.colors.primary,
                                      child: Icon(
                                        right,
                                        color: ctx.colors.onPrimary,
                                        size: 34,
                                      ),
                                    ),
                                  ),
                                ),
                                const Positioned(
                                  left: 30,
                                  top: 20,
                                  child: Icon(
                                    Icons.auto_awesome_rounded,
                                    color: Color(0xffecaa32),
                                  ),
                                ),
                                Positioned(
                                  bottom: 18,
                                  right: 34,
                                  child: Icon(
                                    Icons.add_rounded,
                                    color: ctx.colors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 36),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: ctx.fonts.displaySmall,
                        ),
                        gap,
                        Text(
                          body,
                          textAlign: TextAlign.center,
                          style: ctx.fonts.bodyLarge!.copyWith(
                            color: ctx.colors.onSurfaceVariant,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: i == index ? 24 : 8,
                  height: 8,
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: i == index
                        ? context.colors.primary
                        : context.colors.outlineVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => index == 2
                    ? context.go('/setup')
                    : pager.animateToPage(
                        index + 1,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                      ),
                label: Text(index == 2 ? 'Get Started' : 'Next'),
                icon: const Icon(Icons.arrow_forward),
                iconAlignment: IconAlignment.end,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class Setup extends ConsumerStatefulWidget {
  const Setup({super.key});
  @override
  ConsumerState<Setup> createState() => _SetupState();
}

class _SetupState extends ConsumerState<Setup> {
  String payment = 'UPI', week = 'Monday';
  final amount = TextEditingController(), name = TextEditingController();
  bool remind = false, busy = false;
  TimeOfDay time = const TimeOfDay(hour: 20, minute: 0);
  @override
  void dispose() {
    amount.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> save(bool skip) async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await attempt(context, () async {
      final limit = skip || amount.text.isEmpty ? null : paise(amount.text);
      if (!skip && (remind || limit != null)) await permission(context, ref);
      if (!mounted) return;
      final month = period('This Month', DateTime.now());
      await ref.read(ledgerProvider.notifier).change((w) async {
        await w.preferences({
          'onboarded': 'yes',
          if (!skip) ...{
            'week': week,
            'name': name.text.trim(),
            'payment': payment,
          },
        });
        if (limit != null) {
          await w.save('budgets', {
            'name': 'Monthly budget',
            'amount_minor': limit,
            'period_type': 'Monthly',
            'start_date': iso(month.start),
            'end_date': iso(month.end),
            'alert_threshold': 80,
          });
        }
        if (remind && !skip) {
          final now = DateTime.now();
          var when = DateTime(
            now.year,
            now.month,
            now.day,
            time.hour,
            time.minute,
          );
          if (when.isBefore(now)) {
            when = DateTime(
              now.year,
              now.month,
              now.day + 1,
              time.hour,
              time.minute,
            );
          }
          await w.save('reminders', {
            'title': 'Daily expense reminder',
            'description': 'Take a moment to log today’s expenses.',
            'reminder_type': 'daily',
            'scheduled_at': when.toIso8601String(),
            'recurrence_rule': 'Daily',
            'notification_id': stableId(uid()),
            'is_enabled': 1,
          });
        }
      });
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) context.go('/');
  }

  @override
  Widget build(BuildContext context) => screen(
    'Quick Setup',
    [
      Text('Personalize your tracker', style: context.fonts.headlineSmall),
      const Text('No sign-up needed. Everything stays offline on your device.'),
      field(name, 'Your name (optional)'),
      Panel([
        Text('Default payment method', style: context.fonts.titleMedium),
        small,
        choices(payments, payment, (p) => setState(() => payment = p)),
        gap,
        Text('Start day of the week', style: context.fonts.titleMedium),
        small,
        choices(weekDays, week, (d) => setState(() => week = d)),
      ]),
      field(amount, 'Monthly budget in ₹ (optional)', number: true),
      Panel([
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Daily expense reminder'),
          value: remind,
          onChanged: (v) => setState(() => remind = v),
        ),
        if (remind)
          tile('Reminder time', Icons.schedule, () async {
            final v = await showTimePicker(context: context, initialTime: time);
            if (v != null && mounted) setState(() => time = v);
          }, subtitle: time.format(context)),
      ]),
      action('Continue', busy ? null : () => save(false)),
    ],
    actions: [
      TextButton(
        onPressed: busy ? null : () => save(true),
        child: const Text('Set Up Later'),
      ),
    ],
  );
}
