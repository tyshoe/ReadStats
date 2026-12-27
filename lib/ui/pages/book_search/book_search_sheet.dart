import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/recent_searches_service.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/book/open_book.dart';
import 'package:read_stats/ui/pages/book_search/book_scanner_page.dart';
import 'package:read_stats/ui/pages/book_search/edition_picker_page.dart';
import 'package:read_stats/ui/pages/book_search/owned_books.dart';
import 'package:read_stats/ui/pages/book_search/widgets/owned_section.dart';
import 'package:read_stats/ui/pages/book_search/widgets/search_field.dart';
import 'package:read_stats/ui/pages/book_search/widgets/search_result_tile.dart';
import 'package:read_stats/ui/pages/book_search/widgets/search_start_view.dart';
import 'package:read_stats/ui/pages/book_search/widgets/step_heading.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

class BookSearchSheet extends StatefulWidget {
  final SettingsViewModel settingsViewModel;
  final Function(Map<String, dynamic>) onSave;

  /// Searched for straight away — e.g. a series name, when filling a gap.
  final String? initialQuery;

  /// Carried into the book form, so a book found for a series gap lands in
  /// that series at that number.
  final String? initialSeriesName;
  final double? initialSeriesPosition;

  /// The library has no books yet: says what to do at each step, and closes
  /// once a book is saved rather than staying to add another.
  final bool firstBook;

  const BookSearchSheet({
    super.key,
    required this.settingsViewModel,
    required this.onSave,
    this.initialQuery,
    this.initialSeriesName,
    this.initialSeriesPosition,
    this.firstBook = false,
  });

  @override
  State<BookSearchSheet> createState() => _BookSearchSheetState();
}

