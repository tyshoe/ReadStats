import 'package:flutter/material.dart';
import 'package:read_stats/data/models/series_order.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// A sort of the Series page's list for a look, which "Up next" and the
/// strip don't follow and isn't kept.
enum SeriesListSort {
  rating('Highest rated'),
  newest('Newest first');

  final String label;
  const SeriesListSort(this.label);
}

/// The Books heading's sort menu. The two reading orders come first and are
/// kept for the series; the list sorts below them are only for a look, and
/// aren't offered while editing, where the drag needs a reading order.
class SeriesSortButton extends StatelessWidget {
  final SeriesOrder order;
  final SeriesListSort? listSort;
  final bool editing;
  final ValueChanged<SeriesOrder> onOrder;
  final ValueChanged<SeriesListSort> onListSort;

  const SeriesSortButton({
    super.key,
    required this.order,
    required this.listSort,
    required this.editing,
    required this.onOrder,
    required this.onListSort,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return TapArea(
      child: PopupMenuButton<Object>(
        tooltip: 'Sort books',
        position: PopupMenuPosition.under,
        onSelected: (v) => switch (v) {
          SeriesOrder o => onOrder(o),
          SeriesListSort s => onListSort(s),
          _ => null,
        },
        itemBuilder: (_) => [
          for (final o in SeriesOrder.values)
            CheckedPopupMenuItem(
              value: o,
              checked: listSort == null && order == o,
              child: Text(o.label),
            ),
          if (!editing) ...[
            const PopupMenuDivider(),
            for (final s in SeriesListSort.values)
              CheckedPopupMenuItem(
                value: s,
                checked: listSort == s,
                child: Text(s.label),
              ),
          ],
        ],
        child: Semantics(
          // A popup menu around its own label says no role.
          button: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sort, size: 18, color: cs.accentText),
                const SizedBox(width: 6),
                Text(listSort?.label ?? order.label,
                    style: theme.textTheme.labelLarge?.copyWith(color: cs.accentText)),
                Icon(Icons.arrow_drop_down, size: 20, color: cs.accentText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Offered when a series' numbers follow the story rather than when the
/// books came out — a prequel written later numbered #0. Fixing renumbers by
/// release year and keeps the old order as the timeline; keeping makes the
/// timeline the numbers as they are, which stops the offer.
class SeriesReleaseFixCard extends StatelessWidget {
  final VoidCallback onFix;
  final VoidCallback onKeep;

  const SeriesReleaseFixCard({
    super.key,
    required this.onFix,
    required this.onKeep,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: cs.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.timeline, size: 20, color: cs.onSecondaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Numbered in story order?',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: cs.onSecondaryContainer)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'These numbers don\'t match when the books came out. Number them '
            'by release date, and keep this order as the timeline?',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: cs.onSecondaryContainer),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: onKeep, child: const Text('Keep as is')),
              const SizedBox(width: 4),
              FilledButton(
                  onPressed: onFix, child: const Text('Number by release')),
            ],
          ),
        ],
      ),
    );
  }
}
