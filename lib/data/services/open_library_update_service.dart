import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/series_repository.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/utils/series_title.dart';

/// A detail of a book Open Library can fill in or change.
enum BookDetail {
  cover,
  title,
  author,
  series,
  firstPublished,
  description,
  format,
  pages,
  length,
  narrator,
  isbn,
  language,
  publisher,
  editionYear,
}

/// One thing Open Library would change about a book: what the book has now
/// and what Open Library has, each as the page shows it, and [value] to
/// write — a String, an int, or for [BookDetail.series] a
/// `({String name, double? position})`.
class DetailChange {
  final BookDetail detail;
  final String label;

  /// Null when the book has none: the change adds rather than replaces.
  final String? current;
  final String proposed;
  final Object value;

  const DetailChange({
    required this.detail,
    required this.label,
    required this.current,
    required this.proposed,
    required this.value,
  });

  bool get adds => current == null;
}

/// What Open Library has for one book, set against what the book has — the
/// "Update from Open Library" page's contents. Everything is fetched before
/// anything is shown, so nothing arrives late.
class OpenLibraryUpdate {
  /// The edition looked up: the one saved with the book, else the one with
  /// its ISBN. Null when the book is known only by its work.
  final BookEdition? edition;
  final String? workKey;
  final List<DetailChange> changes;

  /// The edition Open Library has under the book's key or ISBN, when it's
  /// another kind of format — print for an audiobook, or the other way.
  /// It's someone else's copy, so its cover, length, ISBN and publisher
  /// aren't compared and it isn't linked: [edition] is null, and only the
  /// book's own details (author, series, description…) are listed.
  final BookEdition? otherFormat;

  const OpenLibraryUpdate({
    required this.edition,
    required this.workKey,
    required this.changes,
    this.otherFormat,
  });

  /// Open Library has nothing on this book at all.
  bool get notFound => edition == null && workKey == null;

  /// Whether the book page can look [book] up: it names an edition, an
  /// ISBN, or a work.
  static bool canCheck(Map<String, dynamic> book) =>
      _text(book['open_library_edition_key']) != null ||
      _text(book['open_library_key']) != null ||
      BookSearchService.asIsbn(_text(book['isbn']) ?? '') != null;

