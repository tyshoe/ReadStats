part of 'import_export_service.dart';

/// One record of a Bookmory (sembast) database: a store, the record's key
/// in it and its JSON value.
typedef BookmoryRecord = ({
  String store,
  String key,
  Map<String, dynamic> value,
});

/// Reading a Bookmory export's records into import candidates: books with
/// their reads, reading sessions, series, tags and cover links.
///
/// Bookmory publishes no format, so this follows what its exports hold
/// (December 2026). Stores appear only once a reader has used them:
/// - `books`: one record per book, with its `reads`, each holding the
///   timed sittings (`read_timer_list`) and progress updates
///   (`page_log_list`) logged during it;
/// - `series`, `collections`: names, by the keys books refer to them with;
/// - `notes`, `authors`, `publishers`, `tags`, `narrators` and app state:
///   not read (authors and the rest are repeated on each book; ReadStats
///   has nowhere for notes).
extension _BookmoryImport on ImportExportService {
  List<ImportCandidate> _bookmoryCandidates(List<BookmoryRecord> records) {
    final books = <Map<String, dynamic>>[];
    final collectionNames = <String, String>{}; // key → name
    final seriesNames = <String, String>{}; // key → name
    for (final r in records) {
      switch (r.store) {
        case 'books':
          books.add(r.value);
        case 'collections':
          collectionNames[r.key] = (r.value['name'] ?? '').toString();
        case 'series':
          seriesNames[r.key] = (r.value['name'] ?? '').toString().trim();
      }
    }

    final candidates = <ImportCandidate>[];
    for (final b in books) {
      try {
        // Each of Bookmory's reads becomes one here, with its own dates,
        // stars and review, in place of the one the row gives; its sessions
        // go with them.
        final reads = _bookmoryReads(b, 0);
        candidates.add(ImportCandidate(
          book: _bookFromBookmory(b, collectionNames, seriesNames),
          reads: reads,
          sessions: reads == null ? const [] : _bookmorySessions(b, 0),
          tags: _bookmoryTags(b['tags']),
          // Bookmory keeps only a link to the cover, downloaded once the
          // book is in.
          coverUrl: _nullableString(b['image']),
        ));
      } catch (e) {
        if (kDebugMode) print('Skipping Bookmory book: $e');
      }
    }
    return candidates;
  }

  Book _bookFromBookmory(
    Map<String, dynamic> b,
    Map<String, String> collectionNames,
    Map<String, String> seriesNames,
  ) {
    final reads = (b['reads'] as List?) ?? const [];
    final Map? lastRead = reads.isNotEmpty ? reads.last as Map : null;

    // Rating: last read's stars (fall back to book level). Bookmory writes 0.0
    // for unrated books, so treat only a positive value as a real rating.
    double? rating;
    final star = lastRead?['star'] ?? b['last_read_done_star'];
    if (star is num && star > 0) rating = star.toDouble();

    final status = _bookmoryStatus(b);
    final shelfId = switch (status) {
      'DONE' => Shelf.finished,
      'READING' => Shelf.currentlyReading,
      'GIVE_UP' => Shelf.unfinished,
      _ when _isPaused(status) => Shelf.currentlyReading,
      _ => Shelf.wantToRead,
    };

    // Readers who never used Bookmory's series still have the Goodreads
    // title it filled in: "A Thousand Broken Pieces (A Thousand Boy
    // Kisses, #2)". The title loses the series either way.
    final rawTitle = _nullableString(b['title']) ?? 'Unknown';
    final fromTitle = SeriesTitle.parse(rawTitle);
    final series = _bookmorySeries(b, seriesNames);

    final language = _nullableString(b['language']);
    final price = b['last_purchase_price'];

    return Book(
      title: fromTitle?.title ?? rawTitle,
      author: _bookmoryAuthor(b),
      wordCount: 0,
      pageCount: _bookmoryPageCount(b),
      rating: rating,
      isFavorite: _bookmoryIsFavorite(b, collectionNames),
      bookTypeId: _bookTypeIdFromBookmory(b['book_type']?.toString()),
      dateAdded: _bookmoryDate(b['created_at']) ?? _todayIso(),
      dateStarted: _bookmoryDate(b['first_read_start_date']),
      dateFinished: status == 'DONE'
          ? _bookmoryDate(b['last_read_done_date'])
          : null,
      isbn: _bookmoryIsbn(b['isbn']),
      userReview: _nullableString(lastRead?['comment']),
      shelfId: shelfId,
      seriesName: series?.name ?? fromTitle?.series,
      seriesPosition: series?.position ?? fromTitle?.position,
      narrator: _bookmoryNames(b['narrators']),
      editionPublisher: _nullableString(b['publisher']),
      editionYear: _bookmoryYear(b['publication_date']),
      description: _nullableString(b['description']),
      language: language == null ? null : BookEdition.languageCodeOf(language),
      pricePaid: price is num && price > 0 ? price.toDouble() : null,
      datePurchased: _bookmoryDate(b['last_purchase_date']),
    );
  }

