import 'dart:async';

import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/library_check_service.dart';
import 'package:read_stats/data/services/open_library_update_service.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/book/open_library_update_page.dart';
import 'package:read_stats/ui/pages/book_search/edition_picker_page.dart';
import 'package:read_stats/ui/pages/library/open_library_review_page.dart';
import 'package:read_stats/ui/pages/library/widgets/book_completeness_sheet.dart';
import 'package:read_stats/ui/pages/library/widgets/details_potential_card.dart';
import 'package:read_stats/ui/pages/library/widgets/library_overview.dart';
import 'package:read_stats/ui/pages/library/widgets/link_states.dart';
import 'package:read_stats/ui/pages/library/widgets/link_step_sheet.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/edition_completeness.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Library health: the one place to sync the library with Open Library
/// and see how well it's set up. A healthy library is linked and filled in:
/// the more of its details come from Open Library rather than being typed,
/// the less there is to do by hand and the more accurate it is. So it shows
/// how much is linked, how much of what could be filled in is (and, once
/// checked, could be), then every book with its own count, in foldable
/// sections by how it's linked — Not linked, No edition, Fully linked, the
/// last folded at first. Each book not fully linked has a Link button —
/// choose its edition,
/// then take what Open Library has for it — so a reader can work down the
/// "Not linked" list without leaving the page. The chips narrow the list to
/// the books missing one thing, most-missing first.
///
/// Worked out from the books as they are; nothing is fetched until a book
/// is linked or updated, and nothing is stored.
class LibraryHealthPage extends StatefulWidget {
  final SettingsViewModel settingsViewModel;

  const LibraryHealthPage({super.key, required this.settingsViewModel});

  @override
  State<LibraryHealthPage> createState() => _LibraryHealthPageState();
}

/// The "Not linked" chip's key among the detail labels.
const _notLinked = '';

/// The "No edition" chip's key: linked to the book only.
const _noEdition = '#edition';

/// The "Open Library has more" chip's key: checked, with details to take.
const _addable = '#addable';

class _LibraryHealthPageState extends State<LibraryHealthPage> {
  final _repository = BookRepository();
  LibraryCompleteness? _library;

  /// A detail label, [_notLinked], [_noEdition], [_addable], or null for
  /// every book.
  String? _filter;

  /// What Open Library has for each checked book (see
  /// [LibraryCheckService]), by id.
  Map<int, Set<String>> _available = const {};

  /// While checking, how far it has got; and whether Stop was tapped.
  ({int done, int of})? _progress;
  bool _stopCheck = false;
  String? _checkError;

  /// The sections the reader folded or unfolded, by their link state;
  /// the rest follow [_section]'s defaults.
  final _open = <OpenLibraryLink, bool>{};

  /// Where the books start, scrolled to when the overview shows some.
  final _booksKey = GlobalKey();

  /// The overview's "Show …": narrows the list and brings it into view.
  void _showLink(OpenLibraryLink link) =>
      _showFilter(link == OpenLibraryLink.work ? _noEdition : _notLinked);

  void _showFilter(String filter) {
    setState(() => _filter = filter);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _booksKey.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: motionDuration(context, const Duration(milliseconds: 300)),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('library_health');
    DatabaseHelper.booksChanged.addListener(_scheduleLoad);
    _load();
  }

  @override
  void dispose() {
    DatabaseHelper.booksChanged.removeListener(_scheduleLoad);
    _reload?.cancel();
    super.dispose();
  }

  /// Saving many books in a row (Review and add all) changes the books once
  /// each: reload once they settle, not every time.
  Timer? _reload;
  void _scheduleLoad() {
    _reload?.cancel();
    _reload = Timer(const Duration(milliseconds: 200), _load);
  }

  Future<void> _load() async {
    final rows = await _repository.getBookRows();
    final books = <Map<String, dynamic>>[];
    for (final row in rows) {
      final cover = row['cover_path'] as String?;
      books.add(
        cover == null || cover.isEmpty
            ? row
            : {...row, 'cover_path': await CoverService.resolveFullPath(cover)},
      );
    }
    if (!mounted) return;
    setState(() {
      _library = LibraryCompleteness.from(books);
      _available = LibraryCheckService.available(books);
    });
  }

  /// The books worth asking Open Library about: missing a detail it could
  /// fill, with something to look them up by.
  static bool _checkable(BookCompleteness b) =>
      b.missesOpenLibraryDetail && OpenLibraryUpdate.canCheck(b.book);

