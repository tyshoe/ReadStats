import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/recent_searches_service.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/book_search/book_scanner_page.dart';
import 'package:read_stats/ui/pages/book_search/edition_picker_page.dart';
import 'package:read_stats/ui/pages/book_search/widgets/search_result_tile.dart';
import 'package:read_stats/ui/pages/book_search/widgets/search_start_view.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

class BookSearchSheet extends StatefulWidget {
  final SettingsViewModel settingsViewModel;
  final Function(Map<String, dynamic>) onSave;

  /// Searched for straight away — e.g. a series name, when filling a gap.
  final String? initialQuery;

  /// Carried into the book form, so a book found for a series gap lands in
  /// that series at that number.
  final String? initialSeriesName;
  final double? initialSeriesPosition;

  const BookSearchSheet({
    super.key,
    required this.settingsViewModel,
    required this.onSave,
    this.initialQuery,
    this.initialSeriesName,
    this.initialSeriesPosition,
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

  /// The library's books by Open Library work and by title and author, to
  /// mark results already in it with the shelf they're on.
  Map<String, int> _shelfByWork = const {};
  Map<String, int> _shelfByTitle = const {};
  Map<int, String> _shelfNames = const {};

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
    super.dispose();
  }

  static String _titleKey(String title, String author) =>
      '${title.trim().toLowerCase()}|${author.trim().toLowerCase()}';

  Future<void> _loadLibrary() async {
    final repo = BookRepository();
    try {
      final books = await repo.getBooks();
      final shelves = await repo.getShelves();
      if (!mounted) return;
      setState(() {
        _shelfByWork = {
          for (final b in books)
            if (b.openLibraryKey != null) b.openLibraryKey!: b.shelfId,
        };
        _shelfByTitle = {
          for (final b in books) _titleKey(b.title, b.author): b.shelfId,
        };
        _shelfNames = {
          for (final s in shelves)
            if (s['id'] is int && s['name'] is String)
              s['id'] as int: s['name'] as String,
        };
      });
    } catch (_) {
      // Results just go unmarked.
    }
  }

  /// The shelf [result] is on, if it's already in the library.
  String? _shelfOf(BookSearchResult result) {
    final key = result.workKey;
    final id = (key == null ? null : _shelfByWork[key]) ??
        _shelfByTitle[_titleKey(result.title, result.author)];
    if (id == null) return null;
    return _shelfNames[id] ?? 'Library';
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

  void _openScanner() {
    _dismissKeyboard();
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookScannerPage(
          settingsViewModel: widget.settingsViewModel,
          onSaved: () => widget.onSave(const {}),
        ),
      ),
    );
  }

  /// A search finds the book; which edition of it the reader has is asked
  /// next, before the form loads a cover or fills anything in, so the form
  /// opens once with that edition's details. A search by ISBN has already
  /// found the edition and goes straight to the form.
  Future<void> _openForm(BookSearchResult result) async {
    _dismissKeyboard();
    var book = result;
    if (result.edition == null && result.workKey != null) {
      final choice = await Navigator.of(context).push<EditionChoice>(
        MaterialPageRoute(
          settings: FullWidthPage.settings,
          builder: (_) => EditionPickerPage(
            workKey: result.workKey,
            general: result,
          ),
        ),
      );
      // Backed out: still choosing a book.
      if (choice == null || !mounted) return;
      final edition = choice.edition;
      if (edition != null) {
        book = result.withEdition(edition, workKey: choice.workKey);
      }
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookFormPage(
          searchResult: book,
          onSave: widget.onSave,
          settingsViewModel: widget.settingsViewModel,
          initialSeriesName: widget.initialSeriesName,
          initialSeriesPosition: widget.initialSeriesPosition,
        ),
      ),
    );
  }

  void _openManualForm() {
    _dismissKeyboard();
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookFormPage(
          onSave: widget.onSave,
          settingsViewModel: widget.settingsViewModel,
          initialSeriesName: widget.initialSeriesName,
          initialSeriesPosition: widget.initialSeriesPosition,
        ),
      ),
    );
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
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        titleSpacing: 0,
        title: TextField(
          controller: _searchController,
          focusNode: _searchFocusNode,
          decoration: InputDecoration(
            hintText: 'Search Open Library…',
            border: InputBorder.none,
            hintStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
          textInputAction: TextInputAction.search,
          onSubmitted: _submit,
        ),
        actions: [
          if (hasText)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Clear',
              onPressed: () => _searchController.clear(),
            ),
          if (!showAddBar)
            IconButton(
              icon: const Icon(FluentIcons.barcode_scanner_24_regular),
              tooltip: 'Scan barcode',
              onPressed: _openScanner,
            ),
        ],
      ),
      ),
      body: PageFrame(
        child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.translucent,
        onTap: _dismissKeyboard,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasText) _buildScopeChips(theme),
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
    return SizedBox(
        height: chipStripHeight(context),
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
                style: AppTheme.tonalButton(context),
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
        onRecent: _submit,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
          child: Row(
            children: [
              Text(
                _formatResultCount(_totalFound),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              TapArea(
                child: PopupMenuButton<BookSortOption>(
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
                child: Semantics(
                  // A popup menu around its own label says no role.
                  button: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Sort: ${_sort.label}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.accentText,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Icon(Icons.arrow_drop_down, size: 18, color: theme.colorScheme.accentText),
                    ],
                  ),
                ),
              ),
              ),
            ],
          ),
        ),
        Expanded(
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (_) {
              _dismissKeyboard();
              return false;
            },
            child: Scrollbar(
              controller: _scrollController,
              child: ListView.builder(
                controller: _scrollController,
                itemCount: _results.length + (_hasMore ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _results.length) {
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
                  final result = _results[index];
                  return SearchResultTile(
                    result: result,
                    shelfName: _shelfOf(result),
                    onTap: () => _openForm(result),
                  );
                },
              ),
            ),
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
                style: AppTheme.tonalButton(context),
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