  /// Looks [book] up — a book row, or the edit form's fields in the same
  /// shape — and lists what differs. [hasCover] says whether the book has a
  /// cover now (the row's `cover_path` may be a path or a filename).
  ///
  /// Throws [BookSearchException] when Open Library can't be reached.
  static Future<OpenLibraryUpdate> check(
    Map<String, dynamic> book, {
    required bool hasCover,
  }) async {
    final editionKey = _text(book['open_library_edition_key']);
    final isbn = _text(book['isbn']);
    ({BookEdition edition, String? workKey})? found;
    if (editionKey != null && editionKey.startsWith('/books/')) {
      found = await BookSearchService.editionByKey(editionKey);
    }
    if (found == null && BookSearchService.asIsbn(isbn ?? '') != null) {
      found = await BookSearchService.editionByIsbn(isbn!);
    }
    final looked = found?.edition;
    final nowType = book['book_type_id'] as int?;
    final theirType = looked?.bookTypeId;
    final isOtherFormat = nowType != null &&
        theirType != null &&
        (nowType == BookType.audiobook) != (theirType == BookType.audiobook);
    final edition = isOtherFormat ? null : looked;
    final workKey = found?.workKey ?? _text(book['open_library_key']);
    if (edition == null && workKey == null) {
      return const OpenLibraryUpdate(edition: null, workKey: null, changes: []);
    }

    // The work's details, all at once; each is null when Open Library
    // doesn't say, never an error.
    final (author, series, description, year) = await (
      BookSearchService.authorFor(workKey),
      // Another format's edition still names the book's series and story.
      BookSearchService.seriesFor(edition: looked, workKey: workKey),
      BookSearchService.descriptionFor(edition: looked, workKey: workKey),
      BookSearchService.firstPublishedYear(workKey),
    ).wait;
    // Spelled the way the reader already has that series.
    final seriesName = series == null
        ? null
        : await SeriesRepository().existingName(series.name) ?? series.name;

    final changes = <DetailChange>[];
    void text(BookDetail detail, String label, String? now, String? theirs,
        {bool Function(String a, String b)? same}) {
      final current = _text(now);
      final proposed = _text(theirs);
      if (proposed == null) return;
      if (current != null &&
          (same ?? _sameText)(current, proposed)) {
        return;
      }
      changes.add(DetailChange(
        detail: detail,
        label: label,
        current: current,
        proposed: proposed,
        value: proposed,
      ));
    }

    void number(BookDetail detail, String label, int? now, int? theirs,
        {String Function(int)? show}) {
      if (theirs == null || theirs <= 0 || now == theirs) return;
      final shown = show ?? (n) => '$n';
      changes.add(DetailChange(
        detail: detail,
        label: label,
        current: now == null || now <= 0 ? null : shown(now),
        proposed: shown(theirs),
        value: theirs,
      ));
    }

    final cover = edition?.coverUrl;
    if (cover != null) {
      changes.add(DetailChange(
        detail: BookDetail.cover,
        label: 'Cover',
        current: hasCover ? 'Your cover' : null,
        proposed: 'Open Library cover',
        value: cover,
      ));
    }
    if (edition != null && edition.title.isNotEmpty) {
      // Without a Goodreads-style "(Series #1)" the series fields hold.
      text(BookDetail.title, 'Title', book['title'],
          SeriesTitle.parse(edition.title)?.title ?? edition.title);
    }
    text(BookDetail.author, 'Author', book['author'], author);

    if (series != null && seriesName != null) {
      final nowName = _text(book['series_name']);
      final nowPosition = (book['series_position'] as num?)?.toDouble();
      final sameName = nowName != null &&
          SeriesTitle.matchKey(nowName) == SeriesTitle.matchKey(seriesName);
      // A name without a number says nothing about the reader's number.
      final samePosition =
          series.position == null || series.position == nowPosition;
      if (!sameName || !samePosition) {
        changes.add(DetailChange(
          detail: BookDetail.series,
          label: 'Series',
          current: nowName == null ? null : _series(nowName, nowPosition),
          proposed: _series(seriesName, series.position ?? nowPosition),
          value: (
            name: seriesName,
            position: series.position ?? (sameName ? nowPosition : null),
          ),
        ));
      }
    }
    number(BookDetail.firstPublished, 'First published',
        book['first_published'] as int?, year);
    text(BookDetail.description, 'Description', book['description'],
        description,
        same: (a, b) => _squash(a) == _squash(b));

    if (edition != null) {
      final type = edition.bookTypeId;
      if (type != null && type != nowType) {
        changes.add(DetailChange(
          detail: BookDetail.format,
          label: 'Format',
          current: nowType == null
              ? null
              : BookEdition.bookTypeLabels[nowType - 1],
          proposed: BookEdition.bookTypeLabels[type - 1],
          value: type,
        ));
      }
      if (nowType == BookType.audiobook) {
        number(BookDetail.length, 'Length',
            book['duration_minutes'] as int?, edition.durationMinutes,
            show: _length);
        text(BookDetail.narrator, 'Narrator', book['narrator'],
            edition.narrator);
      } else {
        number(BookDetail.pages, 'Pages', book['page_count'] as int?,
            edition.pageCount);
      }
      // The book's own ISBN stands if it's one of this edition's.
      if (isbn == null || !edition.hasIsbn(isbn)) {
        text(BookDetail.isbn, 'ISBN', isbn, edition.isbn,
            same: (a, b) => edition.hasIsbn(a));
      }
      final language = edition.language;
      final nowLanguage = _text(book['language']);
      if (language != null &&
          (nowLanguage == null ||
              BookEdition.languageNameOf(nowLanguage) !=
                  BookEdition.languageNameOf(language))) {
        changes.add(DetailChange(
          detail: BookDetail.language,
          label: 'Language',
          current: nowLanguage == null
              ? null
              : BookEdition.languageNameOf(nowLanguage),
          proposed: BookEdition.languageNameOf(language),
          value: language,
        ));
      }
      text(BookDetail.publisher, 'Publisher', book['edition_publisher'],
          edition.publisher);
      number(BookDetail.editionYear, 'Edition published',
          book['edition_year'] as int?, edition.year);
    }
    return OpenLibraryUpdate(
      edition: edition,
      workKey: workKey,
      changes: changes,
      otherFormat: isOtherFormat ? looked : null,
    );
  }

