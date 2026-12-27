import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/published_year_service.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/book_search/widgets/isbn_scanner_view.dart';
import 'package:read_stats/ui/pages/book_search/widgets/scan_queue.dart';
import 'package:read_stats/ui/pages/book_search/widgets/scan_review_sheet.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// How a scan is handled: [single] opens the edit form for that one book;
/// [batch] queues it for a review-and-save-all pass.
enum _ScanMode { single, batch }

/// Barcode scanner for adding books. In single mode a scan opens the edit form
/// for that book; in batch mode scans are queued and saved together from a
/// review sheet. The user toggles modes on the scanner.
class BookScannerPage extends StatefulWidget {
  const BookScannerPage({
    super.key,
    required this.settingsViewModel,
    required this.onSaved,
    this.closeAfterSave = false,
  });

  final SettingsViewModel settingsViewModel;

  /// Called after books are persisted so the library can refresh.
  final VoidCallback onSaved;

  /// Closes once a book scanned in single mode is saved, as saving a batch
  /// does, rather than going back to the camera for the next one.
  final bool closeAfterSave;

  @override
  State<BookScannerPage> createState() => _BookScannerPageState();
}

class _BookScannerPageState extends State<BookScannerPage> {
  final _controller = newIsbnScannerController();
  final BookRepository _bookRepo = BookRepository();
  final ScanQueue _queue = ScanQueue();

  /// When each ISBN was last in view. A book held in frame shows on every
  /// frame; it counts again only once it has been out of view for
  /// [_reScanGap].
  final Map<String, DateTime> _lastSeen = {};
  static const _reScanGap = Duration(milliseconds: 900);

  /// The same for one already in the batch, when copies are allowed: longer,
  /// so a barcode lost for a moment isn't taken for a second copy.
  static const _copyGap = Duration(milliseconds: 1500);

  /// The last ISBN in view.
  String? _lastIsbn;

  _ScanMode _mode = _ScanMode.batch;

  /// Batch mode: scanning a book again adds another copy. Off each time the
  /// scanner opens, since a book caught twice is likelier than two copies.
  bool _allowCopies = false;

  bool get _addsCopies => _mode == _ScanMode.batch && _allowCopies;

  /// Single mode: a lookup is under way.
  bool _lookingUp = false;