  /// Asks Open Library what it has for every checkable book not checked
  /// yet, filling in the "could be" as answers arrive.
  Future<void> _check(LibraryCompleteness library) async {
    final rows = [for (final b in library.books) b.book];
    setState(() {
      _stopCheck = false;
      _checkError = null;
      _progress = (done: 0, of: 0);
    });
    var finished = false;
    try {
      await LibraryCheckService.check(
        [
          for (final b in library.books)
            if (_checkable(b)) b.book,
        ],
        onProgress: (done, of) {
          if (!mounted) return;
          setState(() {
            _progress = (done: done, of: of);
            _available = LibraryCheckService.available(rows);
          });
        },
        isCancelled: () => _stopCheck || !mounted,
      );
      finished = !_stopCheck;
    } on BookSearchException catch (e) {
      _checkError = e.message;
    }
    if (!mounted) return;
    setState(() {
      _progress = null;
      _available = LibraryCheckService.available(rows);
    });
    if (finished) {
      AnalyticsService.instance.libraryChecked(
        filled: library.filledShare,
        possible: library.potentialShare(_available),
      );
    }
  }

  Future<void> _openBook(BookCompleteness book) async {
    final canUpdate = OpenLibraryUpdate.canCheck(book.book);
    final action = await showBookCompletenessSheet(
      context: context,
      book: book,
      canUpdate: canUpdate,
      available: _available[book.id],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case BookCompletenessAction.chooseEdition:
        await _link(book);
      case BookCompletenessAction.update:
        await _update(book.id, book.book);
      case BookCompletenessAction.edit:
        await Navigator.push(
          context,
          MaterialPageRoute(
            settings: FullWidthPage.settings,
            builder: (_) => BookFormPage(
              onSave: (_) async {},
              settingsViewModel: widget.settingsViewModel,
              book: book.book,
            ),
          ),
        );
    }
  }

