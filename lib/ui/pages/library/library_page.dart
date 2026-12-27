import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/models/series_order.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/domain/library_filter.dart';
import 'package:read_stats/domain/series_progress.dart';
import 'package:read_stats/ui/pages/book/book_detail_page.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/book_search/add_first_book.dart';
import 'package:read_stats/ui/pages/book_search/book_search_sheet.dart';
import 'package:read_stats/ui/pages/library/library_health_page.dart';
import 'package:read_stats/ui/pages/library/load_demo_library.dart';
import 'package:read_stats/ui/pages/library/widgets/active_filter_chips.dart';
import 'package:read_stats/ui/pages/library/widgets/book_grid.dart';
import 'package:read_stats/ui/pages/library/widgets/book_row.dart';
import 'package:read_stats/ui/pages/library/widgets/bulk_tag_sheet.dart';
import 'package:read_stats/ui/pages/library/widgets/filter_sort_sheet.dart';
import 'package:read_stats/ui/pages/library/widgets/library_empty_states.dart';
import 'package:read_stats/ui/pages/library/widgets/library_menu.dart';
import 'package:read_stats/ui/pages/library/widgets/library_share_card.dart';
import 'package:read_stats/ui/pages/library/widgets/planner_banner.dart';
import 'package:read_stats/ui/pages/library/widgets/pulse_rings.dart';
import 'package:read_stats/ui/pages/library/widgets/selection_actions.dart';
import 'package:read_stats/ui/pages/library/widgets/shelf_chips.dart';
import 'package:read_stats/ui/pages/library/widgets/up_next_section.dart';
import 'package:read_stats/ui/pages/planner/planner_page.dart';
import 'package:read_stats/ui/pages/series/series_page.dart';
import 'package:read_stats/ui/pages/series/widgets/bulk_series_sheet.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/series/widgets/series_detect_sheet.dart';
import 'package:read_stats/ui/pages/series/widgets/series_row.dart';
import 'package:read_stats/ui/pages/sessions/session_form_page.dart';
import 'package:read_stats/ui/pages/settings/import_export_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/delete_books_with_undo.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/row_pair.dart';
import 'package:share_plus/share_plus.dart';

class LibraryPage extends StatefulWidget {
  final List<Map<String, dynamic>> books;

  /// Whether [books] has been read yet, or is only empty until it is.
  final bool booksLoaded;
  final ImportExportService importExportService;
  final Function() refreshBooks;
  final Function() refreshSessions;
  final SettingsViewModel settingsViewModel;
  final SessionRepository sessionRepository;
  final BookRepository bookRepository;

  const LibraryPage({
    super.key,
    required this.books,
    required this.booksLoaded,
    required this.importExportService,
    required this.refreshBooks,
    required this.refreshSessions,
    required this.settingsViewModel,
    required this.sessionRepository,
    required this.bookRepository,
  });

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  String _libraryBookView = 'rows';
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _filteredBooks = [];
  String _selectedSortOption = 'Date added';
  bool _isAscending = false;
  bool _isFavorite = false;
  int? _selectedShelfId; // null = All shelves
  List<Map<String, dynamic>> _shelves = [];
  List<String> _selectedFinishedYears = [];
  List<String> _selectedBookTypes = [];
  List<String> _selectedTags = [];
  String _selectedTagFilterMode = 'any';
  bool _isReviewed = false;
  late TagRepository _tagRepository;
  List<String> _availableTags = [];
  Map<int, List<String>> _bookTagsCache = {};
  bool _selectionMode = false;
  final Set<int> _selectedBookIds = {};
  Set<int> _pinnedBookIds = {};
  final GlobalKey _selectedShelfChipKey = GlobalKey();
  bool _groupSeries = true;
  bool _seriesOnly = false;
  String _coverFilter = 'all';
  String _openLibraryFilter = 'all';
  MeasureRange _rating = MeasureRange.any;
  MeasureRange _pages = MeasureRange.any;
  MeasureRange _listening = MeasureRange.any;

  /// Series rows the reader has opened up, for this visit.
  final Set<int> _expandedSeries = {};

  /// Placeholders by series, for the series rows' strips and counts.
  Map<int, List<Map<String, dynamic>>> _placeholders = const {};

  /// Series not read in release order, and the order they are.
  Map<int, SeriesOrder> _seriesOrders = const {};

  /// Placeholders and reading orders, which both announce their changes as
  /// book changes.
  Future<void> _loadPlaceholders() async {
    final repo = SeriesRepository();
    final map = await repo.allPlaceholders();
    final orders = await repo.readingOrders();
    if (mounted) {
      setState(() {
        _placeholders = map;
        _seriesOrders = orders;
      });
    }
  }

  SeriesOrder _orderOf(int seriesId) =>
      _seriesOrders[seriesId] ?? SeriesOrder.release;
  double _filterDividerOpacity = 0;

