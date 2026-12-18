import '../../core/ui.dart';

class Categories extends ConsumerStatefulWidget {
  const Categories({super.key});
  @override
  ConsumerState<Categories> createState() => _CategoriesState();
}

class _CategoriesState extends ConsumerState<Categories> {
  String tab = 'Active', search = '';
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    final items = s.categories
        .where(
          (r) =>
              r.yes('is_archived') == (tab == 'Archived') &&
              r.str('name').toLowerCase().contains(search),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categories'),
        actions: [
          IconButton(
            tooltip: 'Add Category',
            onPressed: () => context.push('/category/new'),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ReorderableListView.builder(
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  onChanged: (v) => setState(() => search = v.toLowerCase()),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search categories',
                  ),
                ),
                small,
                choices(
                  ['Active', 'Archived'],
                  tab,
                  (v) => setState(() => tab = v),
                ),
                small,
                const Text(
                  'Archive a category to hide it from new entries. Past expenses will keep their category.',
                ),
                gap,
                if (items.isEmpty) const Empty('No categories here.'),
              ],
            ),
            buildDefaultDragHandles: false,
            itemCount: items.length,
            onReorderItem: (from, to) {
              items.insert(to, items.removeAt(from));
              attempt(
                context,
                () => ref
                    .read(ledgerProvider.notifier)
                    .change(
                      (w) => w.reorder([
                        ...items,
                        ...s.categories.where((r) => !items.contains(r)),
                      ]),
                    ),
              );
            },
            itemBuilder: (context, i) {
              final r = items[i];
              final archived = r.yes('is_archived');
              return Padding(
                key: ValueKey(r.id),
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel([
                  Row(
                    children: [
                      if (!archived && search.isEmpty)
                        ReorderableDragStartListener(
                          index: i,
                          child: const SizedBox.square(
                            dimension: 48,
                            child: Icon(
                              Icons.drag_indicator,
                              semanticLabel: 'Drag to reorder',
                            ),
                          ),
                        ),
                      BadgeIcon(r),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          r.str('name'),
                          style: context.fonts.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => context.push('/category/${r.id}'),
                      ),
                      IconButton(
                        tooltip: archived ? 'Restore' : 'Archive',
                        icon: Icon(
                          archived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                        ),
                        onPressed: () => attempt(
                          context,
                          () => ref
                              .read(ledgerProvider.notifier)
                              .change(
                                (w) => w.toggle(
                                  'categories',
                                  r.id,
                                  'is_archived',
                                  !archived,
                                ),
                              ),
                        ),
                      ),
                    ],
                  ),
                ], padding: 8),
              );
            },
          ),
        ),
      ),
    );
  }
}

class CategoryForm extends ConsumerStatefulWidget {
  final RowData? row;
  const CategoryForm({this.row, super.key});
  @override
  ConsumerState<CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends ConsumerState<CategoryForm> {
  late final name = TextEditingController(text: widget.row?.str('name'));
  late String icon = widget.row?.str('icon_key') ?? 'pets',
      color = widget.row?.str('color_hex') ?? seeds.first.$3;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = {'name': name.text.trim(), 'icon_key': icon, 'color_hex': color};
    return screen(widget.row == null ? 'Add Category' : 'Edit Category', [
      Panel([
        Center(child: BadgeIcon(r, size: 72)),
        gap,
        Text(
          name.text.isEmpty ? 'Live Preview' : name.text,
          style: context.fonts.titleLarge,
          textAlign: TextAlign.center,
        ),
      ], hero: true),
      field(name, 'Category name', changed: (_) => setState(() {})),
      Panel([
        Text('Choose icon', style: context.fonts.titleMedium),
        small,
        Wrap(
          children: [
            for (final e in icons.entries)
              IconButton(
                isSelected: e.key == icon,
                tooltip: e.key,
                icon: Icon(e.value),
                style: e.key == icon
                    ? IconButton.styleFrom(
                        backgroundColor: context.colors.primaryContainer,
                      )
                    : null,
                onPressed: () => setState(() => icon = e.key),
              ),
          ],
        ),
      ]),
      Panel([
        Text('Choose color', style: context.fonts.titleMedium),
        small,
        Wrap(
          children: [
            for (final (key, _, hex) in seeds)
              IconButton(
                tooltip: '$key colour',
                onPressed: () => setState(() => color = hex),
                icon: CircleAvatar(
                  backgroundColor: Color(int.parse('ff$hex', radix: 16)),
                  radius: 16,
                  child: color == hex
                      ? const Icon(Icons.check, color: Colors.white, size: 20)
                      : null,
                ),
              ),
          ],
        ),
      ]),
      action(
        'Save Category',
        busy
            ? null
            : () async {
                setState(() => busy = true);
                final ok = await attempt(context, () async {
                  require(
                    name.text.trim().isNotEmpty,
                    'Enter a category name.',
                  );
                  final count = ref.read(ledgerProvider).categories.length;
                  await ref
                      .read(ledgerProvider.notifier)
                      .change(
                        (w) => w.save('categories', {
                          ...r,
                          if (widget.row == null) 'sort_order': count,
                          if (widget.row != null)
                            'is_archived': widget.row!['is_archived'],
                        }, id: widget.row?.id),
                      );
                });
                if (!context.mounted) return;
                setState(() => busy = false);
                if (ok) context.pop();
              },
      ),
    ]);
  }
}