  /// The series Bookmory files [b] under, by name, with its number there.
  /// A book in several takes the first by Bookmory's order.
  ({String name, double? position})? _bookmorySeries(
    Map<String, dynamic> b,
    Map<String, String> seriesNames,
  ) {
    double? number(Object? n) {
      final v = n is num ? n.toDouble() : double.tryParse('${n ?? ''}');
      return v != null && v >= 0 ? v : null;
    }

    final memberships = b['series_memberships'];
    if (memberships is Map && memberships.isNotEmpty) {
      final entries =
          memberships.entries
              .where((e) => seriesNames[e.key.toString()]?.isNotEmpty ?? false)
              .toList()
            ..sort((x, y) {
              int order(Object? v) => v is Map && v['order'] is num
                  ? (v['order'] as num).toInt()
                  : 0;
              return order(x.value).compareTo(order(y.value));
            });
      if (entries.isNotEmpty) {
        final e = entries.first;
        return (
          name: seriesNames[e.key.toString()]!,
          position: e.value is Map ? number((e.value as Map)['number']) : null,
        );
      }
    }
    final name = seriesNames[b['series_key']?.toString()];
    if (name == null || name.isEmpty) return null;
    return (
      name: name,
      position:
          number(b['series_number_decimal']) ?? number(b['series_number']),
    );
  }

  /// [b]'s reads, oldest first as Bookmory lists them, for book [bookId]; or
  /// null to keep the ones its row gives — when it has none, or one whose
  /// status isn't finished, reading, paused or given up.
  List<Read>? _bookmoryReads(Map<String, dynamic> b, int bookId) {
    final raw = (b['reads'] as List?) ?? const [];
    if (raw.isEmpty) return null;
    final made = DateTime.now().toIso8601String();
    final reads = <Read>[];
    for (final r in raw) {
      if (r is! Map) return null;
      final status = switch (r['status']?.toString()) {
        'DONE' => ReadStatus.finished,
        'READING' => ReadStatus.reading,
        'GIVE_UP' => ReadStatus.abandoned,
        final s? when _isPaused(s) => ReadStatus.reading,
        _ => null,
      };
      if (status == null) return null;
      final star = r['star'];
      final createdMs = r['created_at'];
      reads.add(
        Read(
          bookId: bookId,
          status: status,
          startedAt: _bookmoryDate(r['start']),
          finishedAt: status == ReadStatus.reading
              ? null
              : _bookmoryDate(r['end']),
          rating: star is num && star > 0 ? star.toDouble() : null,
          review: _nullableString(r['comment']),
          createdAt: _bookmoryTime(createdMs)?.toIso8601String() ?? made,
        ),
      );
    }
    return reads;
  }

  /// [b]'s reading sessions, for book [bookId]: one per timed sitting, with
  /// the pages of the progress update logged when it ended (Bookmory writes
  /// both at the same moment). Updates without a sitting become sessions
  /// of pages alone, but only on reads with several: a read's one update is
  /// usually the tap that finished it, not a sitting.
  ///
  /// Pages are left off audiobooks, which have no page to be on; a read
  /// tracked in percent has its percent turned into pages of the book.
  List<Session> _bookmorySessions(Map<String, dynamic> b, int bookId) {
    final audio =
        _bookTypeIdFromBookmory(b['book_type']?.toString()) ==
        BookType.audiobook;
    final sessions = <Session>[];
    for (final r in (b['reads'] as List?) ?? const []) {
      if (r is! Map) continue;
      final logs =
          [
            for (final l in (r['page_log_list'] as List?) ?? const [])
              if (l is Map && l['page'] is num && l['created_at'] is num) l,
          ]..sort(
            (x, y) =>
                (x['created_at'] as num).compareTo(y['created_at'] as num),
          );
      final timers = [
        for (final t in (r['read_timer_list'] as List?) ?? const [])
          if (t is Map && t['elapsed_sec'] is num) t,
      ];

      final total = _asInt(r['real_total_page']) ?? _bookmoryPageCount(b);
      int? pageOf(Map log) {
        final v = (log['page'] as num).toDouble();
        if ((log['page_type'] ?? r['page_type']) != 'PERCENT') return v.round();
        return total == null ? null : (v * total / 100).round();
      }

      final logAt = {
        for (final (i, l) in logs.indexed) (l['created_at'] as num).toInt(): i,
      };
      final used = <int>{};
      // The pages of update [i]: from the one before it (the start of the
      // book, for the first) to its own.
      (int, int)? pagesOf(int? i) {
        if (i == null || audio) return null;
        final end = pageOf(logs[i]);
        final start = i == 0 ? 0 : pageOf(logs[i - 1]);
        return end != null && start != null && end > start
            ? (start, end)
            : null;
      }

      void add(DateTime at, int? minutes, (int, int)? pages) {
        if ((minutes == null || minutes <= 0) && pages == null) return;
        sessions.add(
          Session(
            bookId: bookId,
            pagesRead: pages == null ? null : pages.$2 - pages.$1,
            durationMinutes: minutes != null && minutes > 0 ? minutes : null,
            date: at.toIso8601String(),
            startPage: pages?.$1,
            endPage: pages?.$2,
          ),
        );
      }

      for (final t in timers) {
        final at =
            _bookmoryTime(t['read_started_at']) ??
            _bookmoryTime(t['created_at']);
        if (at == null) continue;
        final i = logAt[(t['created_at'] as num?)?.toInt()];
        if (i != null) used.add(i);
        add(at, ((t['elapsed_sec'] as num) / 60).round(), pagesOf(i));
      }
      if (logs.length >= 2) {
        for (final (i, l) in logs.indexed) {
          if (used.contains(i)) continue;
          if (_bookmoryTime(l['created_at']) case final at?) {
            add(at, null, pagesOf(i));
          }
        }
      }
    }
    return sessions;
  }

