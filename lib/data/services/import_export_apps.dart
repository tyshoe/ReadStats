part of 'import_export_service.dart';

/// The reading apps a library can be imported from.
enum ImportSource {
  goodreads('Goodreads', 'goodreads'),
  bookmory('Bookmory', 'bookmory');

  /// The app's name, as the import sheet shows it.
  final String label;

  /// What analytics hears the import came from.
  final String analytics;

  const ImportSource(this.label, this.analytics);
}

/// Why a book in an import looks like one already in the library.
enum ImportMatch { isbn, titleAndAuthor }

/// Where one book of an import has got to.
enum ImportBookStatus { waiting, adding, added, failed }

/// One book an import found, read but not yet written: everything that
/// goes in with it. Its reads and sessions name book 0 until it is added.
class ImportCandidate {
  final Book book;

  /// The reads the app kept, in place of the one the book's row gives;
  /// null to keep that one.
  final List<Read>? reads;

  /// Goodreads' Read Count: how many times the book was read, of which
  /// only the last has dates.
  final int readCount;

  final List<Session> sessions;
  final List<String> tags;

  /// Where the app's cover is, to download once the book is in.
  final String? coverUrl;

  /// Set by [ImportFromApps.checkAgainstLibrary]: how this matches a book
  /// already in the library, or null for a new one.
  ImportMatch? match;

  ImportCandidate({
    required this.book,
    this.reads,
    this.readCount = 0,
    this.sessions = const [],
    this.tags = const [],
    this.coverUrl,
  });

  /// How many times the app says the book was read.
  int get timesRead => reads?.length ?? (readCount > 1 ? readCount : 0);
}

/// What an import added.
class ImportOutcome {
  final int books;
  final int sessions;
  final int covers;

  /// Tags the import had to make; those the library had are only linked.
  final int newTags;
  final int failed;

  const ImportOutcome({
    required this.books,
    required this.sessions,
    required this.covers,
    required this.newTags,
    required this.failed,
  });
}

/// An import from another reading app, in two halves so the reader can
/// choose what comes in: [readImport] reads a file into candidates, writing
/// nothing; [importCandidates] adds the ones chosen, on top of the library.
extension ImportFromApps on ImportExportService {
  /// How many covers download at once.
  static const _coverDownloads = 5;

  /// Asks for [source]'s export file and reads its books, each checked
  /// against the library. Null when no file was chosen; throws, with a
  /// message for the reader, when the file isn't one [source] makes.
  Future<List<ImportCandidate>?> readImport(
    ImportSource source, {
    ImportProgressCallback? onProgress,
  }) async {
    try {
      final result = await _pickFile(onProgress);
      final path = result?.files.single.path;
      if (path == null) return null;
      onProgress?.call(const ImportProgress('Reading the file…'));
      final bytes = await File(path).readAsBytes();
      final candidates = switch (source) {
        ImportSource.goodreads => _goodreadsCandidates(
          _parseGoodreadsCSV(utf8.decode(bytes, allowMalformed: true)),
        ),
        ImportSource.bookmory => await _bookmoryCandidatesFromFile(bytes),
      };
      if (candidates.isEmpty) {
        throw const ImportFileException('No books found in this file.');
      }
      final benchCheck = Stopwatch()..start(); // BENCH
      await checkAgainstLibrary(candidates);
      // ignore: avoid_print
      print('BENCH after check=${benchCheck.elapsedMilliseconds}ms'); // BENCH
      return candidates;
    } finally {
      clearPickedFiles();
    }
  }

  /// Marks each of [candidates] that matches a book in the library — by
  /// ISBN, or by title and author ignoring case and spacing — in one query.
  Future<void> checkAgainstLibrary(List<ImportCandidate> candidates) async {
    final isbns = <String>{};
    final names = <String>{};
    for (final row in await bookRepository.getBookIdentities()) {
      final isbn = _isbnKey(row['isbn']);
      if (isbn != null) isbns.add(isbn);
      names.add(_nameKey(row['title'], row['author']));
    }
    for (final c in candidates) {
      final isbn = _isbnKey(c.book.isbn);
      c.match = isbn != null && isbns.contains(isbn)
          ? ImportMatch.isbn
          : names.contains(_nameKey(c.book.title, c.book.author))
          ? ImportMatch.titleAndAuthor
          : null;
    }
  }

