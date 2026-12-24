import 'package:flutter/material.dart';
import 'package:read_stats/data/models/top_books_layout.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';

/// How the Top books card is laid out for [listKey]'s kind of list — the
/// years share one layout, all time has its own: Featured (the top five as a
/// block, by count) or Grid (width × height), and the titles list. Each change applies at once, so the card shows it above the sheet.
Future<void> showTopBooksLayoutSheet({
  required BuildContext context,
  required Color accent,
  required String listKey,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Light, so the card above stays readable as it changes.
    barrierColor: Colors.black.withValues(alpha: 0.25),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _LayoutSheet(accent: accent, listKey: listKey),
  );
}

class _LayoutSheet extends StatelessWidget {
  final Color accent;
  final String listKey;

  const _LayoutSheet({required this.accent, required this.listKey});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final store = TopBooksStore.instance;
    final allTime = listKey == TopBooksStore.allTime;
    return ValueListenableBuilder(
      valueListenable: store.layouts,
      builder: (context, _, _) {
        final layout = store.layoutFor(listKey);
        void set(TopBooksLayout next) => store.setLayout(listKey, next);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.onSurfaceVariant.withAlpha(80),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          container: true,
                          header: true,
                          child: Text(
                            'Top books layout',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        Text(
                          allTime ? 'All time' : 'Every year',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.accentFill),
                    child: const Text('Done'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.view_quilt),
                      label: Text('Featured'),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.grid_view),
                      label: Text('Grid'),
                    ),
                  ],
                  selected: {layout.highlightTop3},
                  onSelectionChanged: (s) =>
                      set(layout.copyWith(highlightTop3: s.first)),
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurfaceVariant,
                    selectedBackgroundColor: colors.primaryContainer,
                    selectedForegroundColor: colors.onPrimaryContainer,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: theme.textTheme.bodyMedium,
                  ),
                ),
              ),
              if (layout.highlightTop3) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final n in TopBooksLayout.counts)
                      _chip(
                        theme,
                        'Top $n',
                        selected: layout.count == n,
                        onTap: () => set(layout.copyWith(count: n)),
                      ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    _stepper(
                      context,
                      'Width',
                      layout.columns,
                      less: layout.columns > TopBooksLayout.minColumns
                          ? () => set(layout.copyWith(columns: layout.columns - 1))
                          : null,
                      more: layout.columns < TopBooksLayout.maxColumns
                          ? () => set(layout.copyWith(columns: layout.columns + 1))
                          : null,
                    ),
                    const SizedBox(width: 8),
                    _stepper(
                      context,
                      'Height',
                      layout.rows,
                      less: layout.rows > 1
                          ? () => set(layout.copyWith(rows: layout.rows - 1))
                          : null,
                      more: layout.rows < TopBooksLayout.maxRows
                          ? () => set(layout.copyWith(rows: layout.rows + 1))
                          : null,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Material(
                color: colors.surfaceContainerHighest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: _switch(
                  'Show titles',
                  'A numbered list under the covers',
                  layout.showTitles,
                  (on) => set(layout.copyWith(showTitles: on)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(
    ThemeData theme,
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) => FilterChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
    showCheckmark: false,
    labelStyle: theme.textTheme.bodySmall,
    backgroundColor: theme.colorScheme.surfaceContainerHighest,
    selectedColor: theme.colorScheme.primaryContainer,
    elevation: 0,
    pressElevation: 0,
    side: BorderSide.none,
    shape: const StadiumBorder(),
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  /// A number with − and + either side, on the filled grey.
  Widget _stepper(
    BuildContext context,
    String label,
    int value, {
    required VoidCallback? less,
    required VoidCallback? more,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            IconButton(
              icon: const Icon(Icons.remove, size: 18),
              tooltip: 'Less',
              visualDensity: VisualDensity.compact,
              onPressed: less,
            ),
            SizedBox(
              width: 18,
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add, size: 18),
              tooltip: 'More',
              visualDensity: VisualDensity.compact,
              onPressed: more,
            ),
          ],
        ),
      ),
    );
  }

  Widget _switch(
    String title,
    String? subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) => SwitchListTile(
    value: value,
    onChanged: onChanged,
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    contentPadding: const EdgeInsets.only(left: 14, right: 8),
  );
}