  /// What Open Library has for the details [book] is missing — the "could
  /// be" on Library health, and what its "Review and add all" saves. Only
  /// additions, so [changes] all have no current value, and [apply] links
  /// the book to what was looked up, as [check]'s do.
  ///
  /// Lighter than [check]: only what's missing is looked up (the edition
  /// only for its own details, the editions list behind the first-published
  /// year only when that's missing), nothing that's there is compared, and
  /// author isn't asked for. Nor is a missing series, which may be missing
  /// on purpose, unless [withSeries]: an import's file may just not have it.
  ///
  /// Throws [BookSearchException] when Open Library can't be reached.
  static Future<OpenLibraryUpdate> additions(
    Map<String, dynamic> book, {
    required bool hasCover,
    bool withSeries = false,
  }) async {
    bool noText(String column) => _text(book[column]) == null;
    bool noNumber(String column) {
      final v = book[column];
      return v is! num || v <= 0;
    }

    final nowType = book['book_type_id'] as int?;
    final audio = nowType == BookType.audiobook;
    final wantsEdition = !hasCover ||
        (audio
            ? noNumber('duration_minutes') || noText('narrator')
            : noNumber('page_count')) ||
        noText('isbn') ||
        noText('edition_publisher') ||
        noNumber('edition_year') ||
        noText('language');
    final wantsDescription = noText('description');
    final wantsYear = noNumber('first_published');
    final wantsSeries = withSeries && noText('series_name');
    var workKey = _text(book['open_library_key']);
    if (!wantsEdition && !wantsDescription && !wantsYear && !wantsSeries) {
      return OpenLibraryUpdate(edition: null, workKey: workKey, changes: []);
    }

    final editionKey = _text(book['open_library_edition_key']);
    final isbn = _text(book['isbn']);
    ({BookEdition edition, String? workKey})? found;
    // The edition also finds the work when only the ISBN is known.
    if (wantsEdition || workKey == null) {
      if (editionKey != null && editionKey.startsWith('/books/')) {
        found = await BookSearchService.editionByKey(editionKey);
      }
      if (found == null && BookSearchService.asIsbn(isbn ?? '') != null) {
        found = await BookSearchService.editionByIsbn(isbn!);
      }
    }
    final looked = found?.edition;
    final theirType = looked?.bookTypeId;
    final isOtherFormat = nowType != null &&
        theirType != null &&
        (nowType == BookType.audiobook) != (theirType == BookType.audiobook);
    final edition = isOtherFormat ? null : looked;
    workKey = found?.workKey ?? workKey;

    final changes = <DetailChange>[];
    void add(BookDetail detail, String label, String shown, Object value) =>
        changes.add(DetailChange(
          detail: detail,
          label: label,
          current: null,
          proposed: shown,
          value: value,
        ));

    if (edition != null) {
      final cover = edition.coverUrl;
      if (!hasCover && cover != null) {
        add(BookDetail.cover, 'Cover', 'Open Library cover', cover);
      }
      if (audio) {
        final length = edition.durationMinutes ?? 0;
        if (noNumber('duration_minutes') && length > 0) {
          add(BookDetail.length, 'Length', _length(length), length);
        }
        final narrator = _text(edition.narrator);
        if (noText('narrator') && narrator != null) {
          add(BookDetail.narrator, 'Narrator', narrator, narrator);
        }
      } else {
        final pages = edition.pageCount ?? 0;
        if (noNumber('page_count') && pages > 0) {
          add(BookDetail.pages, 'Pages', '$pages', pages);
        }
      }
      final theirIsbn = edition.isbn;
      if (noText('isbn') && theirIsbn != null) {
        add(BookDetail.isbn, 'ISBN', theirIsbn, theirIsbn);
      }
      final publisher = _text(edition.publisher);
      if (noText('edition_publisher') && publisher != null) {
        add(BookDetail.publisher, 'Publisher', publisher, publisher);
      }
      final year = edition.year;
      if (noNumber('edition_year') && year != null) {
        add(BookDetail.editionYear, 'Edition published', '$year', year);
      }
      final language = edition.language;
      if (noText('language') && language != null) {
        add(BookDetail.language, 'Language',
            BookEdition.languageNameOf(language), language);
      }
    }
    // None of these throws: each is null on any failure.
    final (description, firstYear, series) = await (
      wantsDescription
          ? BookSearchService.descriptionFor(edition: looked, workKey: workKey)
          : Future<String?>.value(),
      wantsYear
          ? BookSearchService.firstPublishedYear(workKey)
          : Future<int?>.value(),
      wantsSeries
          ? BookSearchService.seriesFor(edition: looked, workKey: workKey)
          : Future<({String name, double? position})?>.value(),
    ).wait;
    if (series != null && !_isPublishersLine(series.name, looked?.publisher)) {
      // Spelled the way the reader already has that series.
      final name =
          await SeriesRepository().existingName(series.name) ?? series.name;
      add(BookDetail.series, 'Series', _series(name, series.position),
          (name: name, position: series.position));
    }
    if (firstYear != null && firstYear > 0) {
      add(BookDetail.firstPublished, 'First published', '$firstYear',
          firstYear);
    }
    final about = _text(description);
    if (about != null) {
      add(BookDetail.description, 'Description', about, about);
    }
    return OpenLibraryUpdate(
      edition: edition,
      workKey: workKey,
      changes: changes,
      otherFormat: isOtherFormat ? looked : null,
    );
  }