  /// Bookmory's paused state. No export seen so far holds one, so this
  /// matches its likely spellings rather than one string.
  static bool _isPaused(String status) => status.toUpperCase().contains('PAUS');

  /// The print length: `total_page` is 100 on books tracked in percent, so
  /// only `real_total_page` counts there.
  int? _bookmoryPageCount(Map<String, dynamic> b) {
    final real = _asInt(b['real_total_page']);
    if (real != null && real > 0) return real;
    if (b['page_type'] == 'PERCENT') return null;
    final total = _asInt(b['total_page']);
    return total != null && total > 0 ? total : null;
  }

  /// An ISBN-10 or -13 from [value], without spaces or hyphens; null for
  /// anything else (an ASIN, a store's own id).
  String? _bookmoryIsbn(Object? value) {
    final s = (value ?? '')
        .toString()
        .replaceAll(RegExp(r'[\s-]'), '')
        .toUpperCase();
    return RegExp(r'^(\d{13}|\d{9}[\dX])$').hasMatch(s) ? s : null;
  }

  /// The year of a publication date, which Bookmory writes "2024/07/23".
  int? _bookmoryYear(Object? value) {
    if (value is num) return _bookmoryTime(value)?.year;
    final m = RegExp(r'^\s*(\d{4})').firstMatch('${value ?? ''}');
    final year = m == null ? null : int.parse(m[1]!);
    return year != null && year >= 1000 && year <= 2999 ? year : null;
  }

  /// A list of people as one line, "A, B"; null when there are none.
  String? _bookmoryNames(Object? value) {
    if (value is! List) return null;
    final names = value
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return names.isEmpty ? null : names.join(', ');
  }

  String _bookmoryAuthor(Map<String, dynamic> b) =>
      _bookmoryNames(b['authors']) ?? _nullableString(b['author']) ?? 'Unknown';

  String _bookmoryStatus(Map<String, dynamic> b) {
    final list = b['status_list'] as List?;
    if (list != null && list.isNotEmpty) return list.last.toString();
    final reads = b['reads'] as List?;
    if (reads != null && reads.isNotEmpty) {
      return ((reads.last as Map)['status'] ?? '').toString();
    }
    return b['wishlist'] == true ? 'WISHLIST' : '';
  }

  bool _bookmoryIsFavorite(
    Map<String, dynamic> b,
    Map<String, String> collectionNames,
  ) {
    final keys = (b['collection_keys'] as List?) ?? const [];
    for (final k in keys) {
      if (collectionNames[k.toString()]?.toLowerCase() == 'favorite') {
        return true;
      }
    }
    return false;
  }

  int _bookTypeIdFromBookmory(String? t) {
    switch (t?.toLowerCase()) {
      case 'audiobook':
        return BookType.audiobook;
      case 'ebook':
        return BookType.ebook;
      case 'hardcover':
        return BookType.hardback;
      case 'paperbook':
      default:
        return BookType.paperback;
    }
  }

  /// The tags in Bookmory's `#a #b` string.
  List<String> _bookmoryTags(Object? tagsField) {
    if (tagsField == null) return const [];
    return tagsField
        .toString()
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceFirst('#', '').trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
  }

  /// A Bookmory time (epoch milliseconds) on this device's clock, or null
  /// for none. Bookmory writes the largest date there is
  /// (8640000000000000) for "not yet", as on a book still being read.
  DateTime? _bookmoryTime(Object? ms) {
    if (ms is! num) return null;
    final v = ms.toInt();
    // Up to the year 9999.
    if (v <= 0 || v >= 253402300800000) return null;
    return DateTime.fromMillisecondsSinceEpoch(v);
  }

  /// A Bookmory time as a day. Its dates are kept on the device's clock
  /// rather than the time zone Bookmory recorded beside them, which can be
  /// wrong: a start typed as midnight in January, recorded with summer time.
  String? _bookmoryDate(Object? ms) =>
      _bookmoryTime(ms)?.toIso8601String().split('T')[0];

  String _todayIso() => DateTime.now().toIso8601String().split('T')[0];

  int? _asInt(dynamic v) =>
      v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');
}
