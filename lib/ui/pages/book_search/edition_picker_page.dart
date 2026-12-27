import 'dart:async';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/ui/pages/book_search/barcode_scanner_page.dart';
import 'package:read_stats/ui/pages/book_search/owned_books.dart';
import 'package:read_stats/ui/pages/book_search/widgets/owned_section.dart';
import 'package:read_stats/ui/pages/book_search/widgets/search_field.dart';
import 'package:read_stats/ui/pages/book_search/widgets/search_result_tile.dart';
import 'package:read_stats/ui/pages/book_search/widgets/step_heading.dart';
import 'package:read_stats/ui/widgets/edition_completeness.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The edition the reader picked, and the work it belongs to. A null
/// [edition] is the reader passing on the question: the book as the search
/// found it, no edition in particular.
typedef EditionChoice = ({BookEdition? edition, String? workKey});

/// An edition in the list, which unlike an [EditionChoice] always is one.
typedef _Listed = ({BookEdition edition, String? workKey});

/// Full-screen picker for which edition of a book the reader has. The book
/// itself is settled, and stays at the top to say so; under it are the
/// editions Open Library lists for the work, narrowed by cover, format and
/// language, or found outright by the ISBN on the reader's copy. Returns an
/// [EditionChoice] via [Navigator.pop], or null if dismissed — unless
/// [onChosen] takes it.
///
/// A work can have thousands of editions, which Open Library returns a page
/// at a time in no useful order and can't filter. So the filters here work
/// on what has been loaded so far, and say how much that is; the ISBN is the
/// sure way to one edition.
class EditionPickerPage extends StatefulWidget {
  /// The work whose editions to list, e.g. "/works/OL66554W".
  final String? workKey;

  /// The ISBN the book has now. Marks that edition in the list, and finds
  /// the work when [workKey] isn't known.
  final String? isbn;

  /// The book as the search found it, when the picker is the step between
  /// choosing a book and filling in its form. A button along the bottom goes
  /// on with it, so a reader who doesn't mind which is one tap from the form.
  final BookSearchResult? general;

  /// Takes the choice in place of [Navigator.pop], leaving this page open
  /// under whatever comes next, for the reader to come back to and choose
  /// again.
  final ValueChanged<EditionChoice>? onChosen;

  /// With [general], what the reader already has: their copies of this book
  /// come first, and open with [onOpenBook].
  final ValueListenable<OwnedBooks>? library;
  final ValueChanged<Book>? onOpenBook;

  /// The book's title and author, which find the work when neither
  /// [workKey] nor [isbn] does — a book typed in by hand.
  final String? title;
  final String? author;

  const EditionPickerPage({
    super.key,
    this.workKey,
    this.isbn,
    this.general,
    this.onChosen,
    this.library,
    this.onOpenBook,
    this.title,
    this.author,
  });

  @override
  State<EditionPickerPage> createState() => _EditionPickerPageState();
}

class _EditionPickerPageState extends State<EditionPickerPage> {
  final TextEditingController _filterController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String? _workKey;
  String? _currentIsbn;
  final List<BookEdition> _editions = [];
  int _total = 0;
  int _offset = 0;
  bool _hasMore = true;
  // Finding the work from the book's ISBN, before any editions can load.
  bool _starting = false;
  bool _loadingMore = false;
  String? _error;

  // Pages fetched in a row without the reader asking, to fill a screen the
  // filters left short. Capped: a filter nothing matches would otherwise
  // walk through every edition of the work.
  int _autoLoads = 0;
  static const _maxAutoLoads = 3;

  bool _withCover = true;
  int? _format;

  /// The language the reader last chose, English until they choose; null is
  /// any language. Remembered, so a reader of another language picks it once.
  String? _language = 'eng';
  static const _languageKey = 'editionLanguage';

  // The edition the book has now, looked up by its ISBN so it can head the
  // list even when it's thousands deep among the pages.
  _Listed? _currentEdition;

