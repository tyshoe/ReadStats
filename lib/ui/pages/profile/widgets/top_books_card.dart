import 'package:flutter/material.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/ui/pages/profile/widgets/top_books_grid.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';

/// The reader's top books on Profile: this year's or all time's, laid out
/// as they chose. Tapping the covers or Rank opens the list to rank; the
/// sliders open the layout.
class TopBooksCard extends StatefulWidget {
  final List<Map<String, dynamic>> books;
  final Color accent;

  /// Opens the ranking page on a list, by its [TopBooksStore] key.
  final ValueChanged<String> onOpen;
  /// Opens the layout for the list on show, by its key.
  final ValueChanged<String> onLayout;

  const TopBooksCard({
    super.key,
    required this.books,
    required this.accent,
    required this.onOpen,
    required this.onLayout,
  });

  @override
  State<TopBooksCard> createState() => _TopBooksCardState();
}

class _TopBooksCardState extends State<TopBooksCard> {
  final _store = TopBooksStore.instance;
  final _year = TopBooksStore.yearKey(DateTime.now().year);

  /// This year's list, unless it's empty and all time's isn't.
  late String _key = _store.listFor(_year).isEmpty &&
          _store.listFor(TopBooksStore.allTime).isNotEmpty
      ? TopBooksStore.allTime
      : _year;

  /// The list's books, best first, leaving out any since deleted.
  List<Map<String, dynamic>> _ranked(List<int> ids) {
    final byId = {for (final b in widget.books) b['id'] as int: b};
    return [for (final id in ids) ?byId[id]];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return ValueListenableBuilder<Map<String, List<int>>>(
      valueListenable: _store.lists,
      builder: (context, lists, _) => ValueListenableBuilder(
        valueListenable: _store.layouts,
        builder: (context, _, _) {
          final layout = _store.layoutFor(_key);
          final ranked = _ranked(lists[_key] ?? const []);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        'Top books',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.tune, size: 20),
                      tooltip: 'Layout',
                      color: muted,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => widget.onLayout(_key),
                    ),
                    Semantics(
                      container: true,
                      button: true,
                      child: GestureDetector(
                        onTap: () => widget.onOpen(_key),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(
                            'Rank',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.accentText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _chip(theme, _year, _year),
                    const SizedBox(width: 6),
                    _chip(theme, 'All time', TopBooksStore.allTime),
                    const Spacer(),
                    Text(
                      'Top ${layout.places}',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Semantics(
                    container: true,
                    button: true,
                    // The covers in it are read one by one.
                    label: ranked.isEmpty ? null : 'Rank your top books',
                    child: InkWell(
                      onTap: () => widget.onOpen(_key),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TopBooksGrid(
                              books: ranked,
                              layout: layout,
                              accent: widget.accent,
                            ),
                            if (ranked.isEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                _key == TopBooksStore.allTime
                                    ? 'Rank your favorite books of all time'
                                    : 'Rank your favorite books of $_key',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: muted),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// The app's chip, as the Library's shelves draw it.
  Widget _chip(ThemeData theme, String label, String key) {
    final selected = _key == key;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _key = key),
      showCheckmark: false,
      labelStyle: theme.textTheme.bodySmall,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      selectedColor: theme.colorScheme.primaryContainer,
      elevation: 0,
      pressElevation: 0,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}
