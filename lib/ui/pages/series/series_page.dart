import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/series_order.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/planner_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/utils/series_title.dart';
import 'package:read_stats/domain/series_progress.dart';
import 'package:read_stats/ui/pages/series/widgets/inline_edit_fields.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/series/widgets/series_add_panel.dart';
import 'package:read_stats/ui/pages/series/widgets/series_order_controls.dart';
import 'package:read_stats/ui/pages/series/widgets/series_overview.dart';
import 'package:read_stats/ui/pages/series/widgets/series_strip.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/book_picker_sheet.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Opens a series' page. Returns the book the reader tapped (cover path
/// resolved, ready for the detail sheet), or null if they went back.
///
/// [currentBookId] marks the book it was opened from, if any. With
/// [onOpenBook], a tapped book opens on top of the series instead of being
/// returned, so it arrives in one transition and back leads to the series.
Future<Map<String, dynamic>?> openSeriesPage({
  required BuildContext context,
  required int seriesId,
  required SettingsViewModel settingsViewModel,
  int? currentBookId,
  void Function(BuildContext context, Map<String, dynamic> book)? onOpenBook,
}) {
  return Navigator.of(context).push<Map<String, dynamic>>(
    MaterialPageRoute(
      settings: FullWidthPage.settings,
      builder: (_) => SeriesPage(
        seriesId: seriesId,
        currentBookId: currentBookId,
        settingsViewModel: settingsViewModel,
        onOpenBook: onOpenBook,
      ),
    ),
  );
}

/// Everything about one series: how far along the reader is, what's next,
/// and every book in order — including the numbers they don't have yet,
/// which they can hold with a placeholder until the book exists.
///
/// Edits happen in place: Edit turns the numbers (and placeholder titles)
/// into fields, and the add panel sits at the end of the list.
class SeriesPage extends StatefulWidget {
  final int seriesId;
  final int? currentBookId;
  final SettingsViewModel settingsViewModel;

  /// Opens a tapped book on top of this page. Without it, the page closes
  /// and hands the book back.
  final void Function(BuildContext context, Map<String, dynamic> book)?
      onOpenBook;

  const SeriesPage({
    super.key,
    required this.seriesId,
    required this.settingsViewModel,
    this.currentBookId,
    this.onOpenBook,
  });

  @override
  State<SeriesPage> createState() => _SeriesPageState();
}

class _SeriesPageState extends State<SeriesPage> {
  final _repo = SeriesRepository();
  final _planner = PlannerRepository();
  SeriesProgress? _progress;
  bool _nextInPlanner = false;
  bool _editing = false;

  /// The order this series is read in, kept for it.
  SeriesOrder _order = SeriesOrder.release;

  /// A sort of the list for a look only, or null for [_order].
  SeriesListSort? _listSort;

  /// Edit mode's list: every numbered book and placeholder, in order, as the
  /// drag shows it.
  List<_EditItem> _editOrder = const [];

  // The add panel.
  bool _adding = false;
  final _addNumber = TextEditingController();
  final _addTitle = TextEditingController();
  final _addKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('series');
    _load();
    // Changes made elsewhere — years arriving from the background lookup,
    // say — show without leaving the page.
    DatabaseHelper.booksChanged.addListener(_load);
  }

  @override
  void dispose() {
    DatabaseHelper.booksChanged.removeListener(_load);
    _addNumber.dispose();
    _addTitle.dispose();
    super.dispose();
  }

  static Future<Map<String, dynamic>> _withCover(
      Map<String, dynamic> row) async {
    final book = Map<String, dynamic>.from(row);
    final cover = book['cover_path'] as String?;
    if (cover != null && cover.isNotEmpty) {
      book['cover_path'] = await CoverService.resolveFullPath(cover);
    }
    return book;
  }

  Future<void> _load() async {
    final rows = await _repo.booksIn(widget.seriesId);
    final books = [for (final r in rows) await _withCover(r)];
    var placeholders = await _repo.placeholdersIn(widget.seriesId);

    // A book that arrived at a held number takes its place for good.
    final owned = {
      for (final b in books)
        if (b['series_position'] != null)
          (b['series_position'] as num).toDouble(),
    };
    final filled = [
      for (final p in placeholders)
        if (owned.contains((p['position'] as num).toDouble())) p['id'] as int,
    ];
    if (filled.isNotEmpty) {
      await _repo.deletePlaceholders(filled);
      placeholders = await _repo.placeholdersIn(widget.seriesId);
    }

    final order = await _repo.readingOrder(widget.seriesId);
    final progress = SeriesProgress.from(widget.seriesId, books,
        placeholders: placeholders, order: order);
    final next = progress.nextUp?.book;
    final inPlanner = next != null &&
        await _planner.isInPlanner(next['id'] as int);
    if (!mounted) return;
    setState(() {
      _progress = progress;
      _order = order;
      _nextInPlanner = inPlanner;
      _editOrder = _editItems(progress);
    });
  }

  Future<void> _setOrder(SeriesOrder order) async {
    AnalyticsService.instance.seriesSorted(order.name);
    setState(() {
      _listSort = null;
      _order = order;
    });
    if (order != _progress!.order) {
      await _repo.setReadingOrder(widget.seriesId, order);
      await _load();
    }
  }

  void _setListSort(SeriesListSort sort) {
    AnalyticsService.instance.seriesSorted(sort.name);
    setState(() => _listSort = sort);
  }

  /// The books the list shows under a [SeriesListSort]: only those the reader
  /// has, best or newest first, the ones without a rating or year last.
  List<Map<String, dynamic>> _listSorted(SeriesProgress p) {
    num? key(Map<String, dynamic> b) => switch (_listSort!) {
          SeriesListSort.rating => b['rating'] as num?,
          SeriesListSort.newest => b['first_published'] as num?,
        };
    return [...p.books]..sort((a, b) {
        final ka = key(a), kb = key(b);
        if (ka == null || kb == null) {
          return ka == null ? (kb == null ? 0 : 1) : -1;
        }
        return kb.compareTo(ka);
      });
  }

  Future<void> _fixReleaseOrder(SeriesRenumber fix) async {
    AnalyticsService.instance.seriesRenumbered('fixed');
    await _repo.renumber(books: fix.books, placeholders: fix.placeholders);
    // Read on in the order the list was already in, so nothing moves — only
    // the numbers change.
    await _repo.setReadingOrder(widget.seriesId, SeriesOrder.timeline);
    AppSnackbar.show('Numbered by release date. Release order is in the '
        'sort menu.');
    _load();
  }

  /// The numbers stand as the timeline, which ends the offer to fix them.
  Future<void> _keepNumbers(SeriesProgress p) async {
    AnalyticsService.instance.seriesRenumbered('kept');
    await _repo.setTimeline(
      books: {
        for (final s in p.slots)
          for (final b in s.books) b['id'] as int: s.position,
      },
      placeholders: {
        for (final s in p.slots)
          if (s.isPlanned) s.placeholder!['id'] as int: s.position,
      },
    );
    _load();
  }

  static List<_EditItem> _editItems(SeriesProgress p) => [
        for (final s in p.slots)
          if (s.isPlanned)
            _EditItem(s.position, placeholder: s.placeholder)
          else
            for (final b in s.books) _EditItem(s.position, book: b),
      ];

  /// A drag: the numbers stay where they are and the books move between
  /// them, so gaps and in-between numbers (#1.5) survive a reorder.
  ///
  /// In timeline order the numbers stay with their books instead, and the
  /// drag sets each one's place in the story.
  Future<void> _onReorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    if (newIndex == oldIndex) return;
    final numbers = [for (final i in _editOrder) i.position];
    final items = [..._editOrder];
    items.insert(newIndex, items.removeAt(oldIndex));

    if (_order == SeriesOrder.timeline) {
      setState(() => _editOrder = items);
      await _repo.setTimeline(
        books: {
          for (final (i, item) in items.indexed)
            if (item.book != null) item.book!['id'] as int: i + 1.0,
        },
        placeholders: {
          for (final (i, item) in items.indexed)
            if (item.placeholder != null)
              item.placeholder!['id'] as int: i + 1.0,
        },
      );
      _load();
      return;
    }

    final placed = [
      for (var i = 0; i < items.length; i++) items[i].at(numbers[i]),
    ];
    setState(() => _editOrder = placed);

    final books = <Map<String, dynamic>>[];
    final held = <int, double>{};
    for (var i = 0; i < placed.length; i++) {
      final item = placed[i];
      if (item.position == item.originalPosition) continue; // Didn't move.
      if (item.book != null) {
        books.add({
          'id': item.book!['id'],
          'series_id': widget.seriesId,
          'series_position': item.position,
        });
      } else {
        held[item.placeholder!['id'] as int] = item.position;
      }
    }
    if (books.isNotEmpty) await _repo.link(books);
    await _repo.repositionPlaceholders(held);
    _load();
  }

  bool _owns(double number) => _progress!.slots
      .any((s) => s.position == number && !s.isMissing);

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _findOnline(double position, {String? title}) async {
    final p = _progress!;
    await addMissingSeriesBook(
      context: context,
      settingsViewModel: widget.settingsViewModel,
      seriesName: p.name,
      position: position,
      author: p.author,
      title: title,
    );
    // Back from adding — show the book if it landed here.
    if (mounted) _load();
  }

  Future<void> _addToPlanner(Map<String, dynamic> book) async {
    await _planner.addBookById(book['id'] as int);
    AppSnackbar.show('${book['title']} added to your planner');
    if (mounted) setState(() => _nextInPlanner = true);
  }

  void _openBook(Map<String, dynamic> book) {
    if (book['id'] == widget.currentBookId) {
      Navigator.pop(context);
      return;
    }
    final open = widget.onOpenBook;
    if (open != null) {
      open(context, book);
    } else {
      Navigator.pop(context, book);
    }
  }

  /// Opens the add panel at [number], scrolled into view.
  void _openAdd({double? number, String? title}) {
    setState(() {
      _adding = true;
      _addNumber.text =
          SeriesProgress.formatNumber(number ?? _progress!.nextFreeNumber);
      _addTitle.text = title ?? '';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _addKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            duration: motionDuration(context, const Duration(milliseconds: 250)), alignment: 0.3);
      }
    });
  }

  void _closeAdd() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _adding = false);
  }

  /// The panel's number, or null (with a message) if it isn't one.
  double? _panelNumber() {
    final n = double.tryParse(_addNumber.text.trim());
    if (n == null || n <= 0) {
      AppSnackbar.show('Enter the book\'s number in the series', isError: true);
      return null;
    }
    return n;
  }

  Future<void> _addBySearch() async {
    final n = _panelNumber();
    if (n == null) return;
    final title = _addTitle.text.trim();
    _closeAdd();
    await _findOnline(n, title: title.isEmpty ? null : title);
  }

  Future<void> _addFromLibrary() async {
    final n = _panelNumber();
    if (n == null) return;
    final p = _progress!;
    final rows = await BookRepository().getBookRows();
    final candidates = [
      for (final r in rows)
        if (r['series_id'] != widget.seriesId) await _withCover(r),
    ]..sort((a, b) => (a['title'] as String? ?? '')
        .toLowerCase()
        .compareTo((b['title'] as String? ?? '').toLowerCase()));
    if (!mounted) return;

    final picked = await showBookPickerSheet(
      context: context,
      books: candidates,
      title: 'Add as ${SeriesProgress.label(n)}',
      emptyMessage: 'Every book in your library is already in this series',
    );
    if (picked == null || !mounted) return;

    // A Goodreads-style title naming this same series — "The Sign of the Four
    // (Sherlock Holmes #2)" — comes off the title, as "Find series in titles"
    // does.
    final parsed = SeriesTitle.parse(picked['title'] as String? ?? '');
    final named = parsed != null &&
        parsed.series.toLowerCase() == p.name.toLowerCase();

    await _repo.link([
      {
        'id': picked['id'],
        if (named) 'title': parsed.title,
        'series_id': widget.seriesId,
        'series_position': n,
        // Any place it had was in another series' story.
        'series_timeline': null,
      },
    ]);
    AppSnackbar.show('${named ? parsed.title : picked['title']} added as '
        '${SeriesProgress.label(n)}');
    _closeAdd();
    _load();
  }

  Future<void> _addPlaceholder() async {
    final n = _panelNumber();
    if (n == null) return;
    if (_owns(n)) {
      AppSnackbar.show(
          '${SeriesProgress.label(n)} is already in your library',
          isError: true);
      return;
    }
    await _repo.savePlaceholder(widget.seriesId, n, _addTitle.text);
    _closeAdd();
    _load();
  }

  // Edit mode.

  Future<void> _renumberBook(Map<String, dynamic> book, double? n) async {
    await _repo.link([
      {'id': book['id'], 'series_id': widget.seriesId, 'series_position': n},
    ]);
    _load();
  }

  Future<void> _removeBook(Map<String, dynamic> book) async {
    await _repo.link([
      {'id': book['id'], 'series_id': null, 'series_position': null},
    ]);
    AppSnackbar.show('${book['title']} removed from the series');
    _load();
  }

  Future<void> _editPlaceholder(
      Map<String, dynamic> ph, double? n, String? title) async {
    final number = n ?? (ph['position'] as num).toDouble();
    if (_owns(number) && number != (ph['position'] as num).toDouble()) {
      AppSnackbar.show(
          '${SeriesProgress.label(number)} is already in your library',
          isError: true);
      setState(() {}); // Puts the old number back in the field.
      return;
    }
    await _repo.updatePlaceholder(ph['id'] as int, widget.seriesId, number,
        title ?? ph['title'] as String?);
    _load();
  }

  Future<void> _removePlaceholder(Map<String, dynamic> ph) async {
    await _repo.deletePlaceholders([ph['id'] as int]);
    _load();
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _progress;
    final fix = _editing ? null : p?.releaseFix;
    final listSorted =
        p == null || _editing || _listSort == null ? null : _listSorted(p);

    // What the series is and how far along: above its books on a phone,
    // beside them on a tablet.
    final overview = p == null
          ? const <Widget>[]
        : <Widget> [
                    const SizedBox(height: 12),
                    SeriesHeader(progress: p),
                    const SizedBox(height: 24),
                    SeriesProgressSection(
                      progress: p,
                      highlight: widget.currentBookId == null
                          ? null
                          : p.books
                              .where((b) => b['id'] == widget.currentBookId)
                              .map((b) =>
                                  (b['series_position'] as num?)?.toDouble())
                              .firstOrNull,
                      onSlotTap: (s) => s.isMissing
                          ? _openAdd(number: s.position, title: s.plannedTitle)
                          : _openBook(s.book!),
                    ),
                    if (!_editing && !p.isComplete && p.nextUp != null) ...[
                      const SizedBox(height: 16),
                      SeriesUpNextCard(
                        next: p.nextUp!,
                        inPlanner: _nextInPlanner,
                        onAdd: () => _openAdd(
                            number: p.nextUp!.position,
                            title: p.nextUp!.plannedTitle),
                        onFind: () => _findOnline(p.nextUp!.position,
                            title: p.nextUp!.plannedTitle),
                        onOpenBook: _openBook,
                        onPlan: _addToPlanner,
                      ),
                    ],
                    if (!_editing) ...[
                      const SizedBox(height: 12),
                      SeriesStatsRow(progress: p),
                    ],
                    if (fix != null) ...[
                      const SizedBox(height: 16),
                      SeriesReleaseFixCard(
                        onFix: () => _fixReleaseOrder(fix),
                        onKeep: () => _keepNumbers(p),
                      ),
                    ],
          ];
    final books = p == null
        ? const <Widget>[]
        : <Widget>[
            if (_editing)
                    _padded(SliverReorderableList(
                      itemCount: _editOrder.length,
                      onReorder: _onReorder,
                      proxyDecorator: (child, _, _) => Material(
                        elevation: 6,
                        color: theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(12),
                        child: child,
                      ),
                      itemBuilder: (_, i) {
                        final item = _editOrder[i];
                        return item.book != null
                            ? _bookRow(theme, item.book!, item.position,
                                dragIndex: i)
                            : _plannedRow(theme, item.position,
                                item.placeholder!, dragIndex: i);
                      },
                    ))
                  else if (listSorted != null)
                    _padded(SliverList.list(children: [
                      for (final b in listSorted)
                        _bookRow(theme, b,
                            (b['series_position'] as num?)?.toDouble()),
                    ]))
                  else
                    _padded(SliverList.list(children: [
                      for (final s in p.slots)
                        if (s.isPlanned)
                          _plannedRow(theme, s.position, s.placeholder!)
                        else if (s.isMissing)
                          _gapRow(theme, s)
                        else
                          for (final b in s.books)
                            _bookRow(theme, b, s.position),
                    ])),
                  _padded(
                    SliverList.list(children: [
                      // Unnumbered books sit outside the drag: give one a
                      // number and it joins the order. A list sort has them
                      // already.
                      if (listSorted == null)
                        for (final b in p.unnumbered) _bookRow(theme, b, null),
                      const SizedBox(height: 8),
                      KeyedSubtree(
                        key: _addKey,
                        child: _adding
                            ? SeriesAddPanel(
                                numberController: _addNumber,
                                titleController: _addTitle,
                                onClose: _closeAdd,
                                onSearch: _addBySearch,
                                onLibrary: _addFromLibrary,
                                onPlaceholder: _addPlaceholder,
                              )
                            : _addRow(theme),
                      ),
                    ]),
                    bottom: 32 + MediaQuery.paddingOf(context).bottom,
                  ),
                ];

    return Scaffold(
      appBar: GutteredAppBar(
        maxWidth: _contentWidth,
        child: AppBar(
          actions: [
            if (p != null)
              _editing
                  ? TextButton(
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        setState(() => _editing = false);
                      },
                      child: const Text('Done'),
                    )
                  : IconButton(
                      tooltip: 'Edit series',
                      icon: const Icon(Icons.edit),
                      onPressed: () => setState(() {
                        _editing = true;
                        _adding = false;
                        _listSort = null;
                        _editOrder = _editItems(p);
                      }),
                    ),
          ],
        ),
      ),
      body: PageFrame(
        maxWidth: _contentWidth,
        child: p == null
            ? const Center(child: CircularProgressIndicator())
            : GestureDetector(
                // Tapping off a field commits it.
                excludeFromSemantics: true,
                onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                behavior: HitTestBehavior.translucent,
                child: _twoColumns
                    // Side by side on a tablet: the series at a glance, and
                    // its books beside it rather than below the fold.
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ListView(
                              padding: EdgeInsets.fromLTRB(
                                16,
                                0,
                                16,
                                32 + MediaQuery.paddingOf(context).bottom,
                              ),
                              children: overview,
                            ),
                          ),
                          Expanded(
                            child: CustomScrollView(
                              slivers: [
                                _padded(
                                  SliverList.list(
                                    children: [
                                      const SizedBox(height: 12),
                                      _booksHeading(theme),
                                      const SizedBox(height: 4),
                                    ],
                                  ),
                                ),
                                ...books,
                              ],
                            ),
                          ),
                        ],
                      )
                    : CustomScrollView(
                        slivers: [
                          _padded(
                            SliverList.list(
                              children: [
                                ...overview,
                                const SizedBox(height: 28),
                                _booksHeading(theme),
                                const SizedBox(height: 4),
                              ],
                            ),
                          ),
                          ...books,
                        ],
                      ),
              ),
            ),
    );
  }

  bool get _twoColumns => PageFrame.twoColumns(context);

  double get _contentWidth =>
      _twoColumns ? PageFrame.maxTwoColumnWidth : PageFrame.maxPageWidth;

  Widget _padded(Widget sliver, {double bottom = 0}) => SliverPadding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, bottom),
        sliver: sliver,
      );

  /// In edit mode: the Planner's drag handle, then the number field.
  Widget _editNumber(ThemeData theme, int? dragIndex, Widget field) {
    if (dragIndex == null) return field;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReorderableDragStartListener(
          index: dragIndex,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
            child: Icon(Icons.drag_handle,
                size: 22,
                color: theme.colorScheme.onSurfaceVariant
                    .withValues(alpha: 0.6)),
          ),
        ),
        field,
      ],
    );
  }

  Widget _booksHeading(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Semantics(
              container: true,
              header: true,
              child: Text('Books', style: theme.textTheme.titleMedium),
            ),
            const Spacer(),
            SeriesSortButton(
              order: _order,
              listSort: _listSort,
              editing: _editing,
              onOrder: _setOrder,
              onListSort: _setListSort,
            ),
          ],
        ),
        if (_editing)
          Text(
              _order == SeriesOrder.timeline
                  ? 'Drag to where each falls in the story'
                  : 'Drag to reorder, or tap a number',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }

  /// Numbers are typed in release order only. In timeline order a number
  /// stays with its book while the drag moves it.
  bool get _numbersEditable => _editing && _order == SeriesOrder.release;

  /// "1" in a fixed column, so titles line up whatever the number.
  Widget _number(ThemeData theme, double? position, {bool faded = false}) {
    return SizedBox(
      width: 40,
      child: Text(
        position == null ? '–' : SeriesProgress.formatNumber(position),
        textAlign: TextAlign.center,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: faded
              ? theme.colorScheme.mutedText
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _bookRow(
      ThemeData theme, Map<String, dynamic> book, double? position,
      {int? dragIndex}) {
    final cs = theme.colorScheme;
    final isCurrent = book['id'] == widget.currentBookId;
    final cover = book['cover_path'] as String?;
    final rating = (book['rating'] as num?)?.toDouble();
    final (IconData icon, String label, Color color) =
        switch (book['shelf_id'] as int?) {
      Shelf.finished =>
        (
          Icons.check_circle,
          'Finished',
          seriesFinishedColor(cs),
        ),
      Shelf.currentlyReading =>
        (Icons.menu_book_rounded, 'Reading', cs.accentText),
      Shelf.unfinished =>
        (Icons.do_not_disturb_on, 'Unfinished', cs.onSurfaceVariant),
      _ => (Icons.bookmark, 'Want to read', cs.onSurfaceVariant),
    };

    return Semantics(
      key: ValueKey('book-${book['id']}'),
      // Editing, it is one with the list's row, which holds the move actions.
      container: !_editing,
      button: !_editing,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _editing ? null : () => _openBook(book),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              if (_editing)
                _editNumber(
                  theme,
                  dragIndex,
                  // An unnumbered book can be given one in either order, to
                  // join the list.
                  _numbersEditable || position == null
                      ? InlineNumberField(
                          value: position,
                          allowEmpty: true,
                          onCommit: (n) => _renumberBook(book, n),
                        )
                      : _number(theme, position),
                )
              else
                _number(theme, position),
              const SizedBox(width: 8),
              if (cover != null && cover.isNotEmpty)
                BookCover(
                  path: cover,
                  semanticLabel: null,
                  shape: book['cover_shape'] as int?,
                  width: 40,
                  borderRadius: 4,
                )
              else
                const MissingCover(width: 40, icon: Icons.menu_book_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book['title'] as String? ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(icon, size: 14, color: color),
                        const SizedBox(width: 4),
                        // The check says finished; only the book being
                        // read has its word in colour too.
                        Text(label,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: book['shelf_id'] ==
                                        Shelf.currentlyReading
                                    ? color
                                    : cs.onSurfaceVariant)),
                        if (rating != null && rating > 0) ...[
                          const SizedBox(width: 10),
                          const Icon(Icons.star_rounded,
                              size: 14, color: Color(0xFFFBCB04)),
                          const SizedBox(width: 2),
                          Text(rating.toStringAsFixed(rating % 1 == 0 ? 0 : 1),
                              style: theme.textTheme.bodySmall),
                        ],
                        // When it came out, which is what release order and
                        // "Newest first" go by.
                        if (book['first_published'] case final int year) ...[
                          const SizedBox(width: 10),
                          Text('$year',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: cs.onSurfaceVariant)),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              if (_editing)
                IconButton(
                  tooltip: 'Remove from series',
                  icon: Icon(Icons.remove_circle_outline, color: cs.error),
                  onPressed: () => _removeBook(book),
                )
              else if (isCurrent)
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('Viewing',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: cs.onSecondaryContainer)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// A number held for a book the reader doesn't have — not out yet, or
  /// not bought. In edit mode its number and title are fields.
  Widget _plannedRow(
      ThemeData theme, double position, Map<String, dynamic> ph,
      {int? dragIndex}) {
    final cs = theme.colorScheme;
    final title = ph['title'] as String?;

    return Semantics(
      key: ValueKey('placeholder-${ph['id']}'),
      container: !_editing,
      button: !_editing,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _editing
            ? null
            : () => _openAdd(number: position, title: title),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              if (_editing)
                _editNumber(
                  theme,
                  dragIndex,
                  _numbersEditable
                      ? InlineNumberField(
                          value: position,
                          onCommit: (n) => _editPlaceholder(ph, n, null),
                        )
                      : _number(theme, position),
                )
              else
                _number(theme, position),
              const SizedBox(width: 8),
              const MissingCover(width: 40, icon: Icons.schedule),
              const SizedBox(width: 14),
              Expanded(
                child: _editing
                    ? InlineTextField(
                        value: title ?? '',
                        hint: 'Untitled',
                        onCommit: (t) => _editPlaceholder(ph, null, t),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title ?? 'Untitled',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontStyle:
                                  title == null ? FontStyle.italic : null,
                              color: title == null ? cs.onSurfaceVariant : null,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(Icons.schedule,
                                  size: 14, color: cs.onSurfaceVariant),
                              const SizedBox(width: 4),
                              Text('Placeholder',
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant)),
                            ],
                          ),
                        ],
                      ),
              ),
              if (_editing)
                IconButton(
                  tooltip: 'Remove placeholder',
                  icon: Icon(Icons.remove_circle_outline, color: cs.error),
                  onPressed: () => _removePlaceholder(ph),
                )
              else
                TextButton(
                  onPressed: () => _findOnline(position, title: title),
                  child: const Text('Find'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// A number nobody holds yet. Tapping opens the add panel at it.
  Widget _gapRow(ThemeData theme, SeriesSlot s) {
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openAdd(number: s.position),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              _number(theme, s.position, faded: true),
              const SizedBox(width: 8),
              const MissingCover(width: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Text('Not in your library',
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
              ),
              TextButton(
                onPressed: () => _openAdd(number: s.position),
                child: const Text('Add'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The closed add panel: a row like the books', ready to tap.
  Widget _addRow(ThemeData theme) {
    final next = _progress!.nextFreeNumber;
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openAdd(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              _number(theme, next, faded: true),
              const SizedBox(width: 8),
              const MissingCover(width: 40),
              const SizedBox(width: 14),
              Text('Add a book',
                  style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.accentText,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of edit mode's reorderable list: a numbered book or a placeholder.
class _EditItem {
  final double position;
  final Map<String, dynamic>? book;
  final Map<String, dynamic>? placeholder;

  /// Where it was before the drag, to tell what moved.
  final double originalPosition;

  _EditItem(this.position, {this.book, this.placeholder})
      : originalPosition = position;

  _EditItem._moved(this.position, this.originalPosition,
      {this.book, this.placeholder});

  _EditItem at(double newPosition) => _EditItem._moved(
      newPosition, originalPosition,
      book: book, placeholder: placeholder);
}