  /// Whether [series] is a publisher's line of reprints — "Dover thrift
  /// editions", "Penguin classics" — which Open Library lists the same way
  /// as a story's series. Told by its wording, or by naming [publisher] in
  /// full: one shared word isn't enough, or "Three Rivers Press" would rule
  /// out "The Three-Body Problem".
  static bool _isPublishersLine(String series, String? publisher) {
    Set<String> words(String s) =>
        s.toLowerCase().split(RegExp('[^a-z]+')).toSet();
    final name = words(series);
    const lines = {'classic', 'classics', 'edition', 'editions'};
    const generic = {
      '', 'a', 'and', 'book', 'books', 'co', 'company', 'group', 'house', //
      'inc', 'incorporated', 'limited', 'ltd', 'of', 'press', //
      'publications', 'publisher', 'publishers', 'publishing', 's', 'the',
    };
    final named = words(publisher ?? '').difference(generic);
    return name.any(lines.contains) ||
        (named.isNotEmpty && named.every(name.contains));
  }

  /// Saves the [chosen] changes to book [bookId], with the links to Open
  /// Library that go with them. Returns how many were saved — a cover that
  /// fails to download isn't. With none saved the book isn't linked either,
  /// unless [linkAnyway].
  Future<int> apply(
    int bookId,
    Iterable<DetailChange> chosen, {
    bool linkAnyway = false,
  }) async {
    final fields = <String, Object?>{};
    var saved = 0;
    for (final change in chosen) {
      final value = change.value;
      switch (change.detail) {
        case BookDetail.cover:
          final file = await CoverService.downloadFromUrl(value as String);
          if (file == null) continue;
          fields['cover_path'] = await CoverService.saveFromPath(bookId, file.path);
          // The new cover is a whole image: an original kept for re-cropping
          // the old one no longer applies.
          await CoverService.deleteOriginal(bookId);
        case BookDetail.series:
          final series = value as ({String name, double? position});
          fields['series_id'] = await SeriesRepository().idFor(series.name);
          fields['series_position'] = series.position;
        default:
          fields[_columns[change.detail]!] = value;
      }
      saved++;
    }
    if (saved == 0 && !linkAnyway) return 0;
    // The book is now linked to what it was compared with.
    if (workKey != null) fields['open_library_key'] = workKey;
    if (edition != null) fields['open_library_edition_key'] = edition!.key;
    await BookRepository().updateDetails(bookId, fields);
    return saved;
  }

  static const _columns = {
    BookDetail.title: 'title',
    BookDetail.author: 'author',
    BookDetail.firstPublished: 'first_published',
    BookDetail.description: 'description',
    BookDetail.format: 'book_type_id',
    BookDetail.pages: 'page_count',
    BookDetail.length: 'duration_minutes',
    BookDetail.narrator: 'narrator',
    BookDetail.isbn: 'isbn',
    BookDetail.language: 'language',
    BookDetail.publisher: 'edition_publisher',
    BookDetail.editionYear: 'edition_year',
  };

  static String _series(String name, double? position) => position == null
      ? name
      : '$name #${SeriesTitle.formatPosition(position)}';

  static String _length(int minutes) {
    final h = minutes ~/ 60;
    return h > 0 ? '${h}h ${minutes % 60}m' : '${minutes}m';
  }

  /// Equal but for case, spacing and trailing punctuation: the reader's
  /// "The Hunger Games" against Open Library's "The hunger games" isn't a
  /// change worth offering.
  static bool _sameText(String a, String b) {
    String norm(String s) => _squash(s)
        .toLowerCase()
        .replaceAll(RegExp(r'[\s.,;:!?]+$'), '');
    return norm(a) == norm(b);
  }

  static String _squash(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

  static String? _text(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