  /// Adds [chosen] to the library one by one, telling [onBook] as each
  /// starts and lands or fails, then downloads their covers a few at a
  /// time, telling [onCovers] how many are through. The library hears once,
  /// at the end, rather than after every row.
  Future<ImportOutcome> importCandidates(
    List<ImportCandidate> chosen,
    ImportSource source, {
    void Function(int index, ImportBookStatus status, [String? error])? onBook,
    void Function(int done, int total)? onCovers,
  }) {
    return TableChangeNotifier.holdDuring(() async {
      final readRepository = ReadRepository();
      final seriesRepository = SeriesRepository();
      final tagIds = {
        for (final t in await tagRepository.getAllTags())
          if (t.id != null) t.name.toLowerCase(): t.id!,
      };
      var books = 0, sessions = 0, newTags = 0, failed = 0;
      final covers = <(int, String)>[];
      final benchBooks = Stopwatch()..start(); // BENCH

      for (final (i, c) in chosen.indexed) {
        onBook?.call(i, ImportBookStatus.adding);
        try {
          final book = c.book;
          await seriesRepository.resolveNames([book]);
          final id = await bookRepository.addBook(book);
          book.id = id;

          if (c.reads case final reads?) {
            // Sessions go in first so the reads take them, each to the
            // read it falls in.
            if (c.sessions.isNotEmpty) {
              await sessionRepository.addSessionsBatch([
                for (final s in c.sessions) _sessionOf(s, id),
              ]);
              sessions += c.sessions.length;
            }
            await readRepository.importReads(id, [
              for (final r in reads) r.copyWith(bookId: id),
            ]);
          } else if (c.readCount > 1) {
            // A book read more times than its one pair of dates shows gets
            // the earlier reads, undated (ImportedReads.withEarlierReads).
            final reads = await readRepository.getReads(id);
            final all = ImportedReads.withEarlierReads(
              reads,
              readCount: c.readCount,
              shelfId: book.shelfId,
            );
            if (all.length > reads.length) {
              await readRepository.importReads(id, all);
            }
          }

          final links = <int>{};
          for (final name in c.tags) {
            final key = name.toLowerCase();
            var tagId = tagIds[key];
            if (tagId == null) {
              try {
                tagId = await tagRepository.createTag(Tag(name: name));
                newTags++;
              } on TagAlreadyExistsException {
                tagId = (await tagRepository.searchTags(
                  name,
                )).where((t) => t.name.toLowerCase() == key).firstOrNull?.id;
              }
              if (tagId != null) tagIds[key] = tagId;
            }
            if (tagId != null) links.add(tagId);
          }
          if (links.isNotEmpty) await tagRepository.addTagsToBook(id, links);

          if (c.coverUrl case final url? when url.startsWith('http')) {
            covers.add((id, url));
          }
          books++;
          onBook?.call(i, ImportBookStatus.added);
        } catch (e) {
          failed++;
          if (kDebugMode) print('Import: skipping a book: $e');
          onBook?.call(i, ImportBookStatus.failed, _bookError(e));
        }
      }

      benchBooks.stop(); // BENCH
      final benchCovers = Stopwatch()..start(); // BENCH
      final coversAdded = await _downloadCovers(covers, onCovers);
      // ignore: avoid_print
      print('BENCH after books=${benchBooks.elapsedMilliseconds}ms ' // BENCH
          'covers=${benchCovers.elapsedMilliseconds}ms added=$books ' // BENCH
          'covers=$coversAdded sessions=$sessions'); // BENCH
      if (books > 0) AnalyticsService.instance.dataImported(source.analytics);
      return ImportOutcome(
        books: books,
        sessions: sessions,
        covers: coversAdded,
        newTags: newTags,
        failed: failed,
      );
    });
  }

  /// Downloads each book's cover, [_coverDownloads] at a time; returns how
  /// many landed. One that fails leaves its book without a cover.
  Future<int> _downloadCovers(
    List<(int, String)> covers,
    void Function(int done, int total)? onCovers,
  ) async {
    if (covers.isEmpty) return 0;
    var next = 0, done = 0, added = 0;
    onCovers?.call(0, covers.length);
    Future<void> worker() async {
      while (next < covers.length) {
        final (id, url) = covers[next++];
        try {
          final file = await CoverService.downloadFromUrl(url);
          if (file != null) {
            final path = await CoverService.saveFromPath(id, file.path);
            await bookRepository.updateCoverPath(id, path);
            added++;
          }
        } catch (e) {
          if (kDebugMode) print('Import: no cover for book $id: $e');
        }
        onCovers?.call(++done, covers.length);
      }
    }

    await Future.wait([
      for (var i = 0; i < _coverDownloads && i < covers.length; i++) worker(),
    ]);
    return added;
  }

  static Session _sessionOf(Session s, int bookId) => Session(
    bookId: bookId,
    pagesRead: s.pagesRead,
    durationMinutes: s.durationMinutes,
    date: s.date,
    notes: s.notes,
    startPage: s.startPage,
    endPage: s.endPage,
    startPosition: s.startPosition,
    endPosition: s.endPosition,
  );

  /// A failed book's reason, short enough for its row.
  static String _bookError(Object e) {
    final text = e.toString().replaceFirst(RegExp(r'^\w*Exception:\s*'), '');
    return text.length > 120 ? '${text.substring(0, 117)}…' : text;
  }

  static String? _isbnKey(Object? isbn) {
    final s = (isbn ?? '').toString().replaceAll(RegExp(r'[^0-9Xx]'), '');
    return s.length == 10 || s.length == 13 ? s.toUpperCase() : null;
  }

  static String _nameKey(Object? title, Object? author) {
    String norm(Object? v) => (v ?? '')
        .toString()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '${norm(title)}\u0000${norm(author)}';
  }
}

/// A file an import can't read, with a message for the reader.
class ImportFileException implements Exception {
  final String message;
  const ImportFileException(this.message);

  @override
  String toString() => message;
}
