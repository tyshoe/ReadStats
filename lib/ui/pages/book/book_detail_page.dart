import 'dart:io';
import 'dart:ui' as ui;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/models/tag.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/open_library_update_service.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/series_progress.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/book/book_review_page.dart';
import 'package:read_stats/ui/pages/book/open_library_update_page.dart';
import 'package:read_stats/ui/pages/book/widgets/book_about_section.dart';
import 'package:read_stats/ui/pages/book/widgets/book_details_section.dart';
import 'package:read_stats/ui/pages/book/widgets/book_open_library_section.dart';
import 'package:read_stats/ui/pages/book/widgets/book_reading_card.dart';
import 'package:read_stats/ui/pages/book/widgets/book_reading_history.dart';
import 'package:read_stats/ui/pages/book/widgets/book_review_section.dart';
import 'package:read_stats/ui/pages/book/widgets/book_series_section.dart';
import 'package:read_stats/ui/pages/book/widgets/book_sessions_content.dart';
import 'package:read_stats/ui/pages/book/widgets/book_sessions_section.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_cards.dart';
import 'package:read_stats/ui/pages/book/widgets/book_tags_row.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/pages/book/widgets/rate_book_sheet.dart';
import 'package:read_stats/ui/pages/book/widgets/rating_favorite_row.dart';
import 'package:read_stats/ui/pages/book/widgets/read_edit_sheet.dart';
import 'package:read_stats/ui/pages/library/widgets/bulk_tag_sheet.dart';
import 'package:read_stats/ui/pages/series/series_page.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/fullscreen_timer_page.dart';
import 'package:read_stats/ui/pages/sessions/session_form_page.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_routes.dart';
import 'package:read_stats/ui/pages/sessions/widgets/reading_dates_row.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/book_type.dart';
import 'package:read_stats/ui/widgets/masonry.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// Opens a book's full page.
void openBookDetail(
  BuildContext context,
  Map<String, dynamic> book, {
  required TagRepository tagRepository,
  required BookRepository bookRepository,
  required SettingsViewModel settingsViewModel,
  required Function navigateToEditBookPage,
  required Function navigateToAddSessionPage,
  required Function confirmDelete,
  required VoidCallback refreshCallback,
  bool isPinned = false,
  void Function(int)? onTogglePin,
  bool Function(int bookId)? isPinnedFor,
}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      // The cover's blur spans a tablet; the page keeps to a column.
      settings: FullWidthPage.settings,
      builder: (_) => BookDetailPage(
        book: book,
        tagRepository: tagRepository,
        bookRepository: bookRepository,
        settingsViewModel: settingsViewModel,
        navigateToEditBookPage: navigateToEditBookPage,
        navigateToAddSessionPage: navigateToAddSessionPage,
        confirmDelete: confirmDelete,
        refreshCallback: refreshCallback,
        isPinned: isPinned,
        onTogglePin: onTogglePin,
        isPinnedFor: isPinnedFor,
      ),
    ),
  );
}

/// Everything about one book, as a page: the cover over a blur of itself, the
/// two things you'd do next, then sections that only appear when they have
/// something to say — progress while reading, a summary of the read, the
/// review, recent sessions, the series, tags and details.
///
/// Listens to the books and sessions tables, so whatever is changed from here
/// (an edit, a logged session, a rating) shows as soon as it's saved.
class BookDetailPage extends StatefulWidget {
  final Map<String, dynamic> book;
  final TagRepository tagRepository;
  final BookRepository bookRepository;
  final SettingsViewModel settingsViewModel;
  final Function navigateToEditBookPage;
  final Function navigateToAddSessionPage;
  final Function confirmDelete;
  final VoidCallback refreshCallback;
  final bool isPinned;

  /// Pins and unpins the book; without it (from Stats, which doesn't keep
  /// pins) there's no pin button.
  final void Function(int)? onTogglePin;
  final bool Function(int bookId)? isPinnedFor;

  const BookDetailPage({
    super.key,
    required this.book,
    required this.tagRepository,
    required this.bookRepository,
    required this.settingsViewModel,
    required this.navigateToEditBookPage,
    required this.navigateToAddSessionPage,
    required this.confirmDelete,
    required this.refreshCallback,
    this.isPinned = false,
    this.onTogglePin,
    this.isPinnedFor,
  });

  @override
  State<BookDetailPage> createState() => _BookDetailPageState();
}

class _BookDetailPageState extends State<BookDetailPage> {
  static const _coverWidth = 112.0;