  // An ISBN typed or scanned into the filter is looked up directly, since
  // the edition may be thousands deep in the list.
  String? _isbnQuery;
  bool _isbnLooking = false;
  _Listed? _isbnMatch;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('edition_picker');
    widget.library?.addListener(_onLibraryChanged);
    _workKey = widget.workKey;
    _currentIsbn = widget.isbn == null
        ? null
        : BookSearchService.asIsbn(widget.isbn!);
    _starting = _workKey == null && (_currentIsbn != null || _canFindByName);
    _scrollController.addListener(_onScroll);
    _loadLanguage();
    _start();
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || !prefs.containsKey(_languageKey)) return;
    final code = prefs.getString(_languageKey) ?? '';
    _setFilter(() => _language = code.isEmpty ? null : code);
  }

  /// '' is any language.
  Future<void> _chooseLanguage(String code) async {
    _setFilter(() => _language = code.isEmpty ? null : code);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, code);
  }

  /// The language filter in effect: the chosen one, unless no edition loaded
  /// so far is in it — a book never published in English still lists.
  String? get _activeLanguage {
    final language = _language;
    if (language == null) return null;
    return _editions.any((e) => e.language == language) ? language : null;
  }

  void _onLibraryChanged() => setState(() {});

  /// The copies of this book the reader already has.
  List<Book> get _owned {
    final general = widget.general;
    if (general == null) return const [];
    return widget.library?.value.copiesOf(general) ?? const [];
  }

  @override
  void dispose() {
    widget.library?.removeListener(_onLibraryChanged);
    _filterController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool get _canFindByName =>
      (widget.title?.trim().isNotEmpty ?? false) &&
      (widget.author?.trim().isNotEmpty ?? false);

  /// Loads the first editions, finding the work from the book's ISBN — or,
  /// failing that, its title and author — first when it isn't known. Also
  /// what "Try Again" runs.
  Future<void> _start() async {
    if (_workKey == null && (_currentIsbn != null || _canFindByName)) {
      if (!_starting) {
        setState(() {
          _starting = true;
          _error = null;
        });
      }
      if (_currentIsbn != null) {
        try {
          final found = await BookSearchService.editionByIsbn(_currentIsbn!);
          _workKey = found?.workKey;
          _currentEdition = found;
        } on BookSearchException catch (e) {
          _error = e.message;
        }
      }
      if (_workKey == null && _error == null && _canFindByName) {
        _workKey = await BookSearchService.findWorkKey(
          widget.title!.trim(),
          widget.author!.trim(),
        );
      }
      if (!mounted) return;
      setState(() => _starting = false);
    } else if (_currentIsbn != null && _currentEdition == null) {
      unawaited(_lookUpCurrent());
    }
    await _loadMore();
  }

  /// Finds the book's current edition alongside the first page. Offline, the
  /// list still marks it if it loads.
  Future<void> _lookUpCurrent() async {
    try {
      final found = await BookSearchService.editionByIsbn(_currentIsbn!);
      if (!mounted || found == null) return;
      setState(() => _currentEdition = found);
    } on BookSearchException {
      // Not worth a message: it only moves a row to the top.
    }
  }

  void _onScroll() {
    if (_error != null) return; // retried from the footer, not by scrolling
    if (_scrollController.position.extentAfter < 300) {
      _autoLoads = 0;
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    final workKey = _workKey;
    if (workKey == null || _loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _error = null;
    });
    try {
      final page = await BookSearchService.editions(workKey, offset: _offset);
      if (!mounted) return;
      setState(() {
        _editions.addAll(_ordered(page.editions));
        _total = page.total;
        _offset += page.fetched;
        _hasMore = page.fetched > 0 && _offset < page.total;
        _loadingMore = false;
      });
      _fillIfShort();
    } on BookSearchException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loadingMore = false;
      });
    }
  }

  /// One page of editions in the order worth reading them: by language (see
  /// [BookEdition.languageRank]), then paperback, hardback, audiobook, eBook,
  /// then any other format; otherwise as Open Library sent them.
  ///
  /// Each page is ordered as it arrives and goes on the end, so loading more
  /// never moves what is already on screen.
  static List<BookEdition> _ordered(List<BookEdition> page) {
    const formatRank = {
      BookType.paperback: 0,
      BookType.hardback: 1,
      BookType.audiobook: 2,
      BookType.ebook: 3,
    };
    final indexed = page.indexed.toList()
      ..sort((a, b) {
        final ea = a.$2, eb = b.$2;
        final byLanguage = BookEdition.languageRank(ea.language)
            .compareTo(BookEdition.languageRank(eb.language));
        if (byLanguage != 0) return byLanguage;
        final byFormat = (formatRank[ea.bookTypeId] ?? 4)
            .compareTo(formatRank[eb.bookTypeId] ?? 4);
        if (byFormat != 0) return byFormat;
        return a.$1.compareTo(b.$1); // List.sort isn't stable.
      });
    return [for (final (_, edition) in indexed) edition];
  }

  /// Loads another page when what matches doesn't fill the screen, since a
  /// list that can't scroll never asks for more on its own.
  void _fillIfShort() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasMore || _loadingMore || _error != null) return;
      if (_isbnQuery != null || _autoLoads >= _maxAutoLoads) return;
      if (!_scrollController.hasClients) return;
      if (_scrollController.position.maxScrollExtent > 0) return;
      _autoLoads++;
      _loadMore();
    });
  }

  void _setFilter(VoidCallback change) {
    setState(change);
    _autoLoads = 0;
    _fillIfShort();
  }

  void _onFilterChanged() {
    final isbn = BookSearchService.asIsbn(_filterController.text);
    if (isbn != _isbnQuery) {
      _isbnQuery = isbn;
      _isbnMatch = null;
      _isbnLooking = false;
      if (isbn != null && !_editions.any((e) => e.hasIsbn(isbn))) {
        _lookUpIsbn(isbn);
      }
    }
    _setFilter(() {});
  }

  Future<void> _lookUpIsbn(String isbn) async {
    _isbnLooking = true;
    _Listed? found;
    try {
      found = await BookSearchService.editionByIsbn(isbn);
    } on BookSearchException {
      found = null;
    }
    if (!mounted || _isbnQuery != isbn) return;
    setState(() {
      _isbnLooking = false;
      _isbnMatch = found;
    });
    // Opened without a work: the ISBN just gave one, so list its editions.
    if (_workKey == null && found?.workKey != null) {
      _workKey = found!.workKey;
      _loadMore();
    }
  }

  Future<void> _scan() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => const BarcodeScannerPage()),
    );
    if (code == null || !mounted) return;
    _filterController.text = code;
    _onFilterChanged();
  }

  /// Carries on with the book as the search found it. Null when the picker
  /// wasn't opened with that to fall back on.
  VoidCallback? get _skip => widget.general == null
      ? null
      : () => _choose((edition: null, workKey: _workKey));

  void _choose(EditionChoice choice) {
    final onChosen = widget.onChosen;
    if (onChosen == null) return Navigator.of(context).pop(choice);
    FocusManager.instance.primaryFocus?.unfocus();
    onChosen(choice);
  }

  List<BookEdition> _matching() {
    // A whole ISBN names one edition, whatever the other filters say.
    final isbn = _isbnQuery;
    if (isbn != null) return _editions.where((e) => e.hasIsbn(isbn)).toList();

    final passes = _filterTest();
    return _editions.where(passes).toList();
  }

  /// Whether an edition gets through the chips and the typed filter.
  bool Function(BookEdition) _filterTest() {
    final text = _filterController.text.trim().toLowerCase();
    final digits = text.replaceAll(RegExp(r'[\s-]'), '');
    final language = _activeLanguage;
    return (e) {
      if (_withCover && e.coverId == null) return false;
      if (_format != null && e.bookTypeId != _format) return false;
      if (language != null && e.language != language) return false;
      if (text.isEmpty) return true;
      return e.title.toLowerCase().contains(text) ||
          (e.publisher ?? '').toLowerCase().contains(text) ||
          (e.publishDate ?? '').toLowerCase().contains(text) ||
          (digits.isNotEmpty &&
              e.isbns.any((i) => i.toLowerCase().contains(digits)));
    };
  }

  /// The book's current edition, to head the list: the loaded one if it is,
  /// else the one looked up — as long as the filters let it through.
  _Listed? _currentRow(List<BookEdition> matches) {
    final isbn = _currentIsbn;
    if (isbn == null || _isbnQuery != null) return null;
    final loaded = matches.where((e) => e.hasIsbn(isbn)).firstOrNull;
    if (loaded != null) return (edition: loaded, workKey: _workKey);
    final found = _currentEdition;
    if (found == null || !_filterTest()(found.edition)) return null;
    // An ISBN that belongs to another work isn't one of these editions.
    if (_workKey != null &&
        found.workKey != null &&
        found.workKey != _workKey) {
      return null;
    }
    if (_editions.any((e) => e.key == found.edition.key)) return null;
    return found;
  }

  String get _bookTitle => (widget.general?.title ?? widget.title ?? '').trim();
  String get _bookAuthor =>
      (widget.general?.author ?? widget.author ?? '').trim();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final skip = _skip;
    final owned = _owned;

    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
          title: const Text('Choose Your Edition'),
          backgroundColor: theme.colorScheme.surfaceContainer,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
      ),
      body: PageFrame(
        child: Column(
          children: [
            Expanded(
              child: Scrollbar(
                controller: _scrollController,
                child: CustomScrollView(
                  controller: _scrollController,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    if (_bookTitle.isNotEmpty)
                      SliverToBoxAdapter(
                        child: _ChosenBook(
                          title: _bookTitle,
                          author: _bookAuthor,
                          coverUrl: widget.general?.thumbnailUrl,
                        ),
                      ),
                    if (owned.isNotEmpty)
                      SliverToBoxAdapter(
                        child: OwnedSection(
                          books: owned,
                          onOpen: (book) => widget.onOpenBook?.call(book),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: _Question(
                        isStep: widget.general != null,
                        another: owned.isNotEmpty,
                      ),
                    ),
                    PinnedHeaderSliver(
                      child: ColoredBox(
                        color: theme.scaffoldBackgroundColor,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SearchField(
                              controller: _filterController,
                              hint: 'ISBN, publisher or year',
                              icon: Icons.filter_list,
                              onChanged: (_) => _onFilterChanged(),
                              onClear: () {
                                _filterController.clear();
                                _onFilterChanged();
                              },
                              trailing: IconButton(
                                icon: const Icon(
                                  FluentIcons.barcode_scanner_24_regular,
                                ),
                                tooltip: 'Scan the ISBN on your copy',
                                onPressed: _scan,
                              ),
                            ),
                            if (_editions.isNotEmpty) _buildFilters(theme),
                          ],
                        ),
                      ),
                    ),
                    ..._buildBody(theme),
                  ],
                ),
              ),
            ),
            if (skip != null)
              Material(
                color: theme.colorScheme.surfaceContainer,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: FilledButton.tonal(
                      onPressed: skip,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: const Text('Not Sure? Use Any Edition'),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters(ThemeData theme) {
    final counts = <String, int>{};
    for (final edition in _editions) {
      final language = edition.language;
      if (language != null) counts[language] = (counts[language] ?? 0) + 1;
    }
    final languages = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

    Widget chip(
      String label,
      bool selected,
      VoidCallback onTap, {
      bool menu = false,
    }) {
      return Padding(
        padding: const EdgeInsets.only(right: 10),
        child: FilterChip(
          label: menu
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label),
                    const SizedBox(width: 2),
                    const Icon(Icons.arrow_drop_down, size: 18),
                  ],
                )
              : Text(label),
          selected: selected,
          showCheckmark: false,
          labelStyle: theme.textTheme.bodySmall,
          labelPadding: const EdgeInsets.symmetric(horizontal: 8),
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
          selectedColor: theme.colorScheme.primaryContainer,
          elevation: 0,
          pressElevation: 0,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          onSelected: (_) => onTap(),
        ),
      );
    }

    const languageLabel = BookEdition.languageNameOf;
    final language = _activeLanguage;

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: SizedBox(
        height: MediaQuery.textScalerOf(context).scale(32),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            // First, where it's seen: the other chips run off the screen.
            if (languages.length > 1)
              PopupMenuButton<String>(
                tooltip: 'Language',
                // '' is every language: a null value would read as dismissal.
                onSelected: _chooseLanguage,
                itemBuilder: (_) => [
                  const PopupMenuItem(value: '', child: Text('Any language')),
                  for (final code in languages)
                    PopupMenuItem(
                      value: code,
                      child: Text('${languageLabel(code)} (${counts[code]})'),
                    ),
                ],
                // The chip is only the menu's face; the menu takes the tap.
                child: IgnorePointer(
                  child: chip(
                    language == null ? 'Any language' : languageLabel(language),
                    language != null,
                    () {},
                    menu: true,
                  ),
                ),
              ),
            chip(
              'With cover',
              _withCover,
              () => _setFilter(() => _withCover = !_withCover),
            ),
            for (var type = 1; type <= 4; type++)
              chip(
                BookEdition.bookTypeLabels[type - 1],
                _format == type,
                () => _setFilter(() => _format = _format == type ? null : type),
              ),
          ],
        ),
      ),
    );
  }

  /// A spinner or a message, in the space under the filters.
  Widget _filling(Widget child) =>
      SliverFillRemaining(hasScrollBody: false, child: child);

  /// The slivers under the filters.
  List<Widget> _buildBody(ThemeData theme) {
    const loading = Center(child: CircularProgressIndicator());
    if (_starting || (_editions.isEmpty && _loadingMore)) {
      return [_filling(loading)];
    }

    final matches = _matching();
    final isbnMatch = _isbnMatch;
    final pinned = isbnMatch != null &&
            !matches.any((e) => e.key == isbnMatch.edition.key)
        ? isbnMatch
        : null;

    if (_editions.isEmpty && pinned == null) {
      if (_isbnLooking) return [_filling(loading)];
      if (_error != null) {
        return [
          _filling(
            _Message(
              icon: Icons.wifi_off,
              iconColor: theme.colorScheme.error,
              title: "You're offline",
              message: _error!,
              action: FilledButton.tonal(
                onPressed: _start,
                child: const Text('Try Again'),
              ),
            ),
          ),
        ];
      }
      return [
        _filling(
          _Message(
            icon: Icons.menu_book,
            iconColor: theme.colorScheme.outlineVariant,
            message: _isbnQuery != null
                ? "Open Library doesn't know that ISBN"
                : _workKey != null
                ? 'Open Library lists no editions for this book'
                : _currentIsbn != null
                ? "Open Library doesn't know this book's ISBN. Scan or "
                      'type the one on your copy.'
                : 'Scan or type the ISBN on your copy to find its edition',
          ),
        ),
      ];
    }

    final secondary = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final library = widget.library?.value;
    final current = _currentRow(matches);
    final rows = <_Listed>[
      ?pinned,
      ?current,
      for (final edition in matches)
        if (edition.key != current?.edition.key)
          (edition: edition, workKey: _workKey),
    ];
    final shown = rows.length - (pinned == null ? 0 : 1);

    return [
      if (_isbnQuery == null && _editions.isNotEmpty)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          sliver: SliverToBoxAdapter(
            child: Text(
              _hasMore
                  ? '${_count(shown)} shown · ${_count(_offset)} of '
                        '${_count(_total)} editions loaded'
                  : '${_count(shown)} of ${_count(_total)} editions',
              style: secondary,
            ),
          ),
        ),
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, index) {
          final row = rows[index];
          final isbn = _currentIsbn;
          return _EditionTile(
            edition: row.edition,
            showLanguage: row.edition.language != _activeLanguage,
            isCurrent: isbn != null && row.edition.hasIsbn(isbn),
            isOwned: library?.hasEdition(row.edition) ?? false,
            onTap: () => _choose(row),
          );
        },
      ),
      SliverToBoxAdapter(child: _buildFooter(theme, secondary, rows.isEmpty)),
    ];
  }

  /// What is still to come, under the list: more editions to load, a lookup
  /// in flight, or why the list is empty.
  Widget _buildFooter(ThemeData theme, TextStyle? secondary, bool empty) {
    Widget centered(Widget child) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Center(child: child),
        );
    const spinner = SizedBox(
      width: 24,
      height: 24,
      child: CircularProgressIndicator(strokeWidth: 2),
    );

    if (_isbnQuery != null) {
      if (_isbnLooking) return centered(spinner);
      if (empty) {
        return centered(
          Text("Open Library doesn't know that ISBN", style: secondary),
        );
      }
      return const SizedBox(height: 20);
    }
    if (_loadingMore) return centered(spinner);
    if (_error != null) {
      return centered(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: secondary, textAlign: TextAlign.center),
            TextButton(onPressed: _loadMore, child: const Text('Try again')),
          ],
        ),
      );
    }
    if (_hasMore) {
      return centered(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (empty)
              Text(
                'Nothing matches in the first ${_count(_offset)} editions',
                style: secondary,
                textAlign: TextAlign.center,
              ),
            TextButton(
              onPressed: () {
                _autoLoads = 0;
                _loadMore();
              },
              child: const Text('Load more editions'),
            ),
          ],
        ),
      );
    }
    if (empty) return centered(Text('No editions match', style: secondary));
    return const SizedBox(height: 20);
  }

  static String _count(int number) => number.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (m) => '${m[1]},',
      );
}