  /// The form or the review sheet is open on top; the camera is off.
  bool _covered = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('bulk_scanner');
  }

  @override
  void dispose() {
    _controller.dispose();
    _queue.dispose();
    super.dispose();
  }

  String? _onIsbn(String isbn) {
    final now = DateTime.now();
    final last = _lastSeen[isbn];
    _lastSeen[isbn] = now;
    _lastIsbn = isbn;
    final copies = _queue.count(isbn);
    final gap = _addsCopies && copies > 0 ? _copyGap : _reScanGap;
    if (last != null && now.difference(last) < gap) return null;
    if (_covered || _saving || _lookingUp) return null;

    // Each book once a batch, unless copies are allowed: a second copy can't
    // be told from the first, and the same book picked up twice is far the
    // likelier. (In single mode too, or a book batched before the switch
    // could be added twice.)
    if (copies > 0 && !_addsCopies) return 'Already scanned';
    _buzz();
    if (_mode == _ScanMode.single) {
      _handleSingle(isbn);
    } else {
      _lookup(isbn);
    }
    return copies > 0 ? 'Copy ${copies + 1} added' : null;
  }

  /// [isbn] isn't read again until it has left the frame, so a book still
  /// held up when the camera comes back doesn't open twice. Its last sight
  /// is set a moment ahead to cover the camera starting up again.
  void _holdOff(String isbn) =>
      _lastSeen[isbn] = DateTime.now().add(const Duration(seconds: 2));

  /// A firm double pulse so a capture is unmistakable even in a noisy setting.
  void _buzz() {
    HapticFeedback.heavyImpact();
    HapticFeedback.vibrate();
    Future.delayed(
      const Duration(milliseconds: 110),
      () => HapticFeedback.vibrate(),
    );
  }

  // ── Single ────────────────────────────────────────────────────────────────

  /// Single mode: look the book up and drop straight into the edit form to add
  /// it, then return to the scanner for the next one. One Open Library
  /// doesn't have opens the form all the same, its ISBN filled in, to add by
  /// hand.
  Future<void> _handleSingle(String isbn) async {
    setState(() => _lookingUp = true);
    final (result, match) = await _find(isbn);
    if (!mounted) return;
    setState(() => _lookingUp = false);
    // The reader was leaving, or is being asked whether to: a form mustn't
    // open over that.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;

    if (result == null) {
      AppSnackbar.show(
        match == ScanMatch.offline
            ? "Couldn't reach Open Library, so fill in the details yourself"
            : 'Open Library has no book with that ISBN. Fill in the details '
                'yourself.',
      );
    }
    await _openForm(isbn, searchResult: result);
  }

  Future<void> _openForm(String isbn, {BookSearchResult? searchResult}) async {
    setState(() => _covered = true);
    var saved = false;
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookFormPage(
          searchResult: searchResult,
          initialIsbn: searchResult == null ? isbn : null,
          settingsViewModel: widget.settingsViewModel,
          onSave: (_) {
            saved = true;
            widget.onSaved();
          },
          addMethod: 'scan',
        ),
      ),
    );
    if (!mounted) return;
    // Not with books still queued from batch mode: they'd be lost.
    if (saved && widget.closeAfterSave && _queue.isEmpty) {
      Navigator.pop(context);
      return;
    }
    _holdOff(isbn);
    setState(() => _covered = false);
  }

  // ── Batch ─────────────────────────────────────────────────────────────────

  /// The book with [isbn], and whether it was found, missing or couldn't be
  /// asked for.
  Future<(BookSearchResult?, ScanMatch)> _find(String isbn) async {
    try {
      final result = await BookSearchService.lookupByIsbn(isbn);
      return (result, result == null ? ScanMatch.notFound : ScanMatch.found);
    } catch (_) {
      // Whatever went wrong, the lookup has to end: one that didn't would
      // hold up the scanner, or the whole batch.
      return (null, ScanMatch.offline);
    }
  }

  Future<void> _lookup(String isbn) async {
    _queue.startLookup(isbn);
    final item = await _scanItem(isbn);
    if (!mounted) return;
    _queue.finishLookup(isbn, item);
  }

  /// A queued book for [isbn]: matched, with its cover, series and
  /// description already on their way, or unmatched for the reader to fill
  /// in.
  Future<ScanItem> _scanItem(String isbn) async {
    final defaultType = widget.settingsViewModel.defaultBookTypeNotifier.value;
    final (result, match) = await _find(isbn);
    if (result == null) {
      return ScanItem.unmatched(isbn, match)..bookTypeId = defaultType;
    }
    final duplicate = await _bookRepo
        .doesBookExist(result.title, result.author)
        .catchError((_) => false);
    final item = ScanItem.found(isbn, result)
      // The format Open Library has for this edition, so a scanned audiobook
      // is one; the reader's usual format where it doesn't say.
      ..bookTypeId = result.edition?.bookTypeId ?? defaultType
      ..isDuplicate = duplicate;
    // Start downloading the cover now, while scanning continues, so it's a local
    // file by save time.
    final url = result.coverUrl ?? result.thumbnailUrl;
    if (url != null && url.isNotEmpty) {
      item.coverFetch = CoverService.downloadFromUrl(url).then((file) {
        if (!item.coverEdited) item.cover.value = file;
      });
    }
    item.seriesFetch = BookSearchService.seriesFor(
      edition: result.edition,
      workKey: result.workKey,
    ).then((series) {
      if (series == null || item.editedData != null) return;
      item.seriesName = series.name;
      item.seriesPosition = series.position;
    });
    item.descriptionFetch = BookSearchService.descriptionFor(
      edition: result.edition,
      workKey: result.workKey,
    ).then((text) => item.description = text);
    return item;
  }

  /// Looks a book that couldn't be reached up again, in its place.
  Future<void> _retry(ScanItem item) async {
    item.retrying = true;
    _queue.changed();
    final fresh = await _scanItem(item.isbn);
    if (!mounted) return;
    item.retrying = false;
    _queue.replace(item, fresh);
    if (fresh.match == ScanMatch.offline) {
      AppSnackbar.show("Still couldn't reach Open Library");
    }
  }

  /// Not while a single book is looked up: its form would open over the
  /// review.
  bool get _canReview =>
      _queue.items.isNotEmpty && !_covered && !_lookingUp && !_saving;

  Future<void> _openReview() async {
    setState(() => _covered = true);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => ScanReviewSheet(
        queue: _queue,
        settingsViewModel: widget.settingsViewModel,
        onRetry: _retry,
        onSaveAll: _saveAll,
      ),
    );
    if (!mounted) return;
    // A book still under the camera isn't another copy of itself.
    final last = _lastIsbn;
    if (_addsCopies && last != null) _holdOff(last);
    setState(() => _covered = false);
  }

  Future<void> _saveAll(List<int> tagIds) async {
    if (_saving) return;
    setState(() => _saving = true);

    final navigator = Navigator.of(context);
    final onSaved = widget.onSaved;
    final toSave = _queue.toAdd;
    final tagRepo = TagRepository();
    final now = DateTime.now().toIso8601String();
    final saved = <ScanItem>[];
    final failed = <ScanItem>[];
    // Works of the books saved with search's year, to be put right after.
    final yearsToRefine = <int, String>{};

    // Covers, series and descriptions were fetched while scanning, so this
    // is usually instant. One that fails, or takes longer than a cover is
    // given, just leaves the book without it.
    await Future.wait([
      for (final i in toSave)
        for (final fetch in i.fetches) fetch.catchError((_) {}),
    ]).timeout(const Duration(seconds: 20), onTimeout: () => const []);
    final seriesRepo = SeriesRepository();

    for (final item in toSave) {
      final coverPath = item.cover.value?.path;
      final Book book;
      final int id;
      try {
        book = _bookFor(item, now);
        // Joins a series the reader already has under any spelling of it.
        await seriesRepo.resolveNames([book]);
        id = await _bookRepo.addBook(book);
      } catch (_) {
        failed.add(item);
        continue;
      }
      saved.add(item);
      final r = item.result;
      if (item.editedData == null && r?.workKey != null) {
        yearsToRefine[id] = r!.workKey!;
      }
      AnalyticsService.instance
          .bookAdded(method: 'scan', bookTypeId: book.bookTypeId);
      if (book.shelfId == Shelf.finished) {
        AnalyticsService.instance.bookFinished(bookTypeId: book.bookTypeId);
      }
      // The book is in; a tag or cover that won't save isn't worth losing
      // it over.
      try {
        for (final tagId in {...tagIds, ...item.tagIds}) {
          await tagRepo.addTagToBook(id, tagId);
        }
        if (coverPath != null && await File(coverPath).exists()) {
          final path = await CoverService.saveFromPath(id, coverPath);
          await _bookRepo.updateCoverPath(id, path);
        }
      } catch (_) {}
    }

    // Not waited for: the books are saved, and their years land a moment
    // later. A book edited before saving already had its year settled there.
    PublishedYearService.instance.refine(yearsToRefine);
    if (saved.isNotEmpty) onSaved(); // books appear immediately, covers included
    if (!mounted) return;
    _queue.removeAll(saved);

    if (failed.isEmpty) {
      navigator.popUntil((route) => route.isFirst); // all the way to the library
      AppSnackbar.show(
          saved.length == 1 ? 'Added 1 book' : 'Added ${saved.length} books');
      return;
    }
    // Some didn't save: they stay queued, and the scanner stays open.
    setState(() => _saving = false);
    navigator.pop(); // the review sheet
    final couldnt = failed.length == 1 ? '1 book' : '${failed.length} books';
    AppSnackbar.show(
      saved.isEmpty
          ? "Couldn't add $couldnt. ${failed.length == 1 ? "It's" : "They're"} "
              'still in the list.'
          : 'Added ${saved.length}. $couldnt couldn\'t be added and '
              '${failed.length == 1 ? 'is' : 'are'} still in the list.',
      isError: true,
    );
  }

  /// [item] as a book to add: what the edit screen returned if it was
  /// opened, else the lookup with the batch's defaults.
  Book _bookFor(ScanItem item, String now) {
    if (item.editedData != null) {
      // Persist exactly what the edit screen returned (word count, review,
      // dates, duration, etc.), just stamping a fresh date_added.
      final data = Map<String, dynamic>.from(item.editedData!)
        ..['date_added'] = now
        ..remove('cover_path'); // cover saved below
      return Book.fromMap(data);
    }
    final r = item.result!;
    final edition = r.edition;
    final scanned = edition != null && edition.hasIsbn(item.isbnValue.trim())
        ? edition
        : null;
    return Book(
      title: item.title.trim().isEmpty ? r.title : item.title.trim(),
      author: item.author.trim().isEmpty ? r.author : item.author.trim(),
      pageCount: item.pageCount,
      rating: item.rating,
      isFavorite: item.isFavorite,
      bookTypeId: item.bookTypeId,
      dateAdded: now,
      // No finish date, even on Finished: a scanned shelf is mostly books
      // read long ago, and today would put them all in this year. The
      // book form doesn't guess one either.
      shelfId: item.shelfId,
      isbn: item.isbnValue.trim().isEmpty ? null : item.isbnValue.trim(),
      openLibraryKey: r.workKey,
      // The scanned edition, unless the ISBN was changed in review.
      openLibraryEditionKey: scanned?.key,
      editionPublisher: scanned?.publisher,
      editionYear: scanned?.year,
      firstPublished: r.firstPublishYear,
      coverShape: CoverShape.defaultFor(item.bookTypeId),
      durationMinutes:
          item.bookTypeId == BookType.audiobook ? edition?.durationMinutes : null,
      narrator: item.bookTypeId == BookType.audiobook ? edition?.narrator : null,
      seriesName: item.seriesName,
      seriesPosition: item.seriesName == null ? null : item.seriesPosition,
      description: item.description,
      // The scanned edition's, like its key.
      language: scanned?.language,
    );
  }

  /// Leaving with books queued asks first, so a stray back gesture can't
  /// lose a stack of scans.
  Future<void> _confirmLeave() async {
    final count = _queue.items.length + _queue.pending.length;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(count == 1 ? 'Discard 1 Book?' : 'Discard $count Books?'),
        content: const Text("The books you've scanned haven't been added yet."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Scanning'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Discard',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final batch = _mode == _ScanMode.batch;
    return ListenableBuilder(
      listenable: _queue,
      builder: (context, _) => PopScope(
        canPop: _queue.isEmpty && !_saving,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_saving) _confirmLeave();
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          extendBodyBehindAppBar: true,
          appBar: scannerAppBar(
            title: 'Scan Books',
            actions: [
              if (batch) _buildCopiesButton(Theme.of(context)),
              ScannerSwitchCameraButton(controller: _controller),
              ScannerTorchButton(controller: _controller),
            ],
          ),
          body: PageFrame(
            color: Colors.black,
            child: Stack(
            fit: StackFit.expand,
            children: [
              IsbnScannerView(
                controller: _controller,
                onIsbn: _onIsbn,
                paused: _covered || _saving,
                busy: _lookingUp,
                // One place in both modes, so a book lined up stays lined up
                // across a switch; high enough to clear the strip.
                windowY: -0.28,
                hint: !batch
                    ? 'Scan a book to add it'
                    : _allowCopies
                    ? 'Duplicates on: scan a book again to add a copy'
                    : 'Scan each book — they collect below',
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(top: kToolbarHeight + 8),
                  child: Align(
                    alignment: Alignment.topCenter,
                    // Not over the camera's error screen, where it does
                    // nothing.
                    child: ValueListenableBuilder(
                      valueListenable: _controller,
                      builder: (context, camera, _) => camera.error != null
                          ? const SizedBox.shrink()
                          : _buildModeToggle(Theme.of(context)),
                    ),
                  ),
                ),
              ),
              // In single mode too: books batched before a switch are still
              // there to review, rather than hidden until leaving asks
              // whether to discard them.
              Align(
                alignment: Alignment.bottomCenter,
                child: _buildCaptureBar(),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  /// Lets a book be scanned more than once, for a reader with several copies.
  /// Hidden until the camera runs, like the buttons beside it.
  Widget _buildCopiesButton(ThemeData theme) {
    return ValueListenableBuilder(
      valueListenable: _controller,
      builder: (context, camera, _) => !camera.isRunning
          ? const SizedBox.shrink()
          : IconButton(
              icon: const Icon(Icons.file_copy),
              tooltip: _allowCopies ? 'Block duplicates' : 'Allow duplicates',
              isSelected: _allowCopies,
              style: _allowCopies
                  ? IconButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                    )
                  : null,
              onPressed: () => setState(() => _allowCopies = !_allowCopies),
            ),
    );
  }

  Widget _buildModeToggle(ThemeData theme) {
    return SegmentedButton<_ScanMode>(
      showSelectedIcon: false,
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? theme.colorScheme.primary
              : Colors.black.withValues(alpha: 0.55),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? theme.colorScheme.onPrimary
              : Colors.white,
        ),
        side: WidgetStatePropertyAll(
          BorderSide(color: Colors.white.withValues(alpha: 0.4)),
        ),
        visualDensity: VisualDensity.compact,
      ),
      segments: const [
        ButtonSegment(
          value: _ScanMode.single,
          label: Text('Single'),
          // One book, and a stack of them: the same glyph, so the pair reads
          // as one choice.
          icon: Icon(Icons.add_box, size: 18),
        ),
        ButtonSegment(
          value: _ScanMode.batch,
          label: Text('Batch'),
          icon: Icon(Icons.library_add, size: 18),
        ),
      ],
      selected: {_mode},
      onSelectionChanged: (s) => setState(() => _mode = s.first),
    );
  }

  Widget _buildCaptureBar() {
    if (_queue.isEmpty) return const SizedBox.shrink();
    final count = _queue.items.length;
    final waiting = _queue.pending.length;
    return Container(
      color: Colors.black.withValues(alpha: 0.6),
      padding: EdgeInsets.fromLTRB(
        12,
        12,
        12,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 88,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final _ in _queue.pending) _thumb(child: _pendingThumb()),
                for (final item in _queue.items) _thumb(item: item),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _canReview ? _openReview : null,
              icon: const Icon(Icons.check),
              label: Text(
                count == 0
                    ? 'Looking up…'
                    : [
                        count == 1 ? 'Review 1 book' : 'Review $count books',
                        if (waiting > 0) '$waiting looking up',
                      ].join(' · '),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingThumb() => const Center(
    child: SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
    ),
  );

  /// One scan in the strip: its cover, a spinner while it's looked up, or a
  /// question mark when it needs filling in. Tapping opens the review.
  Widget _thumb({ScanItem? item, Widget? child}) {
    Widget content = child ?? const SizedBox.shrink();
    if (item != null) {
      content = ValueListenableBuilder<File?>(
        valueListenable: item.cover,
        builder: (_, file, _) {
          if (file != null) return Image.file(file, fit: BoxFit.cover);
          return Icon(
            item.needsDetails ? Icons.question_mark : Icons.menu_book,
            color: Colors.white54,
          );
        },
      );
    }
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: _canReview ? _openReview : null,
        child: AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: ColoredBox(
              color: Colors.white10,
              child: SizedBox.expand(child: content),
            ),
          ),
        ),
      ),
    );
  }
}
