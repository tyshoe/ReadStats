import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/series_order.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/domain/series_progress.dart';
import 'package:read_stats/ui/pages/series/series_page.dart';
import 'package:read_stats/ui/pages/series/widgets/series_detect_sheet.dart';
import 'package:read_stats/ui/pages/series/widgets/series_row.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';

/// Every series in the library, in one place: the ones being read, the ones
/// not started, and the ones finished. Opened from the Library's top bar;
/// a series opens its own page, and a book there opens on top of it.
///
/// Also home to "Find series in titles". The Library's Group series and
/// "In a series" filter stay where they are, for browsing books.
class SeriesListPage extends StatefulWidget {
  final SettingsViewModel settingsViewModel;

  /// Opens a book tapped on a series' page, on top of it.
  final void Function(BuildContext context, Map<String, dynamic> book)
  onOpenBook;

  const SeriesListPage({
    super.key,
    required this.settingsViewModel,
    required this.onOpenBook,
  });

  @override
  State<SeriesListPage> createState() => _SeriesListPageState();
}

class _SeriesListPageState extends State<SeriesListPage> {
  final _books = BookRepository();
  final _series = SeriesRepository();

  /// Every book, covers resolved — for the rows and for finding series in
  /// titles. Null until loaded.
  List<Map<String, dynamic>>? _allBooks;
  List<SeriesProgress> _all = const [];

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('series_list');
    _load();
    // Placeholders and reading orders announce themselves as book changes.
    DatabaseHelper.booksChanged.addListener(_load);
  }

  @override
  void dispose() {
    DatabaseHelper.booksChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final rows = await _books.getBookRows();
    final books = [
      for (final r in rows)
        if (r['cover_path'] case final String cover when cover.isNotEmpty)
          {...r, 'cover_path': await CoverService.resolveFullPath(cover)}
        else
          r,
    ];
    final placeholders = await _series.allPlaceholders();
    final orders = await _series.readingOrders();
    final all = [
      for (final MapEntry(key: id, value: inSeries) in SeriesProgress.bySeries(
        books,
      ).entries)
        SeriesProgress.from(
          id,
          inSeries,
          placeholders: placeholders[id] ?? const [],
          order: orders[id] ?? SeriesOrder.release,
        ),
    ];
    if (!mounted) return;
    setState(() {
      _allBooks = books;
      _all = all;
    });
  }

  /// Some read, or one on the go — but not every book read.
  static bool _started(SeriesProgress p) =>
      !p.isComplete &&
      (p.read > 0 ||
          p.slots.any((s) => s.state == SeriesSlotState.reading) ||
          p.books.any((b) => b['date_started'] != null));

  /// When the reader last did anything with the series: the latest date any
  /// of its books was started, finished or added.
  static String _lastActive(SeriesProgress p) {
    var latest = '';
    for (final b in p.books) {
      for (final key in const ['date_started', 'date_finished', 'date_added']) {
        final d = b[key] as String?;
        if (d != null && d.compareTo(latest) > 0) latest = d;
      }
    }
    return latest;
  }

  static int _byName(SeriesProgress a, SeriesProgress b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  void _open(SeriesProgress p) {
    openSeriesPage(
      context: context,
      seriesId: p.seriesId,
      settingsViewModel: widget.settingsViewModel,
      onOpenBook: widget.onOpenBook,
    );
  }

  /// Offers to link books whose titles name a series, after review. The
  /// list reloads itself when the links are written.
  Future<void> _findSeriesInTitles() async {
    final books = _allBooks ?? const [];
    if (booksWithSeriesInTitle(books).isEmpty) {
      AppSnackbar.show('No series found in your book titles');
      return;
    }
    final linked = await showSeriesDetectSheet(context: context, books: books);
    if (linked == null || linked == 0 || !mounted) return;
    AppSnackbar.show(
      'Linked $linked ${linked == 1 ? 'book' : 'books'} to series',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reading = _all.where(_started).toList()
      ..sort((a, b) => _lastActive(b).compareTo(_lastActive(a)));
    final notStarted = _all.where((p) => !p.isComplete && !_started(p)).toList()
      ..sort(_byName);
    final finished = _all.where((p) => p.isComplete).toList()..sort(_byName);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Series'),
        centerTitle: false,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (_) => _findSeriesInTitles(),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'find',
                child: Text('Find series in titles'),
              ),
            ],
          ),
        ],
      ),
      body: _allBooks == null
          ? const SizedBox.shrink()
          : _all.isEmpty
          ? _empty(theme)
          : ListView(
              padding: EdgeInsets.fromLTRB(
                12,
                0,
                12,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  child: Text(
                    [
                      '${_all.length} series',
                      if (finished.isNotEmpty) '${finished.length} finished',
                    ].join(' · '),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                ..._section(theme, 'Reading', reading),
                ..._section(theme, 'Not started', notStarted),
                ..._section(theme, 'Finished', finished),
              ],
            ),
    );
  }

  List<Widget> _section(
    ThemeData theme,
    String title,
    List<SeriesProgress> series,
  ) {
    if (series.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
        child: Text(title, style: theme.textTheme.titleMedium),
      ),
      for (final p in series)
        SeriesRow(
          key: ValueKey(p.seriesId),
          progress: p,
          books: p.books,
          expanded: false,
          onOpen: () => _open(p),
          onBookTap: (_) {},
          isSelected: (_) => false,
          selectionColor: theme.colorScheme.primary,
          showStars: false,
        ),
    ];
  }

  /// No series yet: how books get into one, and the quick way if their
  /// titles already say.
  Widget _empty(ThemeData theme) {
    final muted = theme.colorScheme.onSurfaceVariant;
    final inTitles = booksWithSeriesInTitle(_allBooks!).length;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.collections_bookmark, size: 48, color: muted),
            const SizedBox(height: 12),
            Text('No series yet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Give a book a series when you add or edit it, and its series '
              'shows up here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
            if (inTitles > 0) ...[
              const SizedBox(height: 20),
              FilledButton.tonal(
                onPressed: _findSeriesInTitles,
                child: Text(
                  'Find series in $inTitles '
                  '${inTitles == 1 ? 'title' : 'titles'}',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