class _BookSearchSheetState extends State<BookSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  List<BookSearchResult> _results = [];
  int _totalFound = 0;
  int _offset = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _searched = false;
  String? _error;
  BookSortOption _sort = BookSortOption.relevance;
  BookSearchScope _scope = BookSearchScope.all;

  bool get _hasMore => _results.length < _totalFound;

  List<String> _recent = const [];

  /// What the reader already has, to show before what they could add.
  final ValueNotifier<OwnedBooks> _library = ValueNotifier(const OwnedBooks());

  /// What [_results] are for, whatever has been typed since.
  String _query = '';

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('book_search');
    RecentSearchesService.load().then((list) {
      if (mounted) setState(() => _recent = list);
    });
    _loadLibrary();
    // A book added from here shows as in the library on coming back.
    DatabaseHelper.booksChanged.addListener(_loadLibrary);
    _searchController.addListener(() {
      if (_searchController.text.isEmpty) {
        setState(() {
          _scope = BookSearchScope.all;
          _searched = false;
          _results = [];
          _totalFound = 0;
          _error = null;
        });
      } else {
        setState(() {});
      }
    });
    _scrollController.addListener(_onScroll);
    final initialQuery = widget.initialQuery?.trim() ?? '';
    if (initialQuery.isNotEmpty) {
      _searchController.text = initialQuery;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search(initialQuery);
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    DatabaseHelper.booksChanged.removeListener(_loadLibrary);
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    _library.dispose();
    super.dispose();
  }

  Future<void> _loadLibrary() async {
    try {
      final library = await OwnedBooks.load();
      if (mounted) setState(() => _library.value = library);
    } catch (_) {
      // Results just go unmarked.
    }
  }

  /// Searches for [query] typed or picked by the reader, and keeps it
  /// among the recent searches.
  void _submit(String query) {
    final text = query.trim();
    if (text.isEmpty) return;
    if (_searchController.text != text) {
      _searchController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    _search(text);
    RecentSearchesService.add(text).then((list) {
      if (mounted) setState(() => _recent = list);
    });
  }

  Future<void> _removeRecent(String query) async {
    final list = await RecentSearchesService.remove(query);
    if (mounted) setState(() => _recent = list);
  }

  Future<void> _clearRecent() async {
    await RecentSearchesService.clear();
    if (mounted) setState(() => _recent = const []);
  }

  void _dismissKeyboard() {
    _searchFocusNode.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.unfocus();
    });
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _search(String query, {BookSortOption? sort, BookSearchScope? scope}) async {
    if (query.trim().isEmpty) return;
    _dismissKeyboard();
    final effectiveSort = sort ?? _sort;
    final effectiveScope = scope ?? _scope;
    setState(() {
      _isLoading = true;
      _searched = true;
      _error = null;
      _results = [];
      _totalFound = 0;
      _offset = 0;
      _query = query.trim();
      if (sort != null) _sort = sort;
      if (scope != null) _scope = scope;
    });
    try {
      final response = await BookSearchService.search(
        query.trim(),
        sort: effectiveSort,
        scope: effectiveScope,
      );
      if (mounted) {
        _dismissKeyboard();
        setState(() {
          _results = response.results;
          _totalFound = response.totalFound;
          _offset = response.results.length;
          _isLoading = false;
        });
      }
    } on BookSearchException catch (e) {
      if (mounted) {
        _dismissKeyboard();
        setState(() {
          _error = e.message;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
    setState(() => _isLoadingMore = true);
    try {
      final response = await BookSearchService.search(
        _searchController.text.trim(),
        sort: _sort,
        scope: _scope,
        offset: _offset,
      );
      if (mounted) {
        setState(() {
          _results.addAll(response.results);
          _totalFound = response.totalFound;
          _offset += response.results.length;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  bool _saved = false;

  void _onSave(Map<String, dynamic> book) {
    _saved = true;
    widget.onSave(book);
  }

  /// Back from the form or the scanner. Only while this page is the one on
  /// screen: saving a batch of scans has already closed it.
  void _closeIfSaved() {
    if (!widget.firstBook || !_saved || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.pop(context);
  }

  Future<void> _openScanner() async {
    _dismissKeyboard();
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookScannerPage(
          settingsViewModel: widget.settingsViewModel,
          onSaved: () => _onSave(const {}),
          closeAfterSave: widget.firstBook,
        ),
      ),
    );
    _closeIfSaved();
  }

  /// Opens a copy the reader already has.
  void _openOwned(Book book) {
    _dismissKeyboard();
    openBookById(
      context,
      book.id!,
      settingsViewModel: widget.settingsViewModel,
    );
  }

  /// A search finds the book; which edition of it the reader has is asked
  /// next, before the form loads a cover or fills anything in, so the form
  /// opens once with that edition's details. A search by ISBN has already
  /// found the edition and goes straight to the form.
  void _openResult(BookSearchResult result) {
    _dismissKeyboard();
    if (result.edition != null || result.workKey == null) {
      _openForm(result);
      return;
    }
    // Stays under the form, so going back from there is back to the
    // editions; saving takes it away, and lands on the search results.
    late final MaterialPageRoute<void> editions;
    editions = MaterialPageRoute(
      settings: FullWidthPage.settings,
      builder: (_) => EditionPickerPage(
        workKey: result.workKey,
        general: result,
        library: _library,
        onOpenBook: _openOwned,
        onChosen: (choice) {
          final edition = choice.edition;
          _openForm(
            edition == null
                ? result
                : result.withEdition(edition, workKey: choice.workKey),
            onSaved: () {
              if (editions.isActive) Navigator.of(context).removeRoute(editions);
            },
          );
        },
      ),
    );
    Navigator.of(context).push(editions);
  }

  Future<void> _openForm(BookSearchResult book, {VoidCallback? onSaved}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookFormPage(
          searchResult: book,
          onSave: (saved) {
            onSaved?.call();
            _onSave(saved);
          },
          settingsViewModel: widget.settingsViewModel,
          initialSeriesName: widget.initialSeriesName,
          initialSeriesPosition: widget.initialSeriesPosition,
        ),
      ),
    );
    _closeIfSaved();
  }

  Future<void> _openManualForm() async {
    _dismissKeyboard();
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookFormPage(
          onSave: _onSave,
          settingsViewModel: widget.settingsViewModel,
          initialSeriesName: widget.initialSeriesName,
          initialSeriesPosition: widget.initialSeriesPosition,
        ),
      ),
    );
    _closeIfSaved();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasText = _searchController.text.isNotEmpty;
    // The other ways to add a book: along the bottom before a search and
    // when one finds nothing; with results up, the scan icon at the top.
    final showAddBar =
        !_isLoading && _error == null && (!_searched || _results.isEmpty);

    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
        title: const Text('Search Open Library'),
        backgroundColor: theme.colorScheme.surfaceContainer,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      ),
      body: PageFrame(
        child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _dismissKeyboard,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SearchField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              hint: 'Title, author or ISBN',
              onSubmitted: _submit,
              onClear: _searchController.clear,
              trailing: showAddBar
                  ? null
                  : IconButton(
                      icon: const Icon(FluentIcons.barcode_scanner_24_regular),
                      tooltip: 'Scan barcode',
                      onPressed: _openScanner,
                    ),
            ),
            // Left out of a first search until it has something to narrow.
            if (hasText && (_searched || !widget.firstBook))
              _buildScopeChips(theme),
            Expanded(child: _buildBody(theme)),
            if (showAddBar)
              SearchAddBar(
                accent: widget.settingsViewModel.accentColorNotifier.value,
                onScan: _openScanner,
                onAddManually: _openManualForm,
              ),
          ],
          ),
        ),
      ),
    );
  }

  Widget _buildScopeChips(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: SizedBox(
        height: MediaQuery.textScalerOf(context).scale(32),
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: BookSearchScope.values.map((scope) {
            final selected = scope == _scope;
            return Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FilterChip(
                label: Text(scope.label),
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
                onSelected: (_) {
                  if (_searched) {
                    _search(_searchController.text, scope: scope);
                  } else {
                    setState(() => _scope = scope);
                  }
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off, size: 56, color: theme.colorScheme.error),
              const SizedBox(height: 16),
              Text(
                "You're offline",
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              FilledButton.tonal(
                onPressed: () => _search(_searchController.text),
                child: const Text('Try Again'),
              ),
              const SizedBox(height: 40),
              OutlinedButton.icon(
                onPressed: _openManualForm,
                icon: const Icon(Icons.edit, size: 18),
                label: const Text('Add Manually'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurfaceVariant,
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!_searched) {
      return SearchStartView(
        recent: _recent,
        typed: _searchController.text,
        onSearch: _submit,
        onRemoveRecent: _removeRecent,
        onClearRecent: _clearRecent,
      );
    }
    if (_results.isEmpty) {
      return _NoResults(
        query: _searchController.text.trim(),
        filtered: _scope != BookSearchScope.all,
        onSearchAll: () =>
            _search(_searchController.text, scope: BookSearchScope.all),
      );
    }

    return NotificationListener<ScrollStartNotification>(
      onNotification: (_) {
        _dismissKeyboard();
        return false;
      },
      child: Scrollbar(
        controller: _scrollController,
        child: ListView.builder(
          controller: _scrollController,
          // The heading, the results, then the next page's spinner.
          itemCount: 1 + _results.length + (_hasMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == 0) return _buildResultsHeading(theme);
            if (index > _results.length) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: _isLoadingMore
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const SizedBox.shrink(),
                ),
              );
            }
            final result = _results[index - 1];
            return SearchResultTile(
              result: result,
              owned: _library.value.copiesOf(result),
              ownsEdition:
                  result.edition != null &&
                  _library.value.hasEdition(result.edition!),
              onTap: () => _openResult(result),
            );
          },
        ),
      ),
    );
  }

  /// Over the results: the copies the reader already has, then what to do
  /// with the rest.
  Widget _buildResultsHeading(ThemeData theme) {
    // An ISBN has already found the edition, so there is no second step.
    final edition = _results.first.edition;
    final found = edition != null;
    final owned = {
      ..._library.value.matching(_query),
      if (found)
        for (final result in _results) ..._library.value.copiesOf(result),
    }.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (owned.isNotEmpty)
          OwnedSection(
            key: ValueKey(_query),
            books: owned,
            onOpen: _openOwned,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: found
              ? Text(
                  _library.value.hasEdition(edition)
                      ? 'Adding another copy?'
                      : 'Is this your edition?',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                )
              : const Column(
                  children: [
                    StepHeading(number: 1, title: 'Which book is it?'),
                    SizedBox(height: 8),
                    StepHeading(
                      number: 2,
                      title: 'Then choose your edition',
                      upcoming: true,
                    ),
                  ],
                ),
        ),
        // One book needs no counting or sorting.
        if (_totalFound > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(
              children: [
                Text(
                  _formatResultCount(_totalFound),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                PopupMenuButton<BookSortOption>(
                  onSelected: (s) => _search(_searchController.text, sort: s),
                  itemBuilder: (_) => BookSortOption.values
                      .map((opt) => PopupMenuItem(
                            value: opt,
                            child: Row(
                              children: [
                                if (opt == _sort)
                                  Icon(Icons.check, size: 16, color: theme.colorScheme.primary)
                                else
                                  const SizedBox(width: 16),
                                const SizedBox(width: 8),
                                Text(opt.label),
                              ],
                            ),
                          ))
                      .toList(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Sort: ${_sort.label}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Icon(Icons.arrow_drop_down, size: 18, color: theme.colorScheme.primary),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _formatResultCount(int total) {
    if (total >= 1000000) {
      return '${(total / 1000000).toStringAsFixed(1)}M results';
    }
    if (total >= 1000) {
      return '${(total / 1000).toStringAsFixed(total >= 10000 ? 0 : 1)}k results';
    }
    return '$total results';
  }
}

/// A search that found nothing, and what to try. The other ways to add it
/// are in the bar below.
class _NoResults extends StatelessWidget {
  const _NoResults({
    required this.query,
    required this.filtered,
    required this.onSearchAll,
  });

  final String query;

  /// Narrowed to a title, author, subject or ISBN.
  final bool filtered;
  final VoidCallback onSearchAll;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off, size: 56, color: muted),
            const SizedBox(height: 12),
            Text(
              'No books found for “$query”',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              filtered
                  ? 'Try searching everything instead of just this filter.'
                  : 'Check the spelling, or try just the title or the '
                      "author's last name.",
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
            if (filtered) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: onSearchAll,
                child: const Text('Search Everything'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
