import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/models/read_state.dart';
import 'package:read_stats/data/models/top_books_layout.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/ui/pages/profile/widgets/top_books_grid.dart';
import 'package:read_stats/ui/pages/profile/widgets/top_books_share_cards.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/book_picker_sheet.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Ranking the reader's top books, in the grid itself: all time, or any
/// year they finished books in. Tap an empty place to add — each pick fills
/// the next — hold a cover and drop it on another place to move it, tap one
/// to make it #1 or take it off. Ranked past what the card shows, covers
/// stay, faded.
class TopBooksPage extends StatefulWidget {
  final List<Map<String, dynamic>> books;
  /// For the accent; without it — opened from Wrapped — the theme's.
  final SettingsViewModel? settingsViewModel;

  /// The list to open on, by its [TopBooksStore] key.
  final String initialKey;

  const TopBooksPage({
    super.key,
    required this.books,
    this.settingsViewModel,
    required this.initialKey,
  });

  @override
  State<TopBooksPage> createState() => _TopBooksPageState();
}

class _TopBooksPageState extends State<TopBooksPage> {
  final _store = TopBooksStore.instance;
  late String _key = widget.initialKey;

  /// Lists changed while here, counted once each as the page closes.
  final Set<String> _changed = {};

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('top_books');
  }

  @override
  void dispose() {
    for (final key in _changed) {
      AnalyticsService.instance.topBooksRanked(
        list: key == TopBooksStore.allTime ? 'all_time' : 'year',
        count: _store.listFor(key).length,
      );
    }
    super.dispose();
  }


  /// The books a list can hold: finished in its year — any of them, for a
  /// book read in several — or for all time any finished book, dated or not,
  /// for ones read before the app. Finished as every count of finished books
  /// has it (see ReadState).
  List<Map<String, dynamic>> _eligible(String key) {
    if (key == TopBooksStore.allTime) {
      return [
        for (final b in widget.books)
          if (ReadState.isCompleted(b)) b,
      ];
    }
    final year = int.tryParse(key);
    return [
      for (final b in widget.books)
        if (year != null && ReadState.completedIn(b, year)) b,
    ];
  }

  /// All time, then every year with a finish or a list, newest first — this
  /// year always.
  List<String> get _keys {
    final years = {
      DateTime.now().year,
      for (final b in widget.books)
        ...ReadState.completedDates(b).map((d) => d.year),
      for (final key in _store.lists.value.keys) ?int.tryParse(key),
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    return [TopBooksStore.allTime, for (final y in years) '$y'];
  }

  List<Map<String, dynamic>> _ranked(List<int> ids) {
    final byId = {for (final b in widget.books) b['id'] as int: b};
    return [for (final id in ids) ?byId[id]];
  }

  /// Books in Recently Deleted keep their places, so restoring one puts it
  /// back where it ranked.
  Future<void> _save(List<Map<String, dynamic>> ranked) async {
    _changed.add(_key);
    final ids = [for (final b in ranked) b['id'] as int];
    final present = {for (final b in widget.books) b['id'] as int};
    for (final (i, id) in _store.listFor(_key).indexed) {
      if (!present.contains(id)) ids.insert(i.clamp(0, ids.length), id);
    }
    await _store.setList(_key, ids.take(TopBooksLayout.maxCount).toList());
  }

  void _move(List<Map<String, dynamic>> ranked, int from, int to) {
    final list = [...ranked];
    list.insert(to, list.removeAt(from));
    _save(list);
  }

  /// Most liked first: highest rated, a favourite above others of the same
  /// rating (unrated last, favourites first among them), then the most
  /// recently finished.
  static int _byLiking(Map<String, dynamic> a, Map<String, dynamic> b) {
    final rating = ((b['rating'] as num?) ?? -1)
        .compareTo((a['rating'] as num?) ?? -1);
    if (rating != 0) return rating;
    bool fav(Map<String, dynamic> m) =>
        m['is_favorite'] == 1 || m['is_favorite'] == true;
    if (fav(a) != fav(b)) return fav(a) ? -1 : 1;
    return ((b['date_finished'] as String?) ?? '')
        .compareTo((a['date_finished'] as String?) ?? '');
  }

  /// Picks fill the next places in turn; the sheet stays open until the
  /// card's places are full, or the list is.
  Future<void> _add(List<Map<String, dynamic>> ranked) async {
    final inList = {for (final b in ranked) b['id']};
    final pool = [
      for (final b in _eligible(_key))
        if (!inList.contains(b['id'])) b,
    ]..sort(_byLiking);
    final list = [...ranked];
    final count = _store.layoutFor(_key).places;
    final fillTo = list.length < count ? count : TopBooksLayout.maxCount;
    await showBookPickerSheet(
      context: context,
      books: pool,
      title: 'Add to top books',
      emptyMessage: _key == TopBooksStore.allTime
          ? 'Every finished book is already ranked'
          : 'No more books finished in $_key',
      showRating: true,
      onSelect: (book) async {
        list.add(book);
        await _save(list);
        return list.length < fillTo;
      },
    );
  }

  /// Empties the list on show, once the reader confirms. A year's list takes
  /// Wrapped's book of the year with it, so the dialog says so.
  Future<void> _confirmReset(int count) async {
    final allTime = _key == TopBooksStore.allTime;
    final name = allTime ? 'all time' : _key;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Clear your top books of $name?'),
        content: Text(
          'This removes all $count ${count == 1 ? 'book' : 'books'} from the '
          'list. They stay in your library.'
          '${allTime ? '' : ' Your $name recap will ask you to rank '
              'the year again.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialog).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _save(const []);
  }

  /// A cover tapped: make it #1, or take it off.
  Future<void> _coverActions(List<Map<String, dynamic>> ranked, int i) async {
    final theme = Theme.of(context);
    final book = ranked[i];
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheet) => SafeArea(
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
                  color: theme.colorScheme.onSurfaceVariant.withAlpha(80),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Semantics(
                container: true,
                header: true,
                child: Text(
                  '#${i + 1} · ${book['title'] ?? ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
            if (i > 0)
              ListTile(
                leading: const Icon(Icons.emoji_events),
                title: const Text('Make #1'),
                onTap: () {
                  Navigator.pop(sheet);
                  _move(ranked, i, 0);
                },
              ),
            ListTile(
              leading: Icon(Icons.remove_circle, color: theme.colorScheme.error),
              title: const Text('Remove'),
              onTap: () {
                Navigator.pop(sheet);
                _save([...ranked]..removeAt(i));
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent =
        widget.settingsViewModel?.accentColorNotifier.value ??
        theme.colorScheme.primary;
    final muted = theme.colorScheme.onSurfaceVariant;
    return ValueListenableBuilder<Map<String, List<int>>>(
      valueListenable: _store.lists,
      builder: (context, lists, _) => ValueListenableBuilder(
        valueListenable: _store.layouts,
        builder: (context, _, _) {
          final layout = _store.layoutFor(_key);
          final ranked = _ranked(lists[_key] ?? const []);
          final full = ranked.length >= TopBooksLayout.maxCount;
          return Scaffold(
            appBar: GutteredAppBar(
              child: AppBar(
              title: const Text('Top books'),
              centerTitle: false,
              actions: [
                if (ranked.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.restart_alt),
                    tooltip: 'Clear list',
                    onPressed: () => _confirmReset(ranked.length),
                  ),
                // Top right, as on Monthly Recap: where the app shares a
                // page from.
                if (ranked.isNotEmpty)
                  IconButton(
                    icon: const Icon(FluentIcons.share_16_filled),
                    tooltip: 'Share',
                    onPressed: () => openTopBooksShare(
                      context,
                      listKey: _key,
                      books: ranked,
                      layout: layout,
                      accent: accent,
                    ),
                  ),
              ],
            ),
            ),
            body: PageFrame(
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: chipStripHeight(context),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final key in _keys)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _chip(theme, key),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          ranked.isEmpty
                              ? 'Tap + to add your favorites, best first.'
                              : 'Hold a cover and drop it on another place '
                                  'to move it · tap one for more',
                          style:
                              theme.textTheme.bodySmall?.copyWith(color: muted),
                        ),
                        const SizedBox(height: 12),
                        TopBooksGrid(
                          books: ranked,
                          layout: layout,
                          accent: accent,
                          slots: ranked.length > layout.places
                              ? ranked.length
                              : layout.places,
                          fadeFrom: layout.places,
                          onEmptyTap: () => _add(ranked),
                          onCoverTap: (i) => _coverActions(ranked, i),
                          onMove: (from, to) => _move(ranked, from, to),
                        ),
                      ],
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton.icon(
                      onPressed: full ? null : () => _add(ranked),
                      icon: const Icon(Icons.add),
                      label: Text(full
                          ? 'List full · ${TopBooksLayout.maxCount} books'
                          : 'Add books'),
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.accentFill,
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          );
        },
      ),
    );
  }

  Widget _chip(ThemeData theme, String key) {
    final selected = _key == key;
    return FilterChip(
      label: Text(key == TopBooksStore.allTime ? 'All time' : key),
      selected: selected,
      onSelected: (_) => setState(() => _key = key),
      showCheckmark: false,
      labelStyle: theme.textTheme.bodySmall,
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      selectedColor: theme.colorScheme.primaryContainer,
      elevation: 0,
      pressElevation: 0,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    );
  }
}
