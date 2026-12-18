import 'dart:convert';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/ui.dart';
import 'codec.dart';

const warning =
    'Exports are readable by anyone and any app you share them with. Choose a private destination.';
Future<void> exportReport(BuildContext context, WidgetRef ref, Filter f) async {
  final repository = ref.read(sessionProvider).repository;
  await attempt(context, () async {
    final rows = await repository.queries.history(f);
    final csv = await Isolate.run(() => encodeCsv(rows));
    if (context.mounted) await deliver(context, csv, false);
  });
}

Future<void> deliver(BuildContext context, String content, bool backup) async {
  final choice = await sheet<String>(
    context,
    backup ? 'Save backup' : 'Export CSV',
    (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(warning),
        gap,
        action('Save to device', () => ctx.pop('save')),
        small,
        action('Share file', () => ctx.pop('share'), secondary: true),
      ],
    ),
  );
  if (choice == null) return;
  final name = "daily-${iso(DateTime.now())}.${backup ? 'json' : 'csv'}";
  final mime = backup ? 'application/json' : 'text/csv';
  final bytes = utf8.encode(content);
  if (choice == 'save') {
    final uri = await FilePicker.saveFile(
      fileName: name,
      bytes: bytes,
      mimeType: mime,
    );
    if (context.mounted && uri != null) toast(context, 'Export saved.');
  } else {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mime)],
        fileNameOverrides: [name],
      ),
    );
  }
}

class FilesPage extends ConsumerStatefulWidget {
  final bool backup;
  const FilesPage({required this.backup, super.key});
  @override
  ConsumerState<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends ConsumerState<FilesPage> {
  bool busy = false;
  String? result;
  Future<void> run(bool import) async {
    if (busy) return;
    setState(() {
      busy = true;
      result = null;
    });
    try {
      final repo = ref.read(sessionProvider).repository;
      final ctrl = ref.read(ledgerProvider.notifier);
      if (!import) {
        if (widget.backup) {
          final data = await repo.backup();
          final json = await Isolate.run(() => encodeBackup(data));
          if (mounted) await deliver(context, json, true);
        } else {
          await exportReport(context, ref, filter());
        }
        return;
      }
      final files = await FilePicker.pickFiles();
      if (files.isEmpty) return;
      final file = files.first;
      const size = 50 * 1024 * 1024;
      require(
        (await file.length() ?? 0) <= size,
        'Choose a file smaller than 50 MB.',
      );
      final bytes = await file.readAsBytes();
      require(bytes.length <= size, 'Choose a file smaller than 50 MB.');
      if (!mounted) return;
      if (widget.backup) {
        final data = await Isolate.run(() => decodeBackup(utf8.decode(bytes)));
        if (!mounted) return;
        final summary = [
          'expenses',
          'categories',
          'budgets',
          'recurring_expenses',
          'reminders',
          'notifications',
        ].map((k) => "${data[k]!.length} ${k.replaceAll('_', ' ')}").join('\n');
        final approved = await confirm(
          context,
          'Restore preview',
          '$summary\n\nReplace all existing records and preferences on this device? This cannot be undone. Your app lock stays unchanged.',
          'Replace data',
        );
        if (approved && mounted) {
          await ctrl.change((w) => w.replace(data), true);
          if (mounted) {
            toast(context, 'Backup restored.');
            context.go('/');
          }
        }
      } else {
        final categories = ref.read(ledgerProvider).categories;
        final existing = await repo.queries.history(filter());
        final plan = await Isolate.run(
          () => parseCsv(utf8.decode(bytes), categories, existing),
        );
        if (!mounted) return;
        var duplicates = false;
        final allow = await sheet<bool>(
          context,
          'Import preview',
          (ctx) => StatefulBuilder(
            builder: (c, set) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${plan.valid.length} new · ${plan.duplicates.length} duplicates · ${plan.errors.length} invalid',
                ),
                for (final r in [...plan.valid, ...plan.duplicates].take(5))
                  line(r.title, money(r.amount)),
                if (plan.errors.isNotEmpty)
                  SizedBox(
                    height: 144,
                    child: ListView.builder(
                      itemCount: plan.errors.length,
                      itemBuilder: (_, i) => Text(plan.errors[i]),
                    ),
                  ),
                if (plan.duplicates.isNotEmpty)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Include duplicates'),
                    value: duplicates,
                    onChanged: (v) => set(() => duplicates = v),
                  ),
                gap,
                action(
                  'Import expenses',
                  plan.valid.isEmpty && !duplicates
                      ? null
                      : () => c.pop(duplicates),
                ),
              ],
            ),
          ),
        );
        if (allow == null || !mounted) return;
        final rows = [...plan.valid, if (allow) ...plan.duplicates];
        await ctrl.change((w) => w.insertExpenses(rows));
        result =
            'Imported ${rows.length} · Skipped ${plan.count - rows.length}';
      }
    } catch (e) {
      result = e is InputError
          ? e.message
          : 'Unable to process file. Check its format and storage access.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final backup = widget.backup;
    return screen(backup ? 'Backup & restore' : 'Import & export', [
      Panel([
        Center(
          child: BadgeIcon(
            null,
            icon: backup
                ? Icons.enhanced_encryption_outlined
                : Icons.table_view_outlined,
            size: 72,
          ),
        ),
        gap,
        Text(
          backup ? 'Offline JSON backup' : 'Expenses in CSV',
          style: context.fonts.titleLarge,
        ),
        small,
        Text(
          backup
              ? 'Includes your records, reminders, activity and preferences. Security credentials are excluded.'
              : 'Use active category names and dates in YYYY-MM-DD format. Amounts are in rupees, without commas.',
        ),
        gap,
        const Text(warning),
        if (!backup) ...[
          gap,
          SelectableText(csvHeader.join(',')),
          small,
          Text(payments.join(' · ')),
        ],
      ]),
      if (busy) const LinearProgressIndicator(),
      if (result != null) Semantics(liveRegion: true, child: Text(result!)),
      action(
        backup ? 'Create Backup' : 'Export Expenses',
        busy ? null : () => run(false),
      ),
      action(
        backup ? 'Restore Backup' : 'Import CSV',
        busy ? null : () => run(true),
        secondary: true,
      ),
    ]);
  }
}