  /// Links [book] to the edition the reader picks — found by its work, its
  /// ISBN, or failing those its title and author — then opens the update
  /// page on that edition, so what Open Library has for it is one tap
  /// away. The link is saved as soon as it's picked: choosing the edition
  /// was the point, whether or not anything is taken from it.
  Future<bool> _link(BookCompleteness book) async {
    final row = book.book;
    final choice = await Navigator.of(context).push<EditionChoice>(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => EditionPickerPage(
          workKey: row['open_library_key'] as String?,
          isbn: row['isbn'] as String?,
          title: row['title'] as String?,
          author: row['author'] as String?,
        ),
      ),
    );
    final edition = choice?.edition;
    if (edition == null || !mounted) return false;
    final workKey = choice!.workKey ?? row['open_library_key'] as String?;
    final keys = {
      'open_library_edition_key': edition.key,
      'open_library_key': ?workKey,
    };
    await _repository.updateDetails(book.id, keys);
    AnalyticsService.instance.openLibraryLinked(source: 'library_health');
    if (!mounted) return true;
    final updated = await _update(book.id, {...row, ...keys});
    if (!updated) AppSnackbar.show('Linked to this edition');
    return true;
  }

  /// Every book not fully linked — not linked first, then those without an
  /// edition — one at a time: a step sheet for each (Choose edition, Skip,
  /// Stop), then the edition picker and the update page for that book, so
  /// each link and what's taken with it is the reader's own choice.
  Future<void> _linkOneByOne(LibraryCompleteness library) async {
    final queue = [
      for (final b in library.books)
        if (!b.link.linked) b,
      for (final b in library.books)
        if (b.link == OpenLibraryLink.work) b,
    ];
    var linked = 0;
    for (var i = 0; i < queue.length; i++) {
      if (!mounted) return;
      final step = await showLinkStepSheet(
        context: context,
        book: queue[i],
        index: i,
        of: queue.length,
      );
      if (step == LinkStep.stop || !mounted) break;
      if (step == LinkStep.skip) continue;
      if (await _link(queue[i])) linked++;
    }
    if (linked > 0) {
      AppSnackbar.show(
        'Linked $linked ${linked == 1 ? 'book' : 'books'} to their editions',
      );
    }
  }

  /// Everything the check found, book by book, on the review page — and,
  /// once saved, how it went.
  Future<void> _reviewAll(LibraryCompleteness library) async {
    final books = <ReviewBook>[
      for (final b in library.books)
        if (LibraryCheckService.updateFor(b.book) case final update?)
          if (LibraryCheckService.pendingFor(b.book, b.missing)
              case final changes when changes.isNotEmpty)
            (book: b, update: update, changes: changes),
    ];
    if (books.isEmpty) return;
    final result = await Navigator.of(context).push<ReviewResult>(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => OpenLibraryReviewPage(books: books),
      ),
    );
    if (result == null || !mounted) return;
    final details = result.details == 1
        ? '1 detail'
        : '${result.details} details';
    final to = result.books == 1 ? '1 book' : '${result.books} books';
    AppSnackbar.show(
      result.lostCovers == 0
          ? 'Added $details to $to'
          : 'Added $details to $to; ${result.lostCovers} '
                "${result.lostCovers == 1 ? "cover couldn't" : "covers couldn't"} "
                'be downloaded',
      isError: result.lostCovers > 0,
    );
  }

  /// As from the book's page: look it up, save what's chosen. The list
  /// reloads itself on the write (booksChanged). Returns whether anything
  /// was taken.
  Future<bool> _update(int id, Map<String, dynamic> row) async {
    final choice = await openOpenLibraryUpdate(
      context: context,
      book: row,
      coverPath: row['cover_path'] as String?,
      coverShape: row['cover_shape'] as int?,
    );
    if (choice == null || choice.chosen.isEmpty) return false;
    final saved = await choice.update.apply(id, choice.chosen);
    AnalyticsService.instance.openLibraryUpdated(
      source: 'library_health',
      changes: saved,
    );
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
    return true;
  }

  List<BookCompleteness> _shown(LibraryCompleteness library) {
    final filter = _filter;
    if (filter == null) return library.books;
    if (filter == _addable) {
      return [
        for (final b in library.books)
          if (b.addable(_available[b.id]) > 0) b,
      ];
    }
    if (filter == _noEdition) {
      return [
        for (final b in library.books)
          if (b.link == OpenLibraryLink.work) b,
      ];
    }
    if (filter == _notLinked) {
      return [
        for (final b in library.books)
          if (!b.link.linked) b,
      ];
    }
    return [
      for (final b in library.books)
        if (b.missing.contains(filter)) b,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(title: const Text('Library health')),
      ),
      body: PageFrame(
        child: library == null
            ? const Center(child: CircularProgressIndicator())
            : library.isEmpty
            ? Center(
                child: Text(
                  'Add some books to see how healthy your library is.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            : _buildList(context, library),
      ),
    );
  }

  Widget _buildList(BuildContext context, LibraryCompleteness library) {
    final theme = Theme.of(context);
    var shown = _shown(library);
    // The last book a chip showed was just fixed: its chip is gone, so
    // nothing would be left to tap to get the other books back.
    if (_filter != null && shown.isEmpty) {
      _filter = null;
      shown = library.books;
    }
    final notLinked = library.books.length - library.linked;
    final noEdition = library.count(OpenLibraryLink.work);
    final addableBooks = library.books
        .where((b) => b.addable(_available[b.id]) > 0)
        .length;
    final checkable = library.books.where(_checkable).toList();
    final check = (
      available: _available,
      toCheck: checkable.where((b) => _available[b.id] == null).length,
      needLinking: library.books
          .where(
            (b) =>
                b.missesOpenLibraryDetail &&
                !OpenLibraryUpdate.canCheck(b.book),
          )
          .length,
      progress: _progress,
      error: _checkError,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // What's missing, as the Library's shelf chips and the search's
        // scope chips are: one strip under the app bar that stays put while
        // the books scroll. Tapping the selected chip shows every book.
        if (addableBooks > 0 ||
            notLinked > 0 ||
            noEdition > 0 ||
            library.mostMissing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  if (addableBooks > 0)
                    _chip(
                      theme,
                      'Open Library has more',
                      addableBooks,
                      _addable,
                    ),
                  if (notLinked > 0)
                    _chip(theme, 'Not linked', notLinked, _notLinked),
                  if (noEdition > 0)
                    _chip(theme, 'No edition', noEdition, _noEdition),
                  for (final m in library.mostMissing)
                    _chip(
                      theme,
                      'No ${m.label.toLowerCase()}',
                      m.books,
                      m.label,
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: LibraryOverview(
                    library: library,
                    onShow: _showLink,
                    onLinkOneByOne: () => _linkOneByOne(library),
                    details: DetailsPotentialCard(
                      library: library,
                      check: check,
                      onCheck: () => _check(library),
                      onCancel: () => setState(() => _stopCheck = true),
                      onShowAddable: () => _showFilter(_addable),
                      onReviewAll: () => _reviewAll(library),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(key: _booksKey)),
              // The books by how they're linked, what needs linking first;
              // each least complete first.
              for (final section in _sections)
                ..._section(context, section, [
                  for (final b in shown)
                    if (_inSection(b, section)) b,
                ], onlySection: shown.every((b) => _inSection(b, section))),
              SliverPadding(
                padding: EdgeInsets.only(
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The sections the books are listed in, in order: what needs linking
  /// first, as on the card above.
  static const _sections = [
    OpenLibraryLink.none, // not linked, with or without an ISBN
    OpenLibraryLink.work,
    OpenLibraryLink.edition,
  ];

  static bool _inSection(BookCompleteness b, OpenLibraryLink section) =>
      switch (section) {
        OpenLibraryLink.none => !b.link.linked,
        _ => b.link == section,
      };

  /// One section's heading and, unless folded, its books — or nothing when
  /// it has none. Open by default while a chip is on (the reader asked to
  /// see those books) or where there's linking to do; Fully linked opens on
  /// its own only once nothing else is listed. A fold the reader chose holds
  /// for as long as the page is open.
  List<Widget> _section(
    BuildContext context,
    OpenLibraryLink section,
    List<BookCompleteness> books, {
    required bool onlySection,
  }) {
    if (books.isEmpty) return const [];
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final style = linkStyle(cs, section);
    final open =
        _open[section] ??
        (_filter != null || section != OpenLibraryLink.edition || onlySection);
    return [
      SliverToBoxAdapter(
        child: Semantics(
          container: true,
          button: true,
          header: true,
          expanded: open,
          child: InkWell(
            onTap: () => setState(() => _open[section] = !open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 6),
              child: Row(
                children: [
                  Icon(style.icon, size: 18, color: style.color),
                  const SizedBox(width: 8),
                  Text(
                    style.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${books.length}',
                    style: theme.textTheme.titleSmall?.copyWith(color: muted),
                  ),
                  const Spacer(),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: muted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      if (open)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          sliver: SliverList.builder(
            itemCount: books.length,
            itemBuilder: (context, i) => _BookLine(
              book: books[i],
              onTap: () => _openBook(books[i]),
              onLink: () => _link(books[i]),
              addable: books[i].addable(_available[books[i].id]),
            ),
          ),
        ),
    ];
  }

  /// A chip in the Library's style, with how many books it would show.
  Widget _chip(ThemeData theme, String label, int count, String filter) {
    final selected = _filter == filter;
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        label: Text.rich(
          TextSpan(
            text: label,
            children: [
              TextSpan(
                text: '  $count',
                style: TextStyle(
                  color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        selected: selected,
        onSelected: (_) => setState(() => _filter = selected ? null : filter),
        showCheckmark: false,
        labelStyle: theme.textTheme.bodySmall,
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        backgroundColor: cs.surfaceContainerHighest,
        selectedColor: cs.primaryContainer,
        elevation: 0,
        pressElevation: 0,
        side: BorderSide.none,
        shape: const StadiumBorder(),
      ),
    );
  }
}

/// One book: cover, title and author, its count and whether it's linked.
class _BookLine extends StatelessWidget {
  final BookCompleteness book;
  final VoidCallback onTap;

  /// Chooses the book's edition; offered while it isn't fully linked.
  final VoidCallback onLink;

  /// How many of its missing details Open Library was found to have.
  final int addable;

  const _BookLine({
    required this.book,
    required this.onTap,
    required this.onLink,
    required this.addable,
  });

  static const _coverWidth = 40.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final cover = book.book['cover_path'] as String?;
    final link = linkStyle(cs, book.link);

    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: _coverWidth,
                child: cover != null && cover.isNotEmpty
                    ? BookCover(
                        path: cover,
                        semanticLabel: null,
                        shape: book.book['cover_shape'] as int?,
                        width: _coverWidth,
                        borderRadius: 4,
                      )
                    : Container(
                        height: _coverWidth * 1.5,
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Icon(Icons.book, size: 18, color: muted),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.book['title'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      book.book['author'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        CompletenessPill(of: book.of, missing: book.missing),
                        if (addable > 0)
                          Text(
                            '+$addable from Open Library',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: linkStyle(
                                cs,
                                OpenLibraryLink.edition,
                              ).color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (book.link == OpenLibraryLink.edition)
                Tooltip(
                  message: link.label,
                  child: Icon(link.icon, size: 20, color: link.color),
                )
              else
                // Not fully linked: the way to fix it, right on the row.
                FilledButton.tonalIcon(
                  onPressed: onLink,
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.secondaryContainer,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: Icon(
                    book.link == OpenLibraryLink.work
                        ? Icons.add_link
                        : Icons.link,
                    size: 18,
                  ),
                  label: const Text('Link'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
