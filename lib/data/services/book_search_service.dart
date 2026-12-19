import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/utils/paragraphs.dart';
import 'package:read_stats/data/utils/series_title.dart';

/// Open Library couldn't be reached for an ISBN lookup — not the same as it
/// having no such book.
class IsbnLookupFailed implements Exception {
  const IsbnLookupFailed();

  @override
  String toString() => 'IsbnLookupFailed';
}

/// One published edition of a book, as Open Library records it. A work (the
/// book as written) has many: each printing, format and translation is its
/// own edition with its own cover, ISBN and page count.
class BookEdition {
  /// e.g. "/books/OL7353617M".
  final String key;
  final String title;
  final String? publisher;

  /// As entered on Open Library, which takes anything: "2003",
  /// "September 30, 2018", "xxxx".
  final String? publishDate;

  /// As entered: "Paperback", "Mass Market Paperback", "Audio CD"…
  final String? format;
  final int? pageCount;

  /// An audiobook's running time, where Open Library has it — see
  /// [durationFromNotes].
  final int? durationMinutes;

  /// Who reads an audiobook, comma-separated when there are several — see
  /// [narratorFrom].
  final String? narrator;
  final List<String> isbns;
  final int? coverId;

  /// Three-letter MARC code, e.g. "eng".
  final String? language;

  /// The series this edition names and its number in it, read from Open
  /// Library's free-text series line — see [SeriesTitle.parseListing].
  final String? seriesName;
  final double? seriesPosition;

  /// The edition's own description, usually the publisher's blurb — see
  /// [BookSearchService.cleanDescription]. Most editions have none; the
  /// work's is preferred where there is one (see
  /// [BookSearchService.descriptionFor]).
  final String? description;

  const BookEdition({
    required this.key,
    required this.title,
    this.publisher,
    this.publishDate,
    this.format,
    this.pageCount,
    this.durationMinutes,
    this.narrator,
    this.isbns = const [],
    this.coverId,
    this.language,
    this.seriesName,
    this.seriesPosition,
    this.description,
  });

  /// This edition with [other]'s details wherever this one has none.
  BookEdition filledFrom(BookEdition other) => BookEdition(
        key: key,
        title: title.isEmpty ? other.title : title,
        publisher: publisher ?? other.publisher,
        publishDate: publishDate ?? other.publishDate,
        format: format ?? other.format,
        pageCount: pageCount ?? other.pageCount,
        durationMinutes: durationMinutes ?? other.durationMinutes,
        narrator: narrator ?? other.narrator,
        isbns: isbns.isEmpty ? other.isbns : isbns,
        coverId: coverId ?? other.coverId,
        language: language ?? other.language,
        // Name and number go together: one series' number never goes on
        // another's name.
        seriesName: seriesName ?? other.seriesName,
        seriesPosition:
            seriesName == null ? other.seriesPosition : seriesPosition,
        description: description ?? other.description,
      );

  /// The series line that says the most: one with a number over one
  /// without. Null when the edition lists none.
  static ({String name, double? position})? seriesFrom(dynamic listed) {
    ({String name, double? position})? best;
    for (final line in _texts(listed)) {
      final parsed = SeriesTitle.parseListing(line);
      if (parsed == null) continue;
      if (parsed.position != null) return parsed;
      best ??= parsed;
    }
    return best;
  }

  /// "16h 12m", for an edition with a running time.
  String? get durationLabel {
    final minutes = durationMinutes;
    if (minutes == null) return null;
    final hours = minutes ~/ 60;
    return hours > 0 ? '${hours}h ${minutes % 60}m' : '${minutes}m';
  }