class _EditionTile extends StatelessWidget {
  final BookEdition edition;

  /// Off for the language the list is narrowed to.
  final bool showLanguage;

  /// Whether this is the edition the book's ISBN already names.
  final bool isCurrent;

  /// Whether the reader already has a copy of this very edition.
  final bool isOwned;
  final VoidCallback onTap;

  const _EditionTile({
    required this.edition,
    required this.showLanguage,
    required this.isCurrent,
    required this.isOwned,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.colorScheme.onSurfaceVariant;
    final small = theme.textTheme.bodySmall?.copyWith(
      color: secondary,
      fontSize: 11,
    );

    final published = [
      if (edition.publisher != null) edition.publisher!,
      // Dates are free text; one without a year in it ("xxxx") says nothing.
      if (edition.year != null) edition.publishDate!,
    ];
    final details = [
      ?edition.formatLabel,
      if (edition.pageCount != null) '${edition.pageCount} pages',
      ?edition.durationLabel,
      if (showLanguage) ?edition.languageName,
    ];
    final title = edition.title.trim();
    final lines = [
      if (published.isNotEmpty) published.join(' · '),
      if (details.isNotEmpty) details.join(' · '),
    ];
    final isbn = edition.isbn;
    final url = edition.thumbnailUrl;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 56,
              height: 84,
              child: url != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _placeholder(theme),
                      ),
                    )
                  : _placeholder(theme),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.isEmpty ? 'Untitled edition' : title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  for (final line in lines) ...[
                    const SizedBox(height: 2),
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondary,
                      ),
                    ),
                  ],
                  if (edition.narrator != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Read by ${edition.narrator}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                  ],
                  if (isbn != null) ...[
                    const SizedBox(height: 4),
                    Text('ISBN $isbn', style: small),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // How much of the book this edition would fill in;
                      // tapping it explains, and can pick it from there.
                      EditionCompletenessBadge(edition: edition, onUse: onTap),
                      if (isOwned) const InLibraryBadge('In library'),
                      if (isCurrent)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.tertiaryContainer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Current ISBN',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onTertiaryContainer,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(
        child: Icon(
          Icons.book,
          size: 22,
          color: theme.colorScheme.outlineVariant,
        ),
      ),
    );
  }
}

/// The book whose editions these are, already chosen: what sets this page
/// apart from the search results before it.
class _ChosenBook extends StatelessWidget {
  final String title;
  final String author;
  final String? coverUrl;

  const _ChosenBook({
    required this.title,
    required this.author,
    this.coverUrl,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = coverUrl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            if (cover != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.network(
                  cover,
                  width: 40,
                  height: 60,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  if (author.isNotEmpty)
                    Text(
                      author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              Icons.check_circle,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}

/// What the list under it is for.
class _Question extends StatelessWidget {
  /// Follows on from choosing the book in the search results.
  final bool isStep;

  /// The reader has this book already.
  final bool another;

  const _Question({required this.isStep, required this.another});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = another
        ? 'Adding another copy? Choose its edition'
        : 'Which edition do you have?';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isStep)
            StepHeading(number: 2, title: title)
          else
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'This sets the cover and page count',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String? title;
  final String message;
  final Widget? action;

  const _Message({
    required this.icon,
    required this.iconColor,
    this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: iconColor),
            if (title != null) ...[
              const SizedBox(height: 16),
              Text(
                title!,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (action != null) ...[
              const SizedBox(height: 20),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