  // Fade a hairline in under the pinned filter band once the book list scrolls
  // beneath it, so the cue lands where scroll content begins (not on the app
  // bar, which sits above the static shelf chips). Mirrors the bottom nav line.
  bool _onBodyScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final raw = (n.metrics.pixels / 12).clamp(0.0, 1.0);
    final stepped = (raw * 8).round() / 8;
    if (stepped != _filterDividerOpacity) {
      setState(() => _filterDividerOpacity = stepped);
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _tagRepository = TagRepository();
    _loadAvailableTags();
    _loadAllBookTags();
    _loadShelves();
    _loadPlaceholders();

    _selectedBookTypes = widget.settingsViewModel.libraryBookTypeFilterNotifier.value;
    _isFavorite = widget.settingsViewModel.libraryFavoriteFilterNotifier.value;
    _libraryBookView = widget.settingsViewModel.libraryBookViewNotifier.value;
    _selectedFinishedYears = widget.settingsViewModel.libraryFinishedYearFilterNotifier.value;
    _selectedTagFilterMode = widget.settingsViewModel.libraryTagFilterModeNotifier.value;
    _isReviewed = widget.settingsViewModel.libraryReviewedFilterNotifier.value;
    _pinnedBookIds = widget.settingsViewModel.pinnedBookIdsNotifier.value.toSet();
    _selectedShelfId = widget.settingsViewModel.libraryShelfFilterNotifier.value;
    _loadShelfSort();
    _groupSeries = widget.settingsViewModel.libraryGroupSeriesNotifier.value;
    _seriesOnly = widget.settingsViewModel.librarySeriesOnlyNotifier.value;
    _coverFilter = widget.settingsViewModel.libraryCoverFilterNotifier.value;
    _openLibraryFilter =
        widget.settingsViewModel.libraryOpenLibraryFilterNotifier.value;
    _rating = widget.settingsViewModel.libraryRatingFilterNotifier.value;
    _pages = widget.settingsViewModel.libraryPagesFilterNotifier.value;
    _listening = widget.settingsViewModel.libraryListeningFilterNotifier.value;

    _filteredBooks = _sortAndFilterBooks();
    _searchController.addListener(_searchBooks);
  }