  /// An audiobook's running time in minutes, from an edition's notes. Open
  /// Library has no field for it: editions imported from audiobook sellers
  /// carry it in their free-text notes, in seconds, as "Duration: 58,341
  /// seconds". Null without that line, which is most audiobooks there.
  static int? durationFromNotes(dynamic notes) {
    // Notes come as text or as {type, value}.
    final text = notes is Map ? notes['value'] : notes;
    if (text is! String) return null;
    final match = RegExp(
      r'duration\s*:?\s*([\d,]+)\s*seconds?',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return null;
    final seconds = int.tryParse(match.group(1)!.replaceAll(',', ''));
    if (seconds == null || seconds <= 0) return null;
    return (seconds / 60).round();
  }

  /// An audiobook's narrators from an edition record, which names them one
  /// of two ways: among `contributors`, as {role: "Narrator/Reader", name},
  /// or among `contributions`, as "Rob Inglis (Narrator)". Null when it
  /// names none.
  static String? narratorFrom(Map<String, dynamic> map) {
    final role = RegExp(r'narrat|reader', caseSensitive: false);
    final names = <String>{};
    final contributors = map['contributors'];
    for (final entry in contributors is List ? contributors : const []) {
      if (entry is! Map) continue;
      final name = _text(entry['name']);
      if (name != null && role.hasMatch(_text(entry['role']) ?? '')) {
        names.add(name);
      }
    }
    final credit = RegExp(r'^(.+?)\s*\(([^)]*)\)$');
    for (final entry in _texts(map['contributions'])) {
      final match = credit.firstMatch(entry);
      if (match != null && role.hasMatch(match.group(2)!)) {
        names.add(match.group(1)!.trim());
      }
    }
    return names.isEmpty ? null : names.join(', ');
  }

  /// The 13-digit ISBN when there is one, as that is what barcodes carry.
  String? get isbn {
    if (isbns.isEmpty) return null;
    return isbns.firstWhere((i) => i.length == 13, orElse: () => isbns.first);
  }

  /// Whether [isbn] is one of this edition's, however it's written —
  /// "978-0-439-02352-8" matches "9780439023528".
  bool hasIsbn(String isbn) =>
      isbns.contains(BookSearchService.asIsbn(isbn) ?? isbn.trim());

  /// The edition details the app can fill a book from, each with whether
  /// this edition has it and, for the ones that read as text, what it says
  /// — its "6 of 7 details". An audiobook counts its narrator where a book
  /// counts pages, but not its length: Open Library almost never records
  /// one (about 1 edition in 100), so counting it would only keep every
  /// audiobook from being complete. What belongs to the book rather than
  /// the edition (author, series, description, first published) comes from
  /// its work, the same for every edition, so it isn't counted.
  List<({String label, bool has, String? value})> get detailChecks {
    ({String label, bool has, String? value}) text(String label, String? v) =>
        (label: label, has: v != null, value: v);
    final audio = bookTypeId == BookType.audiobook;
    final pages = pageCount;
    return [
      (label: 'Cover', has: coverId != null, value: null),
      text('Format', bookTypeId == null ? null : formatLabel),
      if (audio)
        text('Narrator', narrator)
      else
        text('Pages', pages == null || pages <= 0 ? null : '$pages'),
      text('Publisher', publisher),
      text('Published', year?.toString()),
      text('ISBN', isbn),
      text('Language', languageName),
    ];
  }

  /// Small cover for lists.
  String? get thumbnailUrl =>
      coverId == null ? null : BookSearchService.coverUrl(coverId!, 'M');

  /// Full-size cover, the one to save.
  String? get coverUrl =>
      coverId == null ? null : BookSearchService.coverUrl(coverId!, 'L');

  int? get year {
    final match = RegExp(r'\b(1[4-9]|20)\d\d\b').firstMatch(publishDate ?? '');
    return match == null ? null : int.parse(match.group(0)!);
  }

  /// The app's format for this edition (1 paperback, 2 hardback, 3 ebook,
  /// 4 audiobook), or null when Open Library's free text doesn't say.
  int? get bookTypeId {
    final f = (format ?? '').toLowerCase();
    if (f.isEmpty) return null;
    if (f.contains('audio') ||
        f.contains('mp3') ||
        f.contains('cassette') ||
        RegExp(r'\bcd\b').hasMatch(f)) {
      return 4;
    }
    if (f.contains('ebook') ||
        f.contains('e-book') ||
        f.contains('kindle') ||
        f.contains('epub') ||
        f.contains('electronic') ||
        f.contains('digital')) {
      return 3;
    }
    if (f.contains('hard') ||
        f.contains('cloth') ||
        f.contains('library binding') ||
        f.contains('gebunden')) {
      return 2;
    }
    if (f.contains('paper') ||
        f.contains('soft') ||
        f.contains('mass market') ||
        f.contains('pocket') ||
        f.contains('taschenbuch')) {
      return 1;
    }
    return null;
  }

  /// The format in the app's words where it maps to one, else as entered.
  String? get formatLabel {
    final id = bookTypeId;
    if (id != null) return bookTypeLabels[id - 1];
    final f = format?.trim() ?? '';
    return f.isEmpty ? null : f;
  }

  static const bookTypeLabels = ['Paperback', 'Hardback', 'eBook', 'Audiobook'];

  String? get languageName =>
      language == null ? null : languageNameOf(language!);

  /// The name of a language code, or the code itself where it isn't one of
  /// the common ones.
  static String languageNameOf(String code) =>
      _languageNames[code] ?? code.toUpperCase();

  /// The code Open Library writes for a language given by its English name
  /// ("English" → "eng") or already as one of the common codes; null for
  /// anything else.
  static String? languageCodeOf(String language) {
    final s = language.trim().toLowerCase();
    if (_languageNames.containsKey(s)) return s;
    for (final MapEntry(:key, :value) in _languageNames.entries) {
      if (value.toLowerCase() == s) return key;
    }
    return null;
  }

  /// "Penguin Books · 2003 · Paperback" — whichever of those are known.
  String get summary => [
        ?publisher,
        if (year != null) '$year',
        ?formatLabel,
      ].join(' · ');

  /// From an entry of `/works/…/editions.json` or `/isbn/….json`.
  static BookEdition? fromJson(Map<String, dynamic> map) {
    final key = map['key'];
    if (key is! String || key.isEmpty) return null;
    final languages = map['languages'];
    String? language;
    if (languages is List && languages.isNotEmpty) {
      final first = languages.first;
      final languageKey = first is Map ? first['key'] : null;
      if (languageKey is String) language = languageKey.split('/').last;
    }
    final pages = map['number_of_pages'];
    final series = seriesFrom(map['series']);
    return BookEdition(
      key: key,
      title: _text(map['title']) ?? '',
      publisher: _firstText(map['publishers']),
      publishDate: _text(map['publish_date']),
      format: _text(map['physical_format']),
      pageCount: pages is int && pages > 0 ? pages : null,
      durationMinutes: durationFromNotes(map['notes']),
      narrator: narratorFrom(map),
      // 13-digit first: see [isbn].
      isbns: [..._texts(map['isbn_13']), ..._texts(map['isbn_10'])],
      coverId: _firstCover(map['covers']),
      language: language,
      seriesName: series?.name,
      seriesPosition: series?.position,
      description: BookSearchService.cleanDescription(map['description']),
    );
  }

  /// From an `editions.docs` entry of a search result, whose fields are
  /// named and shaped differently (and carry no page count).
  static BookEdition? fromSearchDoc(Map<String, dynamic> map) {
    final key = map['key'];
    if (key is! String || key.isEmpty) return null;
    final cover = map['cover_i'];
    return BookEdition(
      key: key,
      title: _text(map['title']) ?? '',
      publisher: _firstText(map['publisher']),
      publishDate: _firstText(map['publish_date']),
      format: _firstText(map['format']),
      isbns: _texts(map['isbn']),
      coverId: cover is int && cover > 0 ? cover : null,
      language: _firstText(map['language']),
    );
  }

  static String? _text(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static List<String> _texts(dynamic value) => value is List
      ? value.map(_text).whereType<String>().toList()
      : const [];

  static String? _firstText(dynamic value) {
    final all = _texts(value);
    return all.isEmpty ? null : all.first;
  }

  /// Cover lists hold placeholders (-1, null) beside real ids.
  static int? _firstCover(dynamic value) {
    if (value is! List) return null;
    for (final id in value) {
      if (id is int && id > 0) return id;
    }
    return null;
  }

  /// Where editions in a language come in a list: English first, then the
  /// languages most readers of a mostly Western app read in — Western
  /// European, then the rest of Europe, then the widest-read elsewhere. Any
  /// other language comes after these, and no language at all comes last
  /// (on Open Library that's as often a translation as English).
  static int languageRank(String? code) {
    if (code == null) return _languageOrder.length + 1;
    return _languageOrder[code] ?? _languageOrder.length;
  }

  static const _languageOrder = {
    'eng': 0,
    'spa': 1,
    'fre': 2, 'fra': 2,
    'ger': 3, 'deu': 3,
    'por': 4,
    'ita': 5,
    'dut': 6, 'nld': 6,
    'pol': 7,
    'swe': 8,
    'nor': 9,
    'dan': 10,
    'fin': 11,
    'rus': 12,
    'ukr': 13,
    'cze': 14, 'ces': 14,
    'hun': 15,
    'rum': 16, 'ron': 16,
    'gre': 17, 'ell': 17,
    'tur': 18,
    'cat': 19,
    'chi': 20, 'zho': 20,
    'jpn': 21,
    'kor': 22,
    'ara': 23,
    'hin': 24,
    'heb': 25,
    'ind': 26,
    'vie': 27,
    'tha': 28,
    'lat': 29,
  };

  /// The languages offered for a book, most read first — one code each,
  /// where [_languageOrder] has two for some (bibliographic and
  /// terminological, "fre" and "fra").
  static List<String> get commonLanguages {
    final seen = <int>{};
    return [
      for (final e in _languageOrder.entries)
        if (seen.add(e.value)) e.key,
    ];
  }

  static const _languageNames = {
    'eng': 'English',
    'fre': 'French',
    'fra': 'French',
    'ger': 'German',
    'deu': 'German',
    'spa': 'Spanish',
    'ita': 'Italian',
    'por': 'Portuguese',
    'dut': 'Dutch',
    'nld': 'Dutch',
    'rus': 'Russian',
    'jpn': 'Japanese',
    'chi': 'Chinese',
    'zho': 'Chinese',
    'kor': 'Korean',
    'pol': 'Polish',
    'swe': 'Swedish',
    'dan': 'Danish',
    'nor': 'Norwegian',
    'fin': 'Finnish',
    'tur': 'Turkish',
    'ara': 'Arabic',
    'heb': 'Hebrew',
    'hin': 'Hindi',
    'gre': 'Greek',
    'ell': 'Greek',
    'cze': 'Czech',
    'ces': 'Czech',
    'hun': 'Hungarian',
    'rum': 'Romanian',
    'ron': 'Romanian',
    'ukr': 'Ukrainian',
    'cat': 'Catalan',
    'lat': 'Latin',
    'ind': 'Indonesian',
    'vie': 'Vietnamese',
    'tha': 'Thai',
  };
}

/// One page of a work's editions. [fetched] is how many entries the page
/// held, which can be more than [editions] if some couldn't be read.
class BookEditionsResponse {
  final int total;
  final int fetched;
  final List<BookEdition> editions;
  const BookEditionsResponse({
    required this.total,
    required this.fetched,
    required this.editions,
  });
}

class BookSearchResult {
  final String title;
  final String author;
  final int? pageCount;

  /// Small cover for lists, and [coverUrl] the same image full-size, which
  /// is the one to save.
  final String? thumbnailUrl;
  final String? coverUrl;

  /// Set only when the result is one known [edition]. A plain search finds
  /// works, and a work has no ISBN of its own.
  final String? isbn;

  /// The edition this result is, when it was found by its ISBN. Its cover,
  /// ISBN and page count then belong together. Null for a work, whose cover
  /// is Open Library's pick among all its editions.
  final BookEdition? edition;
  final int? firstPublishYear;
  final double? ratingsAverage;
  final int? ratingsCount;

  /// How many editions Open Library has of the work: what the edition
  /// picker will offer next.
  final int? editionCount;
  // e.g. "/works/OL12345W" — stable Open Library identifier
  final String? workKey;

  const BookSearchResult({
    required this.title,
    required this.author,
    this.pageCount,
    this.thumbnailUrl,
    this.coverUrl,
    this.isbn,
    this.edition,
    this.firstPublishYear,
    this.ratingsAverage,
    this.ratingsCount,
    this.editionCount,
    this.workKey,
  });

  /// This book as one [edition] of it: that edition's cover, ISBN, page
  /// count and title, which then all describe the same copy. Anything the
  /// edition doesn't record stays as the work has it.
  BookSearchResult withEdition(BookEdition edition, {String? workKey}) =>
      BookSearchResult(
        title: edition.title.isEmpty ? title : edition.title,
        author: author,
        pageCount: edition.pageCount ?? pageCount,
        thumbnailUrl: edition.thumbnailUrl ?? thumbnailUrl,
        coverUrl: edition.coverUrl ?? coverUrl,
        isbn: edition.isbn ?? isbn,
        edition: edition,
        firstPublishYear: firstPublishYear,
        ratingsAverage: ratingsAverage,
        ratingsCount: ratingsCount,
        editionCount: editionCount,
        workKey: workKey ?? this.workKey,
      );
}

class BookSearchResponse {
  final int totalFound;
  final List<BookSearchResult> results;
  const BookSearchResponse({required this.totalFound, required this.results});
}

class BookSearchException implements Exception {
  final String message;
  const BookSearchException(this.message);
  @override
  String toString() => message;
}

enum BookSearchScope {
  all('q', 'All'),
  title('title', 'Title'),
  author('author', 'Author'),
  subject('subject', 'Subject'),
  isbn('isbn', 'ISBN');

  final String param;
  final String label;
  const BookSearchScope(this.param, this.label);
}

enum BookSortOption {
  relevance('', 'Relevance'),
  trending('trending', 'Trending'),
  rating('rating', 'Top Rated'),
  readinglog('readinglog', 'Reading Log'),
  old('old', 'First Published'),
  newest('new', 'Most Recent'),
  random('random', 'Random');

  final String apiValue;
  final String label;
  const BookSortOption(this.apiValue, this.label);
}

class BookSearchService {
  static const String _searchBase = 'https://openlibrary.org/search.json';
  static const String _coverBase = 'https://covers.openlibrary.org/b/id';
  static const String _isbnBase = 'https://openlibrary.org/api/books';

  static const String _worksBase = 'https://openlibrary.org/works';
  static const String _editionByIsbnBase = 'https://openlibrary.org/isbn';

  static const String _fields =
      'key,title,author_name,number_of_pages_median,cover_i,'
      'first_publish_year,ratings_average,ratings_count,edition_count';

  /// Asked for only when searching by ISBN: the edition that ISBN is.
  static const String _editionFields =
      ',editions,editions.key,editions.title,editions.cover_i,editions.isbn,'
      'editions.language,editions.publisher,editions.publish_date,'
      'editions.format';

  static const int _pageSize = 20;
  static const int _editionsPageSize = 100;

  /// [size] is S, M or L. `default=false` makes a missing cover a 404; without
  /// it Open Library answers with a blank 1×1 image that would be saved as
  /// the cover.
  static String coverUrl(int coverId, String size) =>
      '$_coverBase/$coverId-$size.jpg?default=false';

  /// [text] as a bare ISBN (digits, or nine digits and an X), or null if it
  /// isn't one. Takes spaces and hyphens.
  static String? asIsbn(String text) {
    final clean = text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    return RegExp(r'^(\d{9}[\dX]|\d{13})$').hasMatch(clean) ? clean : null;
  }

  /// Throws [BookSearchException] on network or server errors.
  static Future<BookSearchResponse> search(
    String query, {
    BookSortOption sort = BookSortOption.relevance,
    BookSearchScope scope = BookSearchScope.all,
    int offset = 0,
  }) async {
    if (query.trim().isEmpty) {
      return const BookSearchResponse(totalFound: 0, results: []);
    }

    // A search by ISBN is a search for one edition, so ask which.
    final isbn = scope == BookSearchScope.isbn || scope == BookSearchScope.all
        ? asIsbn(query)
        : null;
    var url = '$_searchBase?${scope.param}=${Uri.encodeComponent(query)}&limit=$_pageSize&offset=$offset&fields=$_fields';
    if (isbn != null) url += _editionFields;
    if (sort.apiValue.isNotEmpty) url += '&sort=${sort.apiValue}';

    final http.Response response;
    try {
      response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
    } catch (e) {
      throw const BookSearchException('Check your connection and try again.');
    }
    if (response.statusCode != 200) {
      throw const BookSearchException('Something went wrong. Try again.');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final totalFound = (json['numFound'] as int?) ?? 0;
    final docs = json['docs'] as List<dynamic>? ?? [];
    final results = docs
        .map((doc) => _parseDoc(doc, isbn: isbn))
        .whereType<BookSearchResult>()
        .toList();

    // An ISBN finds one book or a couple, so the extra request each is cheap.
    if (isbn != null && offset == 0) {
      for (var i = 0; i < results.length && i < 3; i++) {
        results[i] = await _withEditionDetails(results[i]);
      }
    }

    return BookSearchResponse(totalFound: totalFound, results: results);
  }

  /// A search knows an edition's cover and ISBN but not its page count; all
  /// it has is the median across the work. This reads the edition's own
  /// record so the pages are that edition's too. On any failure the result
  /// is returned as it was.
  static Future<BookSearchResult> _withEditionDetails(
    BookSearchResult result,
  ) async {
    final edition = result.edition;
    if (edition == null || !RegExp(r'^/books/OL\d+M$').hasMatch(edition.key)) {
      return result;
    }
    final BookEdition? record;
    try {
      final json = await _getJson('https://openlibrary.org${edition.key}.json');
      record = json == null ? null : BookEdition.fromJson(json);
    } on BookSearchException {
      return result;
    }
    if (record == null) return result;
    return result.withEdition(edition.filledFrom(record));
  }

  /// A page of the editions of [workKey] ("/works/OL66554W"), from [offset].
  /// Open Library returns them in no useful order and can't filter or sort
  /// them, so narrowing down is the caller's job.
  ///
  /// Throws [BookSearchException] on network or server errors.
  static Future<BookEditionsResponse> editions(
    String workKey, {
    int offset = 0,
  }) async {
    final id = RegExp(r'OL\d+W').firstMatch(workKey)?.group(0);
    if (id == null) {
      return const BookEditionsResponse(total: 0, fetched: 0, editions: []);
    }
    final json = await _getJson(
      '$_worksBase/$id/editions.json?limit=$_editionsPageSize&offset=$offset',
    );
    final entries = json?['entries'];
    if (entries is! List) {
      return const BookEditionsResponse(total: 0, fetched: 0, editions: []);
    }
    final size = json?['size'];
    return BookEditionsResponse(
      total: size is int ? size : offset + entries.length,
      fetched: entries.length,
      editions: entries
          .whereType<Map<String, dynamic>>()
          .map(BookEdition.fromJson)
          .whereType<BookEdition>()
          .toList(),
    );
  }

  /// The edition with this [isbn] and the work it belongs to, or null if
  /// Open Library doesn't know the ISBN.
  ///
  /// Throws [BookSearchException] on network or server errors.
  static Future<({BookEdition edition, String? workKey})?> editionByIsbn(
    String isbn,
  ) async {
    final clean = asIsbn(isbn);
    if (clean == null) return null;
    final json = await _getJson('$_editionByIsbnBase/$clean.json');
    if (json == null) return null;
    final edition = BookEdition.fromJson(json);
    if (edition == null) return null;
    final works = json['works'];
    final work = works is List && works.isNotEmpty ? works.first : null;
    final workKey = work is Map ? work['key'] : null;
    return (
      // Open Library files some editions without the ISBN they were found by.
      edition: edition.hasIsbn(clean)
          ? edition
          : BookEdition(
              key: edition.key,
              title: edition.title,
              isbns: [clean, ...edition.isbns],
            ).filledFrom(edition),
      workKey: workKey is String ? workKey : null,
    );
  }

  /// The edition saved with a book ("/books/OL7353617M"), read afresh, and
  /// the work it belongs to — or null if Open Library no longer has it (a
  /// merged or deleted record).
  ///
  /// Throws [BookSearchException] on network or server errors.
  static Future<({BookEdition edition, String? workKey})?> editionByKey(
    String key,
  ) async {
    final id = RegExp(r'OL\d+M').firstMatch(key)?.group(0);
    if (id == null) return null;
    final json = await _getJson('https://openlibrary.org/books/$id.json');
    if (json == null) return null;
    final edition = BookEdition.fromJson(json);
    if (edition == null) return null;
    final works = json['works'];
    final work = works is List && works.isNotEmpty ? works.first : null;
    final workKey = work is Map ? work['key'] : null;
    return (edition: edition, workKey: workKey is String ? workKey : null);
  }

  /// What the book is about: the work's description — the book's, whatever
  /// the edition — else [edition]'s own, which is usually a publisher's
  /// blurb. Null when neither has one, or on any failure — a nicety, never
  /// an error.
  static Future<String?> descriptionFor({
    BookEdition? edition,
    String? workKey,
  }) async {
    final id =
        workKey == null ? null : RegExp(r'OL\d+W').firstMatch(workKey)?.group(0);
    if (id != null) {
      try {
        final work = await _getJson('$_worksBase/$id.json');
        final text = cleanDescription(work?['description']);
        if (text != null) return text;
      } catch (_) {
        // The edition's will do.
      }
    }
    return edition?.description;
  }

  /// A description as Open Library stores it — text, or {type, value} —
  /// as plain paragraphs. Records are written in Markdown by many hands, so
  /// this drops what doesn't read as prose: a "----------" tail ("Also
  /// contained in:" and its links), "([source][1])" credits and their
  /// "[1]: https://…" lines, link targets, emphasis marks, and the "###" of
  /// headings, which keep a paragraph of their own. A long block with no
  /// breaks is split where paragraphs most likely go (see
  /// [Paragraphs.guess]). Null when nothing is left.
  static String? cleanDescription(dynamic raw) {
    final value = raw is Map ? raw['value'] : raw;
    if (value is! String) return null;
    var s = value.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rule = RegExp(r'^\s*-{3,}\s*$', multiLine: true).firstMatch(s);
    if (rule != null) s = s.substring(0, rule.start);
    s = s
        .replaceAll(RegExp(r'^\s*\[\d+\]:\s*\S+.*$', multiLine: true), '')
        .replaceAll(
          RegExp(r'\(?\[source\]\[\d+\]\)?', caseSensitive: false),
          '',
        )
        // [text](url) and [text][1] → text
        .replaceAllMapped(
          RegExp(r'\[([^\]\n]+)\](?:\([^)\s]*\)|\[\d+\])'),
          (m) => m[1]!,
        )
        // ***both***, **bold**, *italic*, __bold__, _italic_ → plain
        .replaceAllMapped(
          RegExp(r'(\*{1,3}|_{1,3})(\S(?:[^*_\n]*\S)?)\1'),
          (m) => m[2]!,
        )
        // "### Plot Summary" → its own paragraph, "Plot Summary"
        .replaceAllMapped(
          RegExp(r'^[ \t]*#{1,6}[ \t]*(.+?)[ \t#]*$', multiLine: true),
          (m) => '\n${m[1]}\n',
        )
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    s = Paragraphs.guess(s);
    return s.isEmpty ? null : s;
  }

  /// The author of the work [workKey] — "Suzanne Collins" — or several,
  /// comma-separated. From the work rather than an edition, whose author
  /// list can lead with a translator or spell the name another way. Null if
  /// Open Library doesn't say, or can't be reached.
  static Future<String?> authorFor(String? workKey) async {
    final id =
        workKey == null ? null : RegExp(r'OL\d+W').firstMatch(workKey)?.group(0);
    if (id == null) return null;
    try {
      final work = await _getJson('$_worksBase/$id.json');
      final listed = work?['authors'];
      final names = <String>[];
      for (final entry in listed is List ? listed : const []) {
        final author = entry is Map ? entry['author'] : null;
        final key = author is Map ? author['key'] : null;
        if (key is! String || !RegExp(r'^/authors/OL\d+A$').hasMatch(key)) {
          continue;
        }
        final record = await _getJson('https://openlibrary.org$key.json');
        final name = BookEdition._text(record?['name']);
        if (name != null && !names.contains(name)) names.add(name);
      }
      return names.isEmpty ? null : names.join(', ');
    } catch (_) {
      return null;
    }
  }

  /// The series a book is in and its number, as far as Open Library knows:
  /// the [edition]'s own series line first, then the work's series record
  /// (which gives a number), then a "series:" subject (which doesn't). Null
  /// when none says, or on any failure — a nicety, never an error.
  static Future<({String name, double? position})?> seriesFor({
    BookEdition? edition,
    String? workKey,
  }) async {
    var name = edition?.seriesName;
    var position = edition?.seriesPosition;
    final id =
        workKey == null ? null : RegExp(r'OL\d+W').firstMatch(workKey)?.group(0);
    if ((name == null || position == null) && id != null) {
      try {
        final work = await _getJson('$_worksBase/$id.json');
        final listed = work?['series'];
        for (final entry in listed is List ? listed : const []) {
          if (entry is! Map) continue;
          final series = entry['series'];
          final key = series is Map ? series['key'] : null;
          if (key is! String || !RegExp(r'^/series/OL\d+L$').hasMatch(key)) {
            continue;
          }
          final record = await _getJson('https://openlibrary.org$key.json');
          final recordName = BookEdition._text(record?['name']);
          if (recordName == null) continue;
          // The work's number only counts for the series the edition names.
          if (name != null &&
              SeriesTitle.matchKey(name) != SeriesTitle.matchKey(recordName)) {
            continue;
          }
          name ??= recordName;
          final listedPosition = entry['position'];
          position ??= listedPosition == null
              ? null
              : SeriesTitle.parseNumber(listedPosition.toString());
          break;
        }
        if (name == null) {
          final subjects = BookEdition._texts(work?['subjects']);
          for (final subject in subjects) {
            if (subject.toLowerCase().startsWith('series:')) {
              name = SeriesTitle.parseListing(subject.substring(7))?.name;
              if (name != null) break;
            }
          }
        }
      } catch (_) {
        // Keep whatever the edition said.
      }
    }
    return name == null ? null : (name: name, position: position);
  }

  /// The year the work [workKey] first came out, from its editions' dates:
  /// the earliest year at least two editions agree on.
  ///
  /// Search's `first_publish_year` is simply the earliest date on any
  /// edition, so one mistyped record pulls it years early — Dark Age (2019)
  /// shows as 2015, Light Bringer (2023) as 2022 — and a series then looks
  /// out of release order. Agreement outvotes the stray record. A work with
  /// no year two editions share (a new book with one edition) takes its
  /// earliest. Null when there are no dates, or on any failure — a nicety,
  /// never an error.
  static Future<int?> firstPublishedYear(String? workKey) async {
    final id =
        workKey == null ? null : RegExp(r'OL\d+W').firstMatch(workKey)?.group(0);
    if (id == null) return null;
    try {
      // Up to a thousand editions: a classic has hundreds.
      final json = await _getJson('$_worksBase/$id/editions.json?limit=1000');
      final entries = json?['entries'];
      return agreedYear([
        for (final e in entries is List ? entries : const [])
          if (e is Map && e['publish_date'] is String) e['publish_date'] as String,
      ]);
    } catch (_) {
      return null;
    }
  }

  /// The Open Library work a book with no link most likely is: one whose
  /// title is [title] (ignoring case, punctuation and a leading "The") by an
  /// author sharing [author]'s surname, and of those the one with the most
  /// editions — the original rather than a translation, a box set or a
  /// one-edition duplicate. Null when nothing matches that closely, or on any
  /// failure.
  static Future<String?> findWorkKey(String title, String author) async {
    final wanted = _matchTitle(title);
    final surname = author.split(',').first.trim().split(' ').last.toLowerCase();
    if (wanted.isEmpty || surname.isEmpty) return null;
    try {
      final url = Uri.parse(_searchBase).replace(queryParameters: {
        'title': title,
        'author': author.split(',').first.trim(),
        'fields': 'key,title,author_name,edition_count',
        'limit': '20',
      });
      final docs = (await _getJson(url.toString()))?['docs'];
      String? best;
      var mostEditions = 0;
      for (final d in docs is List ? docs : const []) {
        if (d is! Map) continue;
        final authors = d['author_name'];
        final key = d['key'];
        final editions = (d['edition_count'] as num?)?.toInt() ?? 0;
        if (key is! String ||
            _matchTitle(d['title']?.toString() ?? '') != wanted ||
            authors is! List ||
            !authors.any((a) => a.toString().toLowerCase().contains(surname))) {
          continue;
        }
        if (best == null || editions > mostEditions) {
          best = key;
          mostEditions = editions;
        }
      }
      return best;
    } catch (_) {
      return null;
    }
  }

  /// [title] for comparing: lower case, letters and digits only, without a
  /// leading "The" — Open Library files "The Godhead Complex" as
  /// "Godhead Complex".
  static String _matchTitle(String title) => title
      .toLowerCase()
      .replaceFirst(RegExp(r'^\s*the\s+'), '')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// The earliest year at least two of [dates] fall in, else the earliest
  /// year among them — see [firstPublishedYear]. Dates are as Open Library
  /// writes them ("July 30, 2019", "2019-07-30", "25.07.2023", "2012?");
  /// years past next year are typos and left out.
  static int? agreedYear(Iterable<String> dates) {
    final latest = DateTime.now().year + 1;
    final counts = <int, int>{};
    for (final d in dates) {
      final match = RegExp(r'(?<!\d)(1[4-9]\d\d|20\d\d)(?!\d)').firstMatch(d);
      final year = match == null ? null : int.parse(match.group(1)!);
      if (year != null && year <= latest) {
        counts[year] = (counts[year] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) return null;
    final years = counts.keys.toList()..sort();
    return years.firstWhere((y) => counts[y]! >= 2, orElse: () => years.first);
  }

  /// Answers kept for a few minutes, by URL: one lookup reads the same work
  /// record for its description, series and author, and Open Library asks
  /// apps to cache. Only successes are kept (404s included), never errors.
  static final _cache = <String, ({DateTime at, Map<String, dynamic>? json})>{};
  static const _cacheFor = Duration(minutes: 10);
  static const _cacheSize = 60;

  /// The JSON object at [url], or null if there is nothing there (404).
  static Future<Map<String, dynamic>?> _getJson(String url) async {
    final cached = _cache[url];
    if (cached != null && DateTime.now().difference(cached.at) < _cacheFor) {
      return cached.json;
    }
    final json = await _fetchJson(url);
    _cache.remove(url); // re-added last, so the oldest go first
    if (_cache.length >= _cacheSize) _cache.remove(_cache.keys.first);
    _cache[url] = (at: DateTime.now(), json: json);
    return json;
  }

  static Future<Map<String, dynamic>?> _fetchJson(String url) async {
    final http.Response response;
    try {
      response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
    } catch (e) {
      throw const BookSearchException('Check your connection and try again.');
    }
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw const BookSearchException('Something went wrong. Try again.');
    }
    try {
      final json = jsonDecode(response.body);
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      throw const BookSearchException('Something went wrong. Try again.');
    }
  }

  /// Search Open Library for cover images matching [query], returning distinct
  /// large cover URLs (one per edition that has a cover). Used by the cover
  /// picker so the user can browse and attach a cover independent of the book's
  /// other metadata.
  ///
  /// Throws [BookSearchException] on network or server errors.
  static Future<List<String>> searchCovers(String query, {int offset = 0}) async {
    if (query.trim().isEmpty) return [];

    final url = '$_searchBase?q=${Uri.encodeComponent(query.trim())}'
        '&limit=$_pageSize&offset=$offset&fields=cover_i';

    final http.Response response;
    try {
      response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
    } catch (e) {
      throw const BookSearchException('Check your connection and try again.');
    }
    if (response.statusCode != 200) {
      throw const BookSearchException('Something went wrong. Try again.');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final docs = json['docs'] as List<dynamic>? ?? [];

    // Preserve order but drop duplicates and editions without a cover.
    final ids = <int>{};
    for (final doc in docs) {
      final id = (doc as Map<String, dynamic>)['cover_i'];
      if (id is int) ids.add(id);
    }
    return ids.map((id) => coverUrl(id, 'L')).toList();
  }

  /// The book with [isbn], or null when Open Library has none. Throws
  /// [IsbnLookupFailed] when it couldn't be asked — offline, timed out or
  /// down — so a caller can say so rather than "not found".
  static Future<BookSearchResult?> lookupByIsbn(String isbn) async {
    final clean = isbn.replaceAll(RegExp(r'[^\dX]'), '');
    if (clean.isEmpty) return null;
    // Asked for alongside: the edition's own record has what this lookup
    // leaves out — its format, its work, an audiobook's length and reader. The
    // lookup stands without it if it fails.
    final record = editionByIsbn(clean).then<
        ({BookEdition edition, String? workKey})?>(
      (found) => found,
      onError: (_) => null,
    );
    final uri = Uri.parse('$_isbnBase?bibkeys=ISBN:$clean&format=json&jscmd=data');
    final http.Response response;
    try {
      response = await http.get(uri).timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const IsbnLookupFailed();
    }
    if (response.statusCode != 200) throw const IsbnLookupFailed();
    try {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final entry = json['ISBN:$clean'] as Map<String, dynamic>?;
      if (entry == null) return null;

      final title = entry['title'] as String? ?? '';
      if (title.isEmpty) return null;

      final authors = (entry['authors'] as List<dynamic>?)
              ?.map((a) => (a as Map<String, dynamic>)['name'] as String? ?? '')
              .where((n) => n.isNotEmpty)
              .toList() ??
          [];

      final pageCount = entry['number_of_pages'] as int?;
      final cover = entry['cover'] as Map<String, dynamic>?;
      final large = cover?['large'] as String?;
      final publishers = entry['publishers'];
      final publisher = publishers is List && publishers.isNotEmpty
          ? (publishers.first as Map<String, dynamic>)['name'] as String?
          : null;

      final listed = BookEdition(
        key: entry['key'] as String? ?? '',
        title: title,
        publisher: publisher,
        publishDate: entry['publish_date'] as String?,
        pageCount: pageCount,
        durationMinutes: BookEdition.durationFromNotes(entry['notes']),
        isbns: [clean],
      );
      final found = await record;

      return BookSearchResult(
        title: title,
        author: authors.join(', '),
        pageCount: pageCount,
        thumbnailUrl: cover?['medium'] as String?,
        coverUrl: large == null ? null : '$large?default=false',
        isbn: clean,
        edition: found == null ? listed : listed.filledFrom(found.edition),
        workKey: found?.workKey,
      );
    } catch (_) {
      return null;
    }
  }

  /// [isbn] is the ISBN searched for, if the search was for one: the result
  /// is then that edition, with its own cover and title, not the work's.
  static BookSearchResult? _parseDoc(dynamic doc, {String? isbn}) {
    try {
      final map = doc as Map<String, dynamic>;
      BookEdition? edition;
      if (isbn != null) {
        final found = (map['editions'] as Map<String, dynamic>?)?['docs'];
        for (final entry in found is List ? found : const []) {
          final candidate = entry is Map<String, dynamic>
              ? BookEdition.fromSearchDoc(entry)
              : null;
          if (candidate != null && candidate.hasIsbn(isbn)) {
            edition = candidate;
            break;
          }
        }
      }
      final workTitle = (map['title'] as String?) ?? '';
      final title =
          edition != null && edition.title.isNotEmpty ? edition.title : workTitle;
      if (title.isEmpty) return null;

      final authors = (map['author_name'] as List<dynamic>?)?.cast<String>() ?? [];
      final pageCount = map['number_of_pages_median'] as int?;
      final firstPublishYear = map['first_publish_year'] as int?;
      final ratingsAverage = (map['ratings_average'] as num?)?.toDouble();
      final ratingsCount = map['ratings_count'] as int?;
      final editionCount = map['edition_count'] as int?;
      final workKey = map['key'] as String?;

      // The edition's cover where it has one. A work's own cover is one Open
      // Library picked from its editions, so it is no particular edition's —
      // and neither is any one ISBN, which is why a work carries none.
      final coverId = edition?.coverId ?? map['cover_i'];

      return BookSearchResult(
        title: title,
        author: authors.join(', '),
        pageCount: pageCount,
        thumbnailUrl: coverId is int ? coverUrl(coverId, 'M') : null,
        coverUrl: coverId is int ? coverUrl(coverId, 'L') : null,
        isbn: edition?.isbn,
        edition: edition,
        firstPublishYear: firstPublishYear,
        ratingsAverage: ratingsAverage,
        ratingsCount: ratingsCount,
        editionCount: editionCount,
        workKey: workKey,
      );
    } catch (_) {
      return null;
    }
  }
}
