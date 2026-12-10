import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';

/// One completed read of a book: when it ended (null when that isn't known),
/// when it began, and the rating that read was given. [readId] is null for a
/// book row with no reads behind it.
typedef Completion = ({
  int? readId,
  DateTime? startedAt,
  DateTime? finishedAt,
  double? rating,
});

/// Whether a book has been read to the end, how many times, and when — the
/// one rule every count of finished books uses, so Profile, Statistics, the
/// monthly recap, Wrapped, goals, seasons and the activity feed can't
/// disagree.
///
/// Every finished read is a completion: a book read twice counts twice, each
/// time in the year, month and season its read ended in. A finished read
/// without a finish date counts toward lifetime totals only. Abandoned reads,
/// and the one being read now, never count.
///
/// A book row brings its finished reads in [column] (see [finishedReadsSql]).
/// A row without that column — one built in memory, or by a query that
/// doesn't join reads — falls back to what the row itself says, the rule from
/// before reads, which gives the same answer for a book read once:
///
/// * Finished, with or without a date.
/// * Any other shelf but Unfinished, with a finish date.
///
/// The shelf on its own still answers "where is this book now" — series
/// progress, which books take sessions, the shelf button. This answers "has it
/// been read, and when".
abstract final class ReadState {
  /// The book row column [finishedReadsSql] fills.
  static const column = 'finished_reads';

  /// A column for a books query, under [alias], listing the book's finished
  /// reads for [completions] to read.
  static String finishedReadsSql([String alias = 'b']) =>
      "(SELECT group_concat(r.id || '|' || COALESCE(r.started_at, '') || '|' "
      "|| COALESCE(r.finished_at, '') || '|' || COALESCE(r.rating, ''), ';') "
      'FROM reads r WHERE r.book_id = $alias.id '
      'AND r.status = $finishedStatus) AS $column';

  /// The book row column [readsListSql] fills.
  static const readsColumn = 'reads_list';

  /// A column for a books query, under [alias], listing every read of the
  /// book — finished, given up and going on — for [readsOf].
  static String readsListSql([String alias = 'b']) =>
      "(SELECT group_concat(r.id || '|' || r.status || '|' "
      "|| COALESCE(r.started_at, '') || '|' || COALESCE(r.finished_at, '') "
      "|| '|' || COALESCE(r.created_at, ''), ';') "
      'FROM reads r WHERE r.book_id = $alias.id) AS $readsColumn';

  /// Every read of [book], a books row, in no particular order (without
  /// ratings or reviews); null when the row didn't bring [readsColumn].
  static List<Read>? readsOf(Map<String, dynamic> book) {
    if (!book.containsKey(readsColumn)) return null;
    final value = book[readsColumn];
    if (value is! String || value.isEmpty) return const [];
    final bookId = book['id'] is int ? book['id'] as int : 0;
    return [
      for (final entry in value.split(';'))
        if (entry.split('|') case [final id, final status, final start, final end, final made])
          Read(
            id: int.tryParse(id),
            bookId: bookId,
            status: int.tryParse(status) ?? finishedStatus,
            startedAt: start.isEmpty ? null : start,
            finishedAt: end.isEmpty ? null : end,
            createdAt: made,
          ),
    ];
  }

  /// [ReadStatus.finished], for the SQL built here.
  static const finishedStatus = ReadStatus.finished;

  /// A finished read that can be placed in a year, month or day, as SQL over
  /// the reads table under [alias]. An empty string is no date, as in Dart.
  static String datedFinishSql([String alias = 'r']) =>
      '$alias.status = $finishedStatus AND '
      "COALESCE($alias.finished_at, '') != ''";

  /// Every completed read of [book], a books row, the earliest first; those
  /// without a finish date come first.
  static List<Completion> completions(Map<String, dynamic> book) {
    if (book.containsKey(column)) return _parse(book[column]);
    if (!_isCompleted(_shelfOf(book['shelf_id']),
        _dateOf(book['date_finished']) != null)) {
      return const [];
    }
    return [
      (
        readId: null,
        startedAt: _dateOf(book['date_started']),
        finishedAt: _dateOf(book['date_finished']),
        rating: _doubleOf(book['rating']),
      ),
    ];
  }

  /// [completions] for a [Book].
  static List<Completion> bookCompletions(Book book) {
    if (book.finishedReads case final reads?) return _parse(reads);
    if (!_isCompleted(book.shelfId, _dateOf(book.dateFinished) != null)) {
      return const [];
    }
    return [
      (
        readId: null,
        startedAt: _dateOf(book.dateStarted),
        finishedAt: _dateOf(book.dateFinished),
        rating: book.rating,
      ),
    ];
  }

  /// Whether [book], a books row, has been read to the end at least once.
  static bool isCompleted(Map<String, dynamic> book) =>
      completions(book).isNotEmpty;

  /// When each of [book]'s completed reads ended, earliest first, leaving
  /// out those with no date.
  static List<DateTime> completedDates(Map<String, dynamic> book) => [
        for (final c in completions(book)) ?c.finishedAt,
      ];

  /// When [book] was last read to the end, or null when it hasn't been or
  /// the date isn't known.
  static DateTime? completedAt(Map<String, dynamic> book) =>
      completedDates(book).lastOrNull;

  /// Whether [book] was read to the end in [year].
  static bool completedIn(Map<String, dynamic> book, int year) =>
      completedDates(book).any((d) => d.year == year);

  /// [book] with only the completed reads [keep] accepts — for a count over
  /// part of the reader's history, a season say, of a book read in others too.
  static Map<String, dynamic> keeping(
    Map<String, dynamic> book,
    bool Function(Completion c) keep,
  ) =>
      {
        ...book,
        column: [
          for (final c in completions(book))
            if (keep(c))
              [
                c.readId ?? '',
                c.startedAt?.toIso8601String() ?? '',
                c.finishedAt?.toIso8601String() ?? '',
                c.rating ?? '',
              ].join('|'),
        ].join(';'),
      };

  static List<Completion> _parse(Object? value) {
    final text = value?.toString() ?? '';
    if (text.isEmpty) return const [];
    final result = <Completion>[];
    for (final item in text.split(';')) {
      final parts = item.split('|');
      if (parts.length < 4) continue;
      result.add((
        readId: int.tryParse(parts[0]),
        startedAt: _dateOf(parts[1]),
        finishedAt: _dateOf(parts[2]),
        rating: _doubleOf(parts[3]),
      ));
    }
    result.sort((a, b) {
      final x = a.finishedAt, y = b.finishedAt;
      if (x == null || y == null) {
        if (x != y) return x == null ? -1 : 1;
      } else {
        final byDate = x.compareTo(y);
        if (byDate != 0) return byDate;
      }
      return (a.readId ?? 0).compareTo(b.readId ?? 0);
    });
    return result;
  }

  static bool _isCompleted(int? shelfId, bool hasFinishDate) =>
      shelfId == Shelf.finished ||
      (hasFinishDate && shelfId != Shelf.unfinished);

  static int? _shelfOf(Object? v) =>
      v is int ? v : int.tryParse(v?.toString() ?? '');

  static double? _doubleOf(Object? v) =>
      v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');

  static DateTime? _dateOf(Object? v) {
    final s = v?.toString();
    if (s == null || s.isEmpty) return null;
    return DateTime.tryParse(s);
  }
}