  Future<void> _loadShelves() async {
    final shelves = await widget.bookRepository.getShelves();
    if (mounted) {
      setState(() {
        _shelves = shelves;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelectedChip());
    }
  }

  void _scrollToSelectedChip() {
    final ctx = _selectedShelfChipKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx,
          alignment: 0.5, duration: const Duration(milliseconds: 300));
    }
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.books != oldWidget.books) {
      // The last book went while searching, and the search bar with it.
      if (_noBooks && _isSearching) _toggleSearch();
      _searchBooks();
      // Placeholder edits announce themselves as book changes.
      _loadPlaceholders();
      // A restored book brings its tags back with it.
      _refreshTags();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _startSelection(int bookId) {
    setState(() {
      _selectionMode = true;
      _selectedBookIds.add(bookId);
    });
  }

  void _toggleSelection(int bookId) {
    setState(() {
      if (_selectedBookIds.contains(bookId)) {
        _selectedBookIds.remove(bookId);
        if (_selectedBookIds.isEmpty) {
          _selectionMode = false;
        }
      } else {
        _selectedBookIds.add(bookId);
      }
    });
  }

  /// Selects every book of a series row, as a long press on a book does.
  void _startGroupSelection(List<Map<String, dynamic>> books) {
    setState(() {
      _selectionMode = true;
      _selectedBookIds.addAll(books.map((b) => b['id'] as int));
    });
  }

  /// Selects a series row's books, or clears them if they all are.
  void _toggleGroupSelection(List<Map<String, dynamic>> books) {
    final ids = books.map((b) => b['id'] as int).toList();
    setState(() {
      if (ids.every(_selectedBookIds.contains)) {
        _selectedBookIds.removeAll(ids);
        if (_selectedBookIds.isEmpty) _selectionMode = false;
      } else {
        _selectedBookIds.addAll(ids);
      }
    });
  }

  Future<void> _openSeries(int seriesId) async {
    // The book opens over the series, so back returns to it.
    await openSeriesPage(
      context: context,
      seriesId: seriesId,
      settingsViewModel: widget.settingsViewModel,
      onOpenBook: _openBookPage,
    );
  }

  /// What the Library shows: books, with a series' books gathered into one
  /// [_SeriesGroup] when grouping is on.
  ///
  /// A series takes the place of its first book in the current sort — except
  /// by title, where its own name decides. A series with a single book on
  /// screen stays a plain book (unless only series are shown), and pinned
  /// books stay on their own at the top.
  List<Object> _libraryItems() {
    if (!_groupSeries) return _filteredBooks;

    bool groupable(Map<String, dynamic> b) =>
        b['series_id'] != null && !_pinnedBookIds.contains(b['id']);

    final groups = <int, List<Map<String, dynamic>>>{};
    for (final b in _filteredBooks.where(groupable)) {
      groups.putIfAbsent(b['series_id'] as int, () => []).add(b);
    }
    final minSize = _seriesOnly ? 1 : 2;

    final items = <Object>[];
    final placed = <int>{};
    for (final b in _filteredBooks) {
      final id = b['series_id'] as int?;
      final group = groupable(b) ? groups[id] : null;
      if (group == null || group.length < minSize) {
        items.add(b);
      } else if (placed.add(id!)) {
        group.sort(
            (a, c) => SeriesProgress.compareBooks(a, c, _orderOf(id)));
        items.add(_SeriesGroup(id, group));
      }
    }

    if (_selectedSortOption != 'Title' || placed.isEmpty) return items;
    String label(Object i) => LibraryFilter.titleSortKey(i is _SeriesGroup
        ? i.books.first['series_name'] as String?
        : (i as Map<String, dynamic>)['title'] as String?);
    final pinned = items
        .takeWhile((i) => i is Map && _pinnedBookIds.contains(i['id']))
        .length;
    final rest = items.sublist(pinned)
      ..sort((a, b) => _isAscending
          ? label(a).compareTo(label(b))
          : label(b).compareTo(label(a)));
    return [...items.take(pinned), ...rest];
  }

  bool _seriesExpanded(int seriesId) =>
      _expandedSeries.contains(seriesId) ||
      _selectionMode ||
      (_isSearching && _searchController.text.trim().isNotEmpty);

  void _clearSelection() {
    setState(() {
      _selectionMode = false;
      _selectedBookIds.clear();
    });
  }

  void _togglePin(int bookId) {
    setState(() {
      if (_pinnedBookIds.contains(bookId)) {
        _pinnedBookIds.remove(bookId);
      } else {
        _pinnedBookIds.add(bookId);
      }
      _filteredBooks = _sortAndFilterBooks();
    });
    widget.settingsViewModel.setPinnedBookIds(_pinnedBookIds.toList());
  }

  void _pinSelectedBooks() {
    setState(() {
      for (final id in _selectedBookIds) {
        if (_pinnedBookIds.contains(id)) {
          _pinnedBookIds.remove(id);
        } else {
          _pinnedBookIds.add(id);
        }
      }
      _filteredBooks = _sortAndFilterBooks();
    });
    widget.settingsViewModel.setPinnedBookIds(_pinnedBookIds.toList());
    _clearSelection();
  }

  Future<void> _tagSelectedBooks() async {
    final updatedCount = await showBulkTagSheet(
      context: context,
      selectedBookIds: _selectedBookIds.toList(),
      tagRepository: _tagRepository,
    );

    if (updatedCount == null || updatedCount == 0 || !mounted) return;

    await _refreshTags();

    if (!mounted) return;

    final bookWord = updatedCount == 1 ? 'book' : 'books';
    AppSnackbar.show('Tags updated for $updatedCount $bookWord');

    _clearSelection();
  }

  /// Puts the selection into one series, in the order the books were tapped.
  Future<void> _addSelectedToSeries() async {
    final byId = {for (final b in widget.books) b['id'] as int: b};
    final books = [
      for (final id in _selectedBookIds)
        if (byId[id] != null) byId[id]!,
    ];
    final added = await showBulkSeriesSheet(context: context, books: books);
    if (added == null || added == 0 || !mounted) return;
    AppSnackbar.show('Added $added ${added == 1 ? 'book' : 'books'} to series');
    _clearSelection();
  }

  Future<void> _refreshTags() async {
    await _loadAvailableTags();
    await _loadAllBookTags();
    // The reads can outlive the page (a restart, or leaving mid-load).
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _loadAllBookTags() async {
    _bookTagsCache = await _tagRepository.getAllBookTags();
  }

  void _toggleView(String newView) {
    setState(() {
      _libraryBookView = newView;
    });
    widget.settingsViewModel.setLibraryBookView(_libraryBookView);
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _filteredBooks = _sortAndFilterBooks();
      }
    });
  }

  void _searchBooks() {
    setState(() {
      // Matches keep the chosen sort, pinned books first, like the full list.
      final matches = _filter
          .apply(widget.books, _bookTagsCache)
          .where(_matchesSearch)
          .toList();
      _filteredBooks = LibraryFilter.sort(
          matches, _selectedSortOption, _isAscending, _pinnedBookIds);
    });
  }

  /// Offers to link books whose titles name a series, after review.
  Future<void> _findSeriesInTitles() async {
    if (booksWithSeriesInTitle(widget.books).isEmpty) {
      AppSnackbar.show('No series found in your book titles');
      return;
    }
    final linked =
        await showSeriesDetectSheet(context: context, books: widget.books);
    if (linked == null || linked == 0 || !mounted) return;
    AppSnackbar.show(
      'Linked $linked ${linked == 1 ? 'book' : 'books'} to series',
    );
  }

  void _navigateToPlannerPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => const PlannerPage(),
      ),
    );
  }

  void _navigateToHealthPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => LibraryHealthPage(
          settingsViewModel: widget.settingsViewModel,
        ),
      ),
    );
  }

  /// The planner's queue, closing the Currently Reading shelf: what comes
  /// after these books. Left out while searching or selecting, when the list
  /// is being worked through rather than read. The bottom padding clears the
  /// add button.
  Widget? _upNext(BuildContext context) {
    if (_selectedShelfId != Shelf.currentlyReading ||
        _isSearching ||
        _selectionMode) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 88),
      child: UpNextSection(
        books: widget.books,
        onOpenBook: (book) => _openBookPage(context, book),
        onOpenPlanner: _navigateToPlannerPage,
      ),
    );
  }

  /// Nothing to search, sort or share: the page's buttons are greyed out, all
  /// but the one that adds a book.
  bool get _noBooks => widget.booksLoaded && widget.books.isEmpty;

  void _addFirstBook() {
    AnalyticsService.instance.firstBookStarted('library');
    addFirstBook(
      context,
      settingsViewModel: widget.settingsViewModel,
      onChanged: () {
        widget.refreshBooks();
        _refreshTags();
      },
    );
  }

  void _importFirstBooks() {
    AnalyticsService.instance.firstBookStarted('import');
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        settings: FullWidthPage.settings,
        builder: (_) => ImportExportPage(service: widget.importExportService),
      ),
    );
  }

  void _navigateToAddBookPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (context) => BookSearchSheet(
          settingsViewModel: widget.settingsViewModel,
          onSave: (book) async {
            widget.refreshBooks();
          },
        ),
      ),
    );
  }

  void _navigateToEditBookPage(Map<String, dynamic>? book) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (context) => BookFormPage(
          onSave: (updatedBook) async {
            widget.refreshBooks();
          },
          settingsViewModel: widget.settingsViewModel,
          book: book,
        ),
      ),
    );
    await _refreshTags();
  }

  void _navigateToAddSessionPage(Map<String, dynamic> book) async {
    final finishedBook = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (context) => SessionFormPage(
          availableBooks: widget.books,
          book: book,
          onSave: () {
            widget.refreshSessions();
            widget.refreshBooks();
          },
          settingsViewModel: widget.settingsViewModel,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
        ),
      ),
    );

    if (finishedBook != null && mounted) {
      await afterFinishingBook(
        context: context,
        book: finishedBook,
        bookRepository: widget.bookRepository,
        settingsViewModel: widget.settingsViewModel,
      );
      if (mounted) widget.refreshBooks();
    }
  }

  void _confirmDelete(int bookId) {
    final pageContext = context;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Book'),
        content: const Text(
          'The book and its sessions can be recovered for 30 days from '
          'Settings → Data → Recently Deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () async {
              await deleteBooksWithUndo(widget.bookRepository, [bookId]);
              widget.refreshBooks();
              if (dialogContext.mounted && pageContext.mounted) {
                Navigator.pop(dialogContext);
                Navigator.pop(pageContext);
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _openBookPage(BuildContext context, Map<String, dynamic> book) async {
    openBookDetail(
      context,
      book,
      navigateToEditBookPage: _navigateToEditBookPage,
      navigateToAddSessionPage: _navigateToAddSessionPage,
      confirmDelete: _confirmDelete,
      tagRepository: _tagRepository,
      bookRepository: widget.bookRepository,
      settingsViewModel: widget.settingsViewModel,
      refreshCallback: () {
        widget.refreshBooks();
        _refreshTags();
      },
      isPinned: _pinnedBookIds.contains(book['id']),
      onTogglePin: _togglePin,
      isPinnedFor: (id) => _pinnedBookIds.contains(id),
    );
  }

  /// The filter [o] describes, on the current shelf.
  LibraryFilter _filterFor(SortFilterOptions o) => LibraryFilter(
        bookTypes: o.bookTypes,
        favoritesOnly: o.isFavorite,
        reviewedOnly: o.isReviewed,
        shelfId: _selectedShelfId,
        seriesOnly: o.seriesOnly,
        coverFilter: o.coverFilter,
        openLibraryFilter: o.openLibraryFilter,
        finishedYears: o.finishedYears,
        tags: o.tags,
        tagMode: o.tagFilterMode,
        rating: o.rating,
        pages: o.pages,
        listening: o.listening,
      );

  LibraryFilter get _filter => _filterFor(_currentOptions);

  /// Whether [book] matches what's typed in the search bar, if anything.
  bool _matchesSearch(Map<String, dynamic> book) {
    if (!_isSearching) return true;
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    bool has(String key) =>
        (book[key] as String? ?? '').toLowerCase().contains(query);
    return has('title') || has('author') || has('series_name');
  }

  /// The books [o] would leave on screen — for the filter sheet's live count
  /// and the bars over its sliders, so the result is known before the sheet
  /// closes.
  List<Map<String, dynamic>> _booksFor(SortFilterOptions o) => _filterFor(o)
      .apply(widget.books, _bookTagsCache)
      .where(_matchesSearch)
      .toList();

  /// The library with the current filters and sort applied.
  List<Map<String, dynamic>> _sortAndFilterBooks() => LibraryFilter.sort(
        _filter.apply(widget.books, _bookTagsCache),
        _selectedSortOption,
        _isAscending,
        _pinnedBookIds,
      );

  List<String> _extractBookTags(Map<String, dynamic> book) =>
      _bookTagsCache[book['id'] as int] ?? [];

  SortFilterOptions get _currentOptions => SortFilterOptions(
        sortOption: _selectedSortOption,
        isAscending: _isAscending,
        bookTypes: _selectedBookTypes,
        isFavorite: _isFavorite,
        finishedYears: _selectedFinishedYears,
        tags: _selectedTags,
        tagFilterMode: _selectedTagFilterMode,
        isReviewed: _isReviewed,
        view: _libraryBookView,
        groupSeries: _groupSeries,
        seriesOnly: _seriesOnly,
        coverFilter: _coverFilter,
        openLibraryFilter: _openLibraryFilter,
        rating: _rating,
        pages: _pages,
        listening: _listening,
      );

  /// Whether anything in the filter sheet is narrowing the list. The shelf
  /// chip has its own strip, so it isn't counted.
  bool get _hasActiveFilters => _currentOptions.activeFilterCount > 0;

  /// The current shelf's sort: as the reader left it, or the shelf's default
  /// — Finished by date finished, Want to Read by date added, and so on.
  void _loadShelfSort() {
    final (option, ascending) =
        widget.settingsViewModel.libraryShelfSort(_selectedShelfId) ??
            LibraryFilter.defaultSort(_selectedShelfId);
    _selectedSortOption = option;
    _isAscending = ascending;
  }

  /// The formats on the current shelf, by name.
  Set<String> get _shelfFormats => {
        for (final book in widget.books)
          if (_selectedShelfId == null || book['shelf_id'] == _selectedShelfId)
            ?LibraryFilter.bookTypeNames[book['book_type_id']],
      };

  /// Puts [options] in force, refilters, and remembers them for next time —
  /// the sort for this shelf only, the filters for every shelf.
  void _applyOptions(SortFilterOptions options) {
    // Saved only when changed, so a shelf the reader never re-sorted keeps
    // following its default.
    if (options.sortOption != _selectedSortOption ||
        options.isAscending != _isAscending) {
      widget.settingsViewModel.setLibraryShelfSort(
          _selectedShelfId, options.sortOption, options.isAscending);
    }
    setState(() {
      _selectedSortOption = options.sortOption;
      _isAscending = options.isAscending;
      _selectedBookTypes = options.bookTypes;
      _isFavorite = options.isFavorite;
      _selectedFinishedYears = options.finishedYears;
      _selectedTags = options.tags;
      _selectedTagFilterMode = options.tagFilterMode;
      _isReviewed = options.isReviewed;
      _groupSeries = options.groupSeries;
      _seriesOnly = options.seriesOnly;
      _coverFilter = options.coverFilter;
      _openLibraryFilter = options.openLibraryFilter;
      _rating = options.rating;
      _pages = options.pages;
      _listening = options.listening;
    });
    _searchBooks();
    if (options.view != _libraryBookView) _toggleView(options.view);
    final settings = widget.settingsViewModel;
    settings.setLibraryBookTypeFilter(_selectedBookTypes);
    settings.setLibraryIsFavorite(_isFavorite);
    settings.setLibraryFinishedYearFilter(_selectedFinishedYears);
    settings.setLibraryTagFilterMode(_selectedTagFilterMode);
    settings.setLibraryReviewed(_isReviewed);
    settings.setLibraryGroupSeries(_groupSeries);
    settings.setLibrarySeriesOnly(_seriesOnly);
    settings.setLibraryCoverFilter(_coverFilter);
    settings.setLibraryOpenLibraryFilter(_openLibraryFilter);
    settings.setLibraryRatingFilter(_rating);
    settings.setLibraryPagesFilter(_pages);
    settings.setLibraryListeningFilter(_listening);
  }

  /// Each active filter as a chip that takes just that one off, in the
  /// order the sheet lists them and by the same names.
  List<ActiveFilter> get _activeFilters {
    final o = _currentOptions;
    void apply(SortFilterOptions next) => _applyOptions(next);
    List<String> without(List<String> list, String item) =>
        [...list]..remove(item);
    return [
      if (o.isFavorite)
        ActiveFilter('Favorites',
            onRemove: () => apply(o.copyWith(isFavorite: false))),
      if (o.isReviewed)
        ActiveFilter('Reviewed',
            onRemove: () => apply(o.copyWith(isReviewed: false))),
      if (o.seriesOnly)
        ActiveFilter('In a series',
            onRemove: () => apply(o.copyWith(seriesOnly: false))),
      for (final year in o.finishedYears)
        ActiveFilter('Finished $year',
            onRemove: () => apply(
                o.copyWith(finishedYears: without(o.finishedYears, year)))),
      for (final type in o.bookTypes)
        ActiveFilter(type,
            onRemove: () =>
                apply(o.copyWith(bookTypes: without(o.bookTypes, type)))),
      for (final tag in o.tags)
        ActiveFilter(o.tagFilterMode == 'exclude' ? 'Not $tag' : tag,
            onRemove: () => apply(o.copyWith(tags: without(o.tags, tag)))),
      // The measures in the words the sheet's headings use: "4★+", "200–400
      // pages", "8+ hours", "No rating".
      if (ratingMeasure.readout(o.rating) case final label?)
        ActiveFilter(label,
            onRemove: () => apply(o.copyWith(rating: MeasureRange.any))),
      if (pagesMeasure.readout(o.pages) case final label?)
        ActiveFilter(label,
            onRemove: () => apply(o.copyWith(pages: MeasureRange.any))),
      if (listeningMeasure.readout(o.listening) case final label?)
        ActiveFilter(label,
            onRemove: () => apply(o.copyWith(listening: MeasureRange.any))),
      if (o.coverFilter != 'all')
        ActiveFilter(o.coverFilter == 'with' ? 'Has cover' : 'No cover',
            onRemove: () => apply(o.copyWith(coverFilter: 'all'))),
      if (o.openLibraryFilter != 'all')
        ActiveFilter(
            o.openLibraryFilter == 'linked' ? 'Linked' : 'Not linked',
            onRemove: () => apply(o.copyWith(openLibraryFilter: 'all'))),
    ];
  }

  /// Takes off every filter, keeping the sort and series grouping.
  void _clearFilters() => _applyOptions(_currentOptions.cleared());

  /// What the filters narrow: the selected shelf, or the whole library.
  String get _scopeLabel {
    if (_selectedShelfId == null) return 'All books';
    for (final shelf in _shelves) {
      if (shelf['id'] == _selectedShelfId) {
        return shelf['name'] as String? ?? 'This shelf';
      }
    }
    return 'This shelf';
  }

  /// Every tag, the ones most used on the current shelf first — the order
  /// the filter sheet offers them in, so the likely picks come first.
  List<String> get _tagsByUse {
    final uses = <String, int>{};
    for (final book in widget.books) {
      if (_selectedShelfId != null && book['shelf_id'] != _selectedShelfId) {
        continue;
      }
      for (final tag in _bookTagsCache[book['id'] as int] ?? const <String>[]) {
        uses[tag] = (uses[tag] ?? 0) + 1;
      }
    }
    return [..._availableTags]..sort((a, b) {
        final byUse = (uses[b] ?? 0).compareTo(uses[a] ?? 0);
        return byUse != 0 ? byUse : a.toLowerCase().compareTo(b.toLowerCase());
      });
  }

  void _showSortFilterModal() {
    SortFilterPopup.show(
      context: context,
      currentOptions: _currentOptions,
      onOptionsChange: (options) {
        // Counted when the filters in force change to a set that has some,
        // for which filters are worth keeping at the top of the sheet.
        final before = _currentOptions.activeKinds.join(',');
        _applyOptions(options);
        final kinds = options.activeKinds;
        if (kinds.isNotEmpty && kinds.join(',') != before) {
          AnalyticsService.instance.libraryFiltered(kinds);
        }
      },
      availableYears: LibraryFilter.finishedYearsOf(widget.books),
      settingsViewModel: widget.settingsViewModel,
      availableTags: _tagsByUse,
      booksFor: _booksFor,
      scopeLabel: _scopeLabel,
      shelfFormats: _shelfFormats,
      defaultSortOption: LibraryFilter.defaultSort(_selectedShelfId).$1,
      shelfId: _selectedShelfId,
    );
  }

  Future<void> _loadAvailableTags() async {
    try {
      final tags = await _tagRepository.getAllTags();
      if (!mounted) return;
      setState(() {
        _availableTags = tags.map((tag) => tag.name).toList();
      });
    } catch (e) {
      if (kDebugMode) {
        print('Error loading tags: $e');
      }
    }
  }

  /// What the list is, to whoever it is sent to: its shelf, or [whole] with
  /// none picked.
  String _shareHeader(String whole) {
    if (_selectedShelfId != null) {
      final shelf = _shelves.firstWhere(
        (s) => s['id'] == _selectedShelfId,
        orElse: () => const {},
      );
      final name = shelf['name'] as String?;
      if (name != null && name.isNotEmpty) return name;
    }
    return whole;
  }

  Future<void> _shareLibraryAsImage() async {
    if (_filteredBooks.isEmpty) {
      AppSnackbar.show('No books to share');
      return;
    }
    await openLibraryShare(context, title: _shareHeader('My library'), books: _filteredBooks);
  }

  Future<void> _shareLibraryAsText() async {
    if (_filteredBooks.isEmpty) {
      AppSnackbar.show('No books to share');
      return;
    }

    final count = _filteredBooks.length;
    final bookWord = count == 1 ? 'book' : 'books';

    final header = _shareHeader('My Reading List');

    final bullets = _filteredBooks.map((book) {
      final title = (book['title'] as String? ?? '').trim();
      final author = (book['author'] as String? ?? '').trim();
      return author.isEmpty ? '• $title' : '• $title — $author';
    }).join('\n');

    final text = '$header ($count $bookWord)\n\n$bullets\n\nShared from ReadStats';

    AnalyticsService.instance.shared('library_list');
    await SharePlus.instance.share(ShareParams(text: text));
  }

  Future<void> _deleteSelectedBooks() async {
    final count = _selectedBookIds.length;
    if (!await confirmDeleteBooks(context, count) || !mounted) return;

    await deleteBooksWithUndo(
        widget.bookRepository, _selectedBookIds.toList());

    widget.refreshBooks();
    _clearSelection();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = widget.settingsViewModel.accentColorNotifier.value;
    // A tablet gets Material's wider margins and gaps, and as many columns
    // of covers as fit at about a phone's size.
    final tablet = MediaQuery.sizeOf(context).width >= WindowWidth.medium;
    final margin = tablet ? 16.0 : 8.0;
    final gap = tablet ? 16.0 : 12.0;
    // Rows read best at a page's width, or in two such columns on a tablet
    // wide enough: the shelves and count above them keep to the same width.
    final pairs = _libraryBookView != "grid" && PageFrame.twoColumns(context);
    final rowsMax = pairs
        ? PageFrame.maxTwoColumnWidth
        : PageFrame.maxPageWidth;
    final rowsWidth = rowsMax + 2 * margin;
    final side = _libraryBookView == "grid"
        ? 0.0
        : PageFrame.gutter(context, maxWidth: rowsWidth);

    return Scaffold(
      appBar: GutteredAppBar(
        maxWidth: _libraryBookView == "grid" ? double.infinity : rowsWidth,
        child: AppBar(
        title: _selectionMode
            ? Text("${_selectedBookIds.length} selected")
            : _isSearching
            ? TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search your library',
            border: InputBorder.none,
            hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          autofocus: true,
          style: TextStyle(color: theme.colorScheme.onSurface),
        )
            : Text(
                'Library',
                style: theme.textTheme.titleLarge,
              ),
        leading: _selectionMode
            ? IconButton(
          icon: const Icon(Icons.close),
          onPressed: _clearSelection,
        )
            : null,
        backgroundColor: _isSearching
            ? theme.colorScheme.surfaceContainerHighest
            : theme.scaffoldBackgroundColor,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 40,
        actions: _selectionMode
            ? null
            : [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            tooltip: _isSearching ? 'Close search' : 'Search',
            onPressed: _noBooks ? null : _toggleSearch,
          ),
          // Layout, sort and filters: how the books are shown.
          IconButton(
            icon: Badge(
              isLabelVisible: _hasActiveFilters,
              smallSize: 8,
              backgroundColor: theme.colorScheme.primary,
              child: const Icon(Icons.tune),
            ),
            tooltip: 'View',
            onPressed: _noBooks ? null : _showSortFilterModal,
          ),
          LibraryMenu(
            enabled: !_noBooks,
            onSelected: (action) => switch (action) {
              LibraryMenuAction.planner => _navigateToPlannerPage(),
              LibraryMenuAction.health => _navigateToHealthPage(),
              LibraryMenuAction.shareImage => _shareLibraryAsImage(),
              LibraryMenuAction.shareText => _shareLibraryAsText(),
              LibraryMenuAction.findSeries => _findSeriesInTitles(),
            },
          ),
        ],
      ),
      ),
      body: _noBooks
                    ? EmptyLibrary(
                        onImport: _importFirstBooks,
                        onDemo: () => loadDemoLibrary(
                          context,
                          widget.importExportService,
                        ),
                      )
                    : !widget.booksLoaded
                    ? const SizedBox.shrink()
                    : NotificationListener<ScrollNotification>(
                  onNotification: _onBodyScroll,
                  child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: margin),
                  child: Column(
                    children: [
                      // Shelf filter chips
                      const SizedBox(height: 4),
                      // Lined up with the rows, which scroll from the
                      // margins either side of them.
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        child: ShelfChips(
                        shelves: _shelves,
                        selectedShelfId: _selectedShelfId,
                        selectedKey: _selectedShelfChipKey,
                        onSelected: (id) {
                          setState(() {
                            _selectedShelfId = id;
                            _loadShelfSort();
                          });
                          _searchBooks();
                          widget.settingsViewModel.setLibraryShelfFilter(_selectedShelfId);
                          WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelectedChip());
                        },
                      ),
                      ),
                      const SizedBox(height: 4),
                      // The filters in force sit beside the count they
                      // explain, so a shorter list is never a mystery.
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: side),
                        child: Row(
                        children: [
                          Expanded(
                            child: _hasActiveFilters
                                ? ActiveFilterChips(
                                    filters: _activeFilters,
                                    onClearAll: _clearFilters,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_filteredBooks.length}/${widget.books.length}',
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                      ),
                      if (_selectedShelfId == Shelf.wantToRead) ...[
                        const SizedBox(height: 8),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: side),
                          child: PlannerBanner(onTap: _navigateToPlannerPage),
                        ),
                        const SizedBox(height: 8),
                      ],
                      // Break out of the body's 8px horizontal padding so the
                      // hairline spans the full screen width like the bottom nav.
                      SizedBox(
                        height: .5,
                        child: OverflowBox(
                          minWidth: MediaQuery.of(context).size.width,
                          maxWidth: MediaQuery.of(context).size.width,
                          child: Divider(
                            height: .5,
                            thickness: .25,
                            color: theme.dividerColor
                                .withAlpha((128 * _filterDividerOpacity).round()),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _filteredBooks.isEmpty
                            ? Column(
                                children: [
                                  Expanded(
                                    child: NoMatchingBooks(
                                      searching: _isSearching,
                                      shelfEmpty: _selectedShelfId != null &&
                                          !_isSearching &&
                                          !_hasActiveFilters,
                                    ),
                                  ),
                                  // Nothing being read: what's queued is
                                  // the obvious next step.
                                  ?_upNext(context),
                                ],
                              )
                            : Builder(builder: (context) {
                          final items = _libraryItems();
                          final upNext = _upNext(context);
                          // Each series in full — the strip and counts cover
                          // the whole series, not just what's on screen.
                          final allBySeries =
                              SeriesProgress.bySeries(widget.books);
                          SeriesProgress seriesProgress(int id) =>
                              SeriesProgress.from(
                                  id, allBySeries[id] ?? const [],
                                  placeholders: _placeholders[id] ?? const [],
                                  order: _orderOf(id));
                          Widget rowFor(Object item) {
                              if (item is _SeriesGroup) {
                                final id = item.seriesId;
                                return SeriesRow(
                                  key: ValueKey('series-$id'),
                                  progress: seriesProgress(id),
                                  books: item.books,
                                  expanded: _seriesExpanded(id),
                                  onToggle: () => setState(() {
                                    if (!_expandedSeries.remove(id)) {
                                      _expandedSeries.add(id);
                                    }
                                  }),
                                  onOpen: () => _selectionMode
                                      ? _toggleGroupSelection(item.books)
                                      : _openSeries(id),
                                  onLongPress: () =>
                                      _startGroupSelection(item.books),
                                  onBookTap: (b) => _selectionMode
                                      ? _toggleSelection(b['id'] as int)
                                      : _openBookPage(context, b),
                                  onBookLongPress: (b) =>
                                      _startSelection(b['id'] as int),
                                  isSelected: _selectedBookIds.contains,
                                  selectionColor: theme.colorScheme.primary,
                                  showStars: widget.settingsViewModel
                                          .defaultRatingStyleNotifier.value ==
                                      0,
                                );
                              }
                              final book = item as Map<String, dynamic>;
                              final isSelected = _selectedBookIds.contains(book['id']);
                              return GestureDetector(
                                onLongPress: () => _startSelection(book['id']),
                                child: BookRow(
                                  book: book,
                                  showStars: widget.settingsViewModel
                                      .defaultRatingStyleNotifier.value ==
                                      0,
                                  tags: _extractBookTags(book),
                                  isSelected: isSelected,
                                  selectionColor: theme.colorScheme.primary,
                                  isPinned: _pinnedBookIds.contains(book['id']),
                                  onTap: () {
                                    if (_selectionMode) {
                                      _toggleSelection(book['id']);
                                    } else {
                                      _openBookPage(context, book);
                                    }
                                  },
                                ),
                              );
                          }

                          return LayoutBuilder(builder: (context, box) {
                          // Rows read best at a page's width, centred.
                          final rowGutter = math.max(
                              0.0, (box.maxWidth - rowsMax) / 2);
                          return Scrollbar(
                          child: _libraryBookView == "grid"
                              ? CustomScrollView(
                            slivers: [
                            SliverPadding(
                            // Tiles have no margin, so the cell is exactly
                            // the 2:3 cover shape and covers aren't cropped.
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                            sliver: SliverGrid.builder(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: math.max(
                                  3, (box.maxWidth - 8 + gap) ~/ (124 + gap)),
                              childAspectRatio: 2 / 3,
                              crossAxisSpacing: gap,
                              mainAxisSpacing: gap,
                            ),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index];
                              if (item is _SeriesGroup) {
                                return SeriesGridTile(
                                  progress: seriesProgress(item.seriesId),
                                  books: item.books,
                                  selected: item.books.every(
                                      (b) => _selectedBookIds.contains(b['id'])),
                                  selectionColor: theme.colorScheme.primary,
                                  onTap: () => _selectionMode
                                      ? _toggleGroupSelection(item.books)
                                      : _openSeries(item.seriesId),
                                  onLongPress: () =>
                                      _startGroupSelection(item.books),
                                );
                              }
                              final book = item as Map<String, dynamic>;
                              return GestureDetector(
                                onLongPress: () => _startSelection(book['id']),
                                child: BookGridItem(
                                  book: book,
                                  onTap: () {
                                    if (_selectionMode) {
                                      _toggleSelection(book['id']);
                                    } else {
                                      _openBookPage(context, book);
                                    }
                                  },
                                  isPinned: _pinnedBookIds.contains(book['id']),
                                  isSelected: _selectedBookIds.contains(book['id']),
                                  selectionMode: _selectionMode,
                                  selectionColor: theme.colorScheme.primary,
                                ),
                              );
                            },
                            ),
                            ),
                            if (upNext != null)
                              SliverPadding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 4 + rowGutter),
                                sliver: SliverToBoxAdapter(child: upNext),
                              ),
                            ],
                          )
                              : ListView.builder(
                            padding: EdgeInsets.symmetric(horizontal: rowGutter),
                            itemCount: (pairs ? (items.length + 1) ~/ 2 : items.length) +
                                (upNext != null ? 1 : 0),
                            itemBuilder: (context, index) {
                              final rows = pairs ? (items.length + 1) ~/ 2 : items.length;
                              if (index == rows) return upNext;
                              if (!pairs) return rowFor(items[index]);
                              // Two to a line, left to right in the sort.
                              final both = items.skip(index * 2).take(2).toList();
                              return RowPair(
                                equalHeights: !both.any((item) =>
                                    item is _SeriesGroup &&
                                    _seriesExpanded(item.seriesId)),
                                children: [for (final item in both) rowFor(item)],
                              );
                            },
                          ),
                        );
                        });
                        }),
                      ),
                    ],
                  ),
                ),
                ),
      floatingActionButton: _selectionMode

          ? SelectionActions(
              accentColor: accentColor,
              onDelete: _deleteSelectedBooks,
              onPin: _pinSelectedBooks,
              onAddToSeries: _addSelectedToSeries,
              onTag: _tagSelectedBooks,
            )
          : PulseRings(
              active: _noBooks,
              color: accentColor,
              child: FloatingActionButton(
                heroTag: 'add',
                tooltip: 'Add book',
                backgroundColor: accentColor,
                onPressed: _noBooks ? _addFirstBook : _navigateToAddBookPage,
                child: Icon(Icons.add, color: theme.colorScheme.onPrimary),
              ),
            ),
    );
  }
}
/// A series' books as one Library entry — those that passed the filters, in
/// series order.
class _SeriesGroup {
  final int seriesId;
  final List<Map<String, dynamic>> books;

  const _SeriesGroup(this.seriesId, this.books);
}