  late Map<String, dynamic> _book = Map.of(widget.book);
  late bool _pinned = widget.isPinned;
  Map<String, dynamic> _stats = const {};
  List<Map<String, dynamic>> _sessions = const [];

  /// The sessions of the book's latest read — the one being read, else the
  /// last one ended — which the reading card's time left is worked out from.
  /// A reread counts from its own first session. [_sessions] stays every
  /// session, for the list.
  List<Map<String, dynamic>> _readSessions = const [];

  /// Every read of the book, for the reading history.
  List<Read> _reads = const [];
  List<Tag> _tags = const [];
  List<Map<String, dynamic>> _shelves = const [];
  SeriesProgress? _series;
  int _currentPage = 0;

  final _scroll = ScrollController();
  final _scrolled = ValueNotifier(false);

  int get _id => _book['id'] as int;
  int? get _shelfId => _book['shelf_id'] as int?;
  bool get _isAudio => _book['book_type_id'] == BookType.audiobook;
  String? get _cover {
    final p = _book['cover_path'] as String?;
    return p == null || p.isEmpty ? null : p;
  }

  DateFormat get _dateFormat =>
      DateFormat(widget.settingsViewModel.defaultDateFormatNotifier.value);

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('book_detail');
    _scroll.addListener(() => _scrolled.value = _scroll.offset > 140);
    DatabaseHelper.booksChanged.addListener(_load);
    DatabaseHelper.sessionsChanged.addListener(_load);
    _timer.addListener(_onTimer);
    _timerSeen = (_timer.state, _timer.bookId);
    _load();
  }

  @override
  void dispose() {
    DatabaseHelper.booksChanged.removeListener(_load);
    DatabaseHelper.sessionsChanged.removeListener(_load);
    _timer.removeListener(_onTimer);
    _scroll.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final fresh = await widget.bookRepository.getBookById(_id);
    // Deleted. Library's delete closes the page itself; anywhere else, close
    // it here — unless something (the delete dialog) is still on top.
    if (fresh == null) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
      return;
    }
    final book = Map<String, dynamic>.from(fresh);
    final rawCover = book['cover_path'] as String?;
    if (rawCover != null && rawCover.isNotEmpty) {
      book['cover_path'] = await CoverService.resolveFullPath(rawCover);
    }

    final sessionRepo = SessionRepository();
    final stats = await widget.bookRepository.getBookStats(_id);
    final sessions =
        List<Map<String, dynamic>>.from(
          await sessionRepo.getSessionRowsByBookId(_id),
        )..sort(
          (a, b) => (b['date'] as String? ?? '').compareTo(
            a['date'] as String? ?? '',
          ),
        );
    final reads = await ReadRepository().getReads(_id);
    final latest = ReadHistory.latest(reads);
    final readSessions = latest == null
        ? sessions
        : [
            for (final s in sessions)
              if (s['read_id'] == latest.id) s,
          ];
    final last = await sessionRepo.getLastPage(
      _id,
      DateTime.now().add(const Duration(days: 1)),
    );
    final tags = await widget.tagRepository.getTagsForBook(_id);
    final shelves = await widget.bookRepository.getShelves();

    SeriesProgress? series;
    final seriesId = book['series_id'] as int?;
    if (seriesId != null) {
      final seriesRepo = SeriesRepository();
      series = SeriesProgress.from(seriesId, [
        for (final row in await seriesRepo.booksIn(seriesId))
          {
            ...row,
            if ((row['cover_path'] as String?)?.isNotEmpty == true)
              'cover_path': await CoverService.resolveFullPath(
                row['cover_path'] as String,
              ),
          },
      ],
          placeholders: await seriesRepo.placeholdersIn(seriesId),
          order: await seriesRepo.readingOrder(seriesId));
    }

    if (!mounted) return;
    setState(() {
      _book = book;
      _stats = stats;
      _sessions = sessions;
      _readSessions = readSessions;
      _reads = reads;
      _currentPage = last?.page ?? 0;
      _tags = tags;
      _shelves = shelves;
      _series = series;
    });
  }

  // ── Actions ────────────────────────────────────────────────────────────

  Future<void> _toggleFavorite() async {
    final next = _book['is_favorite'] != 1;
    await widget.bookRepository.toggleFavoriteStatus(_id, next);
    setState(() => _book = {..._book, 'is_favorite': next ? 1 : 0});
    widget.refreshCallback();
  }

  void _togglePin() {
    widget.onTogglePin?.call(_id);
    setState(() => _pinned = !_pinned);
  }

  // Both write through the repository, whose change reloads this page.
  Future<void> _rate() => showRateBookSheet(
    context: context,
    book: _book,
    bookRepository: widget.bookRepository,
    settingsViewModel: widget.settingsViewModel,
  );

  Future<void> _writeReview() => openBookReviewPage(
    context: context,
    book: _book,
    bookRepository: widget.bookRepository,
    settingsViewModel: widget.settingsViewModel,
  );

  Future<void> _editTags() async {
    await showBulkTagSheet(
      context: context,
      selectedBookIds: [_id],
      tagRepository: widget.tagRepository,
    );
    if (!mounted) return;
    final tags = await widget.tagRepository.getTagsForBook(_id);
    setState(() => _tags = tags);
    widget.refreshCallback();
  }

  void _share() => openBookShare(
    context,
    book: _book,
    sessions: _readSessions,
    stats: _stats,
    reads: _reads,
    currentPage: _currentPage,
  );

  void _duplicate() {
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookFormPage(
          book: {
            'title': '${_book['title']} (Copy)',
            'author': _book['author'],
            'word_count': _book['word_count'],
            'page_count': _book['page_count'],
            'book_type_id': _book['book_type_id'],
            'narrator': _book['narrator'],
            'rating': null,
            'is_favorite': 0,
            'date_started': null,
            'date_finished': null,
            'date_added': DateTime.now().toIso8601String(),
          },
          onSave: (_) => widget.refreshCallback(),
          settingsViewModel: widget.settingsViewModel,
        ),
      ),
    );
  }

  // ── Session timer ──────────────────────────────────────────────────────
  // There's one session at a time. While one runs, no book offers to start
  // another, and the book being timed shows it on its reading card.

  final _timer = ReadingTimerService.instance;

  /// The timer's state and book as of the last build, so ticks (which
  /// change neither) don't rebuild the page.
  (TimerState, int?) _timerSeen = (TimerState.idle, null);

  void _onTimer() {
    final now = (_timer.state, _timer.bookId);
    if (now != _timerSeen) setState(() => _timerSeen = now);
  }

  bool get _sessionRunning => _timer.state != TimerState.idle;
  bool get _timingThisBook => _sessionRunning && _timer.bookId == _id;

  /// Starts a timed session of this book and hands over to the fullscreen
  /// timer, as Sessions's Start does. Only offered while no session runs.
  Future<void> _startReading() async {
    if (_sessionRunning) return;
    _timer.start(_id, source: 'book_page');
    await _openTimer();
  }

  Future<void> _openTimer() async {
    final finished = await Navigator.push<Map<String, dynamic>?>(
      context,
      MaterialPageRoute(
        settings: LiveTimer.timerRouteSettings,
        builder: (_) => FullscreenTimerPage(
          book: _book,
          timerService: ReadingTimerService.instance,
          sessionRepository: SessionRepository(),
          bookRepository: widget.bookRepository,
          settingsViewModel: widget.settingsViewModel,
          onSessionSaved: widget.refreshCallback,
        ),
      ),
    );
    if (finished != null && mounted) {
      await afterFinishingBook(
        context: context,
        book: finished,
        bookRepository: widget.bookRepository,
        settingsViewModel: widget.settingsViewModel,
      );
    }
  }

  /// Puts the book on [shelfId], with the dates a shelf move gives it today —
  /// the same rule as the session pages (see [ReadingDates]): Finished
  /// finishes it today, and every shelf but To Read fills an empty start
  /// (with the read's first session, if earlier). Finishing asks for a
  /// rating, then offers the next in its series, as finishing anywhere else
  /// does.
  Future<void> _moveToShelf(int shelfId, {String source = 'shelf'}) async {
    if (shelfId == _shelfId) return;
    final from = _shelfId;
    final now = DateTime.now();
    final changes = ReadingDates.forMove(_book, shelfId, now,
        firstSession: await ReadRepository().firstSessionOfCurrentRead(_id));
    final row = await widget.bookRepository.moveToShelf(
      _id,
      shelfId: shelfId,
      dates: changes,
      day: now,
    );
    if (shelfId == Shelf.finished) {
      AnalyticsService.instance
          .bookFinished(bookTypeId: _book['book_type_id'] as int?);
    }
    if (shelfId == Shelf.currentlyReading &&
        (from == Shelf.finished || from == Shelf.unfinished)) {
      AnalyticsService.instance.rereadStarted(
          source: source, bookTypeId: _book['book_type_id'] as int?);
    }
    if (!mounted) return;
    // The reads decide the dates the book now shows.
    setState(() => _book = {..._book, ...?row});
    widget.refreshCallback();
    if (shelfId == Shelf.finished && mounted) {
      await afterFinishingBook(
        context: context,
        book: _book,
        bookRepository: widget.bookRepository,
        settingsViewModel: widget.settingsViewModel,
      );
    }
  }

  /// A finished or given-up book read again: a new read starting today, on
  /// Reading. The earlier reads stay in its history.
  Future<void> _readAgain() =>
      _moveToShelf(Shelf.currentlyReading, source: 'button');

  /// Opens one read from the history to correct or delete. The page reloads
  /// itself from the write.
  Future<void> _openRead(Read read, int number) => showReadEditSheet(
    context: context,
    read: read,
    number: number,
    sessionCount: _sessions.where((s) => s['read_id'] == read.id).length,
    useStars: widget.settingsViewModel.defaultRatingStyleNotifier.value == 0,
  );

  Future<void> _openSeries() async {
    final seriesId = _book['series_id'] as int?;
    if (seriesId == null) return;
    // A book picked there opens over the series in one transition; picking
    // this one just closes the series.
    await openSeriesPage(
      context: context,
      seriesId: seriesId,
      currentBookId: _id,
      settingsViewModel: widget.settingsViewModel,
      onOpenBook: _openBook,
    );
  }

  /// Another book's page, pushed over [from] (this page, or the series page
  /// opened from it) like any other page, so back retraces the way here.
  void _openBook(BuildContext from, Map<String, dynamic> book) {
    if (book['id'] == _id) return;
    Navigator.of(from).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookDetailPage(
          book: book,
          tagRepository: widget.tagRepository,
          bookRepository: widget.bookRepository,
          settingsViewModel: widget.settingsViewModel,
          navigateToEditBookPage: widget.navigateToEditBookPage,
          navigateToAddSessionPage: widget.navigateToAddSessionPage,
          confirmDelete: widget.confirmDelete,
          refreshCallback: widget.refreshCallback,
          isPinned: widget.isPinnedFor?.call(book['id'] as int) ?? false,
          onTogglePin: widget.onTogglePin,
          isPinnedFor: widget.isPinnedFor,
        ),
      ),
    );
  }

  void _editSession(Map<String, dynamic> session) {
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => SessionFormPage(
          session: session,
          book: _book,
          availableBooks: const [],
          onSave: widget.refreshCallback,
          settingsViewModel: widget.settingsViewModel,
          sessionRepository: SessionRepository(),
          bookRepository: widget.bookRepository,
        ),
      ),
    );
  }

  void _allSessions() {
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => Scaffold(
          appBar: GutteredAppBar(
            child: AppBar(title: Text('Sessions · ${_book['title']}')),
          ),
          body: PageFrame(
            child: BookSessionsContent(
            book: _book,
            dateFormatString:
                widget.settingsViewModel.defaultDateFormatNotifier.value,
            settingsViewModel: widget.settingsViewModel,
            onChanged: widget.refreshCallback,
            expandable: false,
            ),
          ),
        ),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      extendBodyBehindAppBar: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: ValueListenableBuilder<bool>(
          valueListenable: _scrolled,
          builder: (context, scrolled, _) => _appBar(theme, scrolled),
        ),
      ),
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(child: _hero(theme)),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16 + _gutter,
              4,
              16 + _gutter,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverList.list(children: _sections()),
          ),
        ],
      ),
    );
  }

  Widget _appBar(ThemeData theme, bool scrolled) {
    final cs = theme.colorScheme;
    // Over the blurred cover the icons are white; once the hero has scrolled
    // away the bar takes the page's colours and the title.
    final overArt = !scrolled && _cover != null;
    final fg = overArt ? Colors.white : cs.onSurface;
    final fav = _book['is_favorite'] == 1;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      color: scrolled ? cs.surfaceContainer : Colors.transparent,
      child: GutteredAppBar(
        maxWidth: PageFrame.twoColumns(context)
            ? PageFrame.maxTwoColumnWidth
            : PageFrame.maxPageWidth,
      child: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: overArt || theme.brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        title: AnimatedOpacity(
          opacity: scrolled ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Text(
            _book['title'] as String? ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [
          if (widget.onTogglePin != null)
            IconButton(
              tooltip: _pinned ? 'Unpin' : 'Pin',
              icon: Icon(_pinned ? Icons.push_pin : Icons.push_pin_outlined),
              onPressed: _togglePin,
            ),
          IconButton(
            tooltip: fav ? 'Remove from favorites' : 'Favorite',
            icon: Icon(
              fav ? Icons.favorite : Icons.favorite_border,
              color: fav ? Colors.redAccent : null,
            ),
            onPressed: _toggleFavorite,
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (v) => switch (v) {
              'edit' => widget.navigateToEditBookPage(_book),
              'share' => _share(),
              'duplicate' => _duplicate(),
              'delete' => widget.confirmDelete(_id),
              _ => null,
            },
            itemBuilder: (ctx) {
              PopupMenuItem<String> item(
                String value,
                IconData icon,
                String label, {
                Color? color,
              }) => PopupMenuItem(
                value: value,
                child: Row(
                  children: [
                    // The menu inherits the bar's icon colour, which is white
                    // over the cover art, so set it for the menu's surface.
                    Icon(icon, size: 20, color: color ?? cs.onSurfaceVariant),
                    const SizedBox(width: 12),
                    Text(label, style: TextStyle(color: color)),
                  ],
                ),
              );
              return [
                item('edit', Icons.edit, 'Edit'),
                if (_shelfId != Shelf.finished)
                  item('share', FluentIcons.share_16_filled, 'Share'),
                item('duplicate', Icons.copy, 'Duplicate'),
                const PopupMenuDivider(),
                item('delete', Icons.delete, 'Delete', color: cs.error),
              ];
            },
          ),
        ],
      ),
    ),
    );
  }

  // ── Hero ───────────────────────────────────────────────────────────────

  /// Cover beside everything that identifies the book — title, author,
  /// format, rating, tags — over a blur of the cover, then the two actions.
  Widget _hero(ThemeData theme) {
    final cs = theme.colorScheme;
    // A tablet shows a bigger cover, with the actions beside it under the
    // rating rather than across the page below.
    final twoColumns = PageFrame.twoColumns(context);
    final coverWidth = twoColumns ? 150.0 : _coverWidth;
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final cover = _cover;
    final onArt = cover != null;
    final coverHeight =
        coverWidth /
        CoverShape.aspectRatio(_book['cover_shape'] as int?);

    // Over the darkened art the text is white; without art, the theme's.
    final strong = onArt ? Colors.white : cs.onSurface;
    final muted = onArt
        ? Colors.white.withValues(alpha: 0.85)
        : cs.onSurfaceVariant;
    final narrator = _isAudio
        ? (_book['narrator'] as String? ?? '').trim()
        : '';
    final (typeIcon, type) = bookTypeDetails(_book['book_type_id'] as int?);
    final meta = [type, ?_length()].join(' · ');

    return Stack(
      children: [
        Positioned.fill(
          child: onArt
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    // Clipped with clamped edges, or the blur spills past the
                    // box and leaves a seam where it ends. It also stops short
                    // of the bottom, under solid surface: when an overscroll
                    // stretches the page, an image reaching the very edge
                    // shows through as a thin line.
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      bottom: 16,
                      child: ClipRect(
                        child: ImageFiltered(
                          imageFilter: ui.ImageFilter.blur(
                            sigmaX: 40,
                            sigmaY: 40,
                            tileMode: TileMode.clamp,
                          ),
                          child: Image.file(File(cover), excludeFromSemantics: true, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                    // Dark enough behind the title and tags to read white in
                    // either theme, fading into the page only behind the
                    // buttons, and fully surface before the image ends.
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            // Enough that the text reads over a white cover.
                            Colors.black.withValues(alpha: 0.6),
                            Colors.black.withValues(alpha: 0.6),
                            cs.surface,
                            cs.surface,
                          ],
                          stops: const [0, 0.78, 0.96, 1],
                        ),
                      ),
                    ),
                  ],
                )
              : DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [cs.primary.withValues(alpha: 0.22), cs.surface],
                    ),
                  ),
                ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16 + _gutter, top + 4, 16 + _gutter, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // The cover tapped in the Library flies into this one,
                  // shadow and all.
                  BookCoverHero(
                    bookId: onArt ? _id : null,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.4),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: onArt
                          ? BookCover(
                              path: cover,
                              semanticLabel: null,
                              shape: _book['cover_shape'] as int?,
                              width: coverWidth,
                              borderRadius: 8,
                            )
                          : _coverPlaceholder(theme, coverWidth, coverHeight),
                    ),
                  ), SizedBox(width: twoColumns ? 24 : 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // A long press copies, to look the book up elsewhere.
                        Semantics(
                          header: true,
                          child: GestureDetector(
                            onLongPress: () => copyDetail(
                              'Title',
                              _book['title'] as String? ?? '',
                            ),
                            child: Text(
                              _book['title'] as String? ?? '',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                color: strong,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        GestureDetector(
                          onLongPress: () => copyDetail(
                            'Author',
                            _book['author'] as String? ?? '',
                          ),
                          child: Text(
                            _book['author'] as String? ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: muted,
                            ),
                          ),
                        ),
                        if (narrator.isNotEmpty)
                          Text(
                            'Narrated by $narrator',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: muted,
                            ),
                          ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(typeIcon, size: 15, color: muted),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        _ratingRow(theme, strong),
                        if (twoColumns) ...[
                          const SizedBox(height: 16),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: _actions(theme),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              BookTagsRow(tags: _tags, onArt: onArt, onTap: _editTags),
              if (!twoColumns) ...[const SizedBox(height: 4),
              _actions(theme),
            ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _coverPlaceholder(ThemeData theme, double width, double height) {
    final cs = theme.colorScheme;
    final (icon, _) = bookTypeDetails(_book['book_type_id'] as int?);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 36, color: cs.onSurfaceVariant),
    );
  }

  String? _length() {
    if (_isAudio) {
      final mins = (_book['duration_minutes'] as int?) ?? 0;
      return mins > 0 ? DetailFormat.time(mins) : null;
    }
    final pages = (_book['page_count'] as int?) ?? 0;
    return pages > 0 ? '${DetailFormat.number(pages)} ${pages == 1 ? 'page' : 'pages'}' : null;
  }

  Widget _ratingRow(ThemeData theme, Color strong) {
    final rating = (_book['rating'] as num?)?.toDouble();
    final stars =
        widget.settingsViewModel.defaultRatingStyleNotifier.value == 0;
    const gold = Color(0xFFFBCB04);
    final empty = strong.withValues(alpha: 0.3);
    return TapArea(
      alignment: Alignment.centerLeft,
      child: Semantics(
      button: true,
      label: rating == null
          ? 'Rate this book'
          : 'Rating, ${RatingFavoriteRow.describe(rating)}',
      onTap: _rate,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _rate,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (rating != null) ...[
                Text(
                  rating.toStringAsFixed(1),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: strong,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (stars || rating == null)
                RatingBarIndicator(
                  rating: rating ?? 0,
                  itemCount: 5,
                  itemSize: 20,
                  unratedColor: empty,
                  itemBuilder: (_, _) =>
                      const Icon(Icons.star_rounded, color: gold),
                )
              else
                const Icon(Icons.star_rounded, size: 20, color: gold),
              if (rating == null) ...[
                const SizedBox(width: 6),
                Text(
                  'Rate',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: strong.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }

  /// The shelf it's on, and the obvious next thing: start reading it (with
  /// logging a session read away from the app beside that) while it takes
  /// sessions, share it once it's finished. While a session is running —
  /// of any book — there's nothing to start, so logging takes the main spot.
  Widget _actions(ThemeData theme) {
    final canStart =
        Shelf.acceptsSessions(_shelfId) && !_sessionRunning;
    // "Currently Reading" doesn't fit half a row, nor "Want to Read" beside
    // two buttons; these are the short forms the post-session page uses.
    final shelfName = _shelfId == Shelf.currentlyReading
        ? 'Reading'
        : _shelfId == Shelf.wantToRead && canStart
        ? 'To Read'
        : _shelves.firstWhere(
                (s) => s['id'] == _shelfId,
                orElse: () => {'name': _book['shelf_name'] ?? 'Shelf'},
              )['name']
              as String;
    const height = 44.0;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );

    // The shelves drop down from the button itself, as wide as it is.
    final shelf = LayoutBuilder(
      builder: (context, constraints) => MenuAnchor(
        alignmentOffset: const Offset(0, 6),
        style: MenuStyle(
          // The panel sizes itself to its items whatever its size style
          // says, so the items carry the width (below) and the panel adds
          // nothing beside them.
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 8),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        menuChildren: [
          for (final s in _shelves)
            Builder(
              builder: (context) {
                final current = s['id'] == _shelfId;
                final color = current ? theme.colorScheme.primary : null;
                return SizedBox(
                  width: constraints.maxWidth,
                  child: MenuItemButton(
                    leadingIcon: Icon(
                      _shelfIcon(s['id'] as int?),
                      color: color,
                    ),
                    trailingIcon: current
                        ? Icon(Icons.check_rounded, color: color)
                        : null,
                    onPressed: () => _moveToShelf(s['id'] as int),
                    child: Text(
                      s['name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontWeight: current ? FontWeight.w600 : null,
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
        builder: (context, controller, _) => FilledButton.tonal(
          onPressed: () =>
              controller.isOpen ? controller.close() : controller.open(),
          style: FilledButton.styleFrom(
backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            minimumSize: const Size.fromHeight(height),
            shape: shape,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(_shelfIcon(_shelfId), size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  shelfName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                controller.isOpen ? Icons.expand_less : Icons.expand_more,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );

    final primaryStyle = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(height),
      shape: shape,
    );

    if (_shelfId == Shelf.finished || _shelfId == Shelf.unfinished) {
      // A finished book is mostly shared, rarely reread: Share leads and Read
      // again stands back. One given up on has picking it back up as the
      // main thing left to do.
      final finished = _shelfId == Shelf.finished;
      const readAgainIcon = Icon(Icons.replay, size: 18);
      const readAgainLabel = Text('Read again');
      final shareStyle = IconButton.styleFrom(
        fixedSize: const Size(height, height),
        shape: shape,
      );
      const shareIcon = Icon(FluentIcons.share_16_filled, size: 20);
      return Row(
        children: [
          Expanded(child: shelf),
          const SizedBox(width: 8),
          if (finished) ...[
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _readAgain,
                style: primaryStyle.merge(AppTheme.tonalButton(context)),
                icon: readAgainIcon,
                label: readAgainLabel,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _share,
              tooltip: 'Share',
              style: shareStyle,
              icon: shareIcon,
            ),
          ] else ...[
            IconButton.filledTonal(
              onPressed: _share,
              tooltip: 'Share',
              style: shareStyle,
              icon: shareIcon,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _readAgain,
                style: primaryStyle,
                icon: readAgainIcon,
                label: readAgainLabel,
              ),
            ),
          ],
        ],
      );
    }

    if (!Shelf.acceptsSessions(_shelfId)) {
      return Row(
        children: [
          Expanded(child: shelf),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: _share,
              style: primaryStyle,
              icon: const Icon(FluentIcons.share_16_filled, size: 18),
              label: const Text('Share'),
            ),
          ),
        ],
      );
    }

    void logSession() => widget.navigateToAddSessionPage(_book);

    if (!canStart) {
      return Row(
        children: [
          Expanded(child: shelf),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: logSession,
              style: primaryStyle,
              icon: const Icon(FluentIcons.calendar_add_16_filled, size: 18),
              label: const Text('Log session'),
            ),
          ),
        ],
      );
    }

    // Reading away from the app is logged afterwards; secondary to timing
    // it, so an icon beside the main button rather than a second label.
    final logPast = IconButton.filledTonal(
      onPressed: logSession,
      tooltip: 'Log a past session',
      style: IconButton.styleFrom(
        fixedSize: const Size(height, height),
        shape: shape,
      ),
      icon: const Icon(FluentIcons.calendar_add_16_filled, size: 20),
    );

    final start = FilledButton.icon(
      onPressed: _startReading,
      style: primaryStyle,
      icon: const Icon(Icons.play_arrow, size: 18),
      // "Continue reading" doesn't fit half a row.
      label: Text(
        _shelfId == Shelf.currentlyReading ? 'Continue' : 'Start reading',
      ),
    );

    return Row(
      children: [
        Expanded(child: shelf),
        const SizedBox(width: 8),
        logPast,
        const SizedBox(width: 8),
        Expanded(child: start),
      ],
    );
  }

  /// Looks the book up on Open Library and saves what the reader chooses
  /// on the update page. This page reloads itself on the write (booksChanged).
  Future<void> _updateFromOpenLibrary() async {
    final choice = await openOpenLibraryUpdate(
      context: context,
      book: _book,
      coverPath: _cover,
      coverShape: _book['cover_shape'] as int?,
    );
    if (choice == null || choice.chosen.isEmpty) return;
    final saved = await choice.update.apply(_id, choice.chosen);
    AnalyticsService.instance
        .openLibraryUpdated(source: 'book_page', changes: saved);
    final lostCover = saved < choice.chosen.length;
    final details = saved == 1 ? '1 detail' : '$saved details';
    AppSnackbar.show(
      saved == 0
          ? "The cover couldn't be downloaded"
          : lostCover
              ? "Updated $details, but the cover couldn't be downloaded"
              : 'Updated $details',
      isError: lostCover,
    );
  }

  // ── Sections ───────────────────────────────────────────────────────────

  List<Widget> _sections() {
    final reading = _shelfId == Shelf.currentlyReading;
    final wantToRead = _shelfId == Shelf.wantToRead;
    final review = (_book['user_review'] as String?) ?? '';
    final reviewSection = review.trim().isNotEmpty || !wantToRead
        ? BookReviewSection(
            key: const ValueKey('review'),
            review: review,
            onEdit: _writeReview,
          )
        : null;

    final readingCard = BookReadingCard(
      book: _book,
      stats: _stats,
      sessions: _readSessions,
      currentPage: _currentPage,
      dateFormat: _dateFormat,
      onOpenSession: _timingThisBook ? _openTimer : null,
    );
    final historySection = _reads.length >= 2
        ? BookReadingHistory(
            reads: _reads,
            sessions: _sessions,
            isAudio: _book['book_type_id'] == BookType.audiobook,
            dateFormat: _dateFormat,
            onTapRead: _openRead,
          )
        : null;
    final series = _series;
    final seriesSection = series != null && _book['series_name'] != null
        ? BookSeriesSection(
            book: _book,
            series: series,
            onOpenSeries: _openSeries,
            onOpenBook: _openBook,
          )
        : null;

    final description = (_book['description'] as String? ?? '').trim();
    final aboutSection = description.isEmpty
        ? null
        : BookAboutSection(
            key: const ValueKey('about'),
            description: description,
          );

    final sections = <Widget?>[
      if (!readingCard.isEmpty) readingCard,
      // A book not yet started is one being decided on: what it's about
      // comes first. Once begun, it sits with the other facts at the end.
      if (wantToRead) aboutSection,
      // A finished book leads with what they thought of it; one still being
      // read, with the sessions.
      if (!reading) reviewSection,
      if (!reading) historySection,
      // Once a book's done, what comes next in its series matters more than
      // how the sessions went.
      if (!reading) seriesSection,
      if (_sessions.isNotEmpty)
        BookSessionsSection(
          sessions: _sessions,
          onTapSession: _editSession,
          onShowAll: _allSessions,
          // Every read but the latest ([_reads] is oldest first).
          earlierReads: {
            for (final (i, r) in _reads.indexed)
              if (r.id != null && i < _reads.length - 1) r.id!: 'Read ${i + 1}',
          },
        ),
      if (reading) reviewSection,
      if (reading) historySection,
      if (reading) seriesSection,
      if (!wantToRead) aboutSection,
      BookDetailsSection(
        book: _book,
        settingsViewModel: widget.settingsViewModel,
        length: _length(),
        onEdit: () => widget.navigateToEditBookPage(_book),
      ),
      if (BookOpenLibrarySection.hasLinks(_book))
        BookOpenLibrarySection(
          book: _book,
          onUpdate:
              OpenLibraryUpdate.canCheck(_book) ? _updateFromOpenLibrary : null,
        ),
    ];
    final shown = sections.nonNulls.toList();
    // Two columns on a tablet, each about a phone's width.
    if (PageFrame.twoColumns(context)) {
      return [Masonry(spacing: 24, runSpacing: 8, children: shown)];
    }
    return [
      for (var i = 0; i < shown.length; i++) ...[
        // The headings bring room of their own.
        if (i > 0) const SizedBox(height: 8),
        shown[i],
      ],
    ];
  }

  /// Space either side of the page: a phone-like column on a tablet too
  /// narrow for two, or two columns of cards on one wide enough.
  double get _gutter {
    final twoColumns = PageFrame.twoColumns(context);
    return PageFrame.gutter(
      context,
      maxWidth: twoColumns
          ? PageFrame.maxTwoColumnWidth
          : PageFrame.maxPageWidth,
      min: twoColumns ? 8 : 0,
    );
  }

  static IconData _shelfIcon(int? shelfId) => switch (shelfId) {
    Shelf.currentlyReading => Icons.auto_stories,
    Shelf.wantToRead => Icons.bookmark,
    Shelf.finished => Icons.check_circle,
    Shelf.unfinished => Icons.do_not_disturb_on,
    _ => Icons.shelves,
  };
}
