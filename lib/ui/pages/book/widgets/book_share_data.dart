import 'package:intl/intl.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/book_journey.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';
import 'package:read_stats/ui/widgets/book_type.dart';

enum BookShareState { reading, finished, unfinished, wantToRead, none }

/// A book as its share cards tell it: where the reader is with it, and what
/// the read took.
class BookShare {
  final Map<String, dynamic> row;
  final ShareBook book;
  final BookJourney journey;
  final List<Read> reads;
  final int currentPage;
  final BookShareState state;

  /// The book page's totals, for the pace: see `getBookStats`.
  final Map<String, dynamic> stats;

  BookShare({
    required this.row,
    required this.journey,
    required this.reads,
    required this.currentPage,
    required this.stats,
  }) : book = ShareBook.fromRow(row),
       state = _stateOf(row, reads);

  static BookShareState _stateOf(Map<String, dynamic> row, List<Read> reads) =>
      switch (row['shelf_id'] as int?) {
        Shelf.currentlyReading => BookShareState.reading,
        Shelf.finished => BookShareState.finished,
        Shelf.unfinished => BookShareState.unfinished,
        Shelf.wantToRead => BookShareState.wantToRead,
        // A shelf of the reader's own says nothing; the last read might.
        _ =>
          ReadHistory.latest(reads)?.isFinished == true
              ? BookShareState.finished
              : BookShareState.none,
      };

  bool get isAudio => row['book_type_id'] == BookType.audiobook;

  /// The review on one line.
  late final String review = (row['user_review'] as String? ?? '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  DateTime? get _started => DetailFormat.parse(row['date_started']);

  /// Null while it's being read: what is there then is an earlier read's.
  DateTime? get _ended => state == BookShareState.reading
      ? null
      : DetailFormat.parse(row['date_finished']);

  /// First date to last, counting both. Null without both.
  int? get _daysTaken {
    final start = _started, end = _ended;
    if (start == null || end == null) return null;
    if (DetailFormat.daysBetween(start, end) < 0) return null;
    return DetailFormat.daysTaken(start, end);
  }

  /// What the read took: time, days and sessions, the ones there are.
  List<ShareFigure> get figures {
    final days = _daysTaken;
    return [
      if (journey.minutes > 0)
        (
          value: DetailFormat.time(journey.minutes),
          label: isAudio ? 'listened' : 'read time',
        ),
      if (days != null) (value: '$days', label: days == 1 ? 'day' : 'days'),
      if (journey.sessions > 0)
        (
          value: '${journey.sessions}',
          label: journey.sessions == 1 ? 'session' : 'sessions',
        ),
    ];
  }

  /// The same on one line. A time needs no telling that it is one.
  String get figureLine => [
    for (final (i, f) in figures.indexed)
      i == 0 && journey.minutes > 0 ? f.value : '${f.value} ${f.label}',
  ].join('  ·  ');

  /// The read in one figure and the rest of it in words: "9h 25m", "in 8
  /// sessions over 12 days". Without a time, the days lead, then the sessions.
  ({String value, String? rest})? get headline {
    String count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
    final days = _daysTaken, sessions = journey.sessions;
    if (journey.minutes > 0) {
      return (
        value: DetailFormat.time(journey.minutes),
        rest: switch ((sessions, days)) {
          (1, _) => 'in one session',
          (_, null) => 'in $sessions sessions',
          (_, 1) => 'in $sessions sessions in one day',
          (_, final d?) => 'in $sessions sessions over $d days',
        },
      );
    }
    if (days != null) {
      return (
        value: count(days, 'day'),
        rest: sessions > 0 ? 'in ${count(sessions, 'session')}' : null,
      );
    }
    return sessions > 0
        ? (value: count(sessions, 'session'), rest: null)
        : null;
  }

  /// How it went, three at most: the pace, then the longest session. The
  /// average session fills in where a pace isn't known. With one session,
  /// neither says more than the read time.
  List<ShareFigure> get pace {
    final words = (stats['words_per_minute'] as num?)?.toDouble() ?? 0;
    final pages = (stats['pages_per_minute'] as num?)?.toDouble() ?? 0;
    final several = journey.minutes > 0 && journey.sessions > 1;
    return [
      ...[
        if (!isAudio && (pages * 60).round() > 0)
          (value: '${(pages * 60).round()}', label: 'pages/hour'),
        if (words.round() > 0) (value: '${words.round()}', label: 'words/min'),
        if (several)
          (
            value: DetailFormat.time(
              (journey.minutes / journey.sessions).round(),
            ),
            label: 'avg session',
          ),
      ].take(2),
      if (several)
        (value: DetailFormat.time(journey.longest), label: 'longest session'),
    ];
  }

  /// The book itself: its format, length and words.
  List<String> get info {
    final words = (row['word_count'] as int?) ?? 0;
    return [
      if (row['book_type_id'] case final int type) bookTypeDetails(type).$2,
      if (length > 0)
        isAudio
            ? DetailFormat.time(length)
            : '${DetailFormat.number(length)} ${length == 1 ? 'page' : 'pages'}',
      if (words > 0) '${DetailFormat.number(words)} words',
    ];
  }

  /// "Oct 27 – Nov 5, 2026", or the one date there is.
  String? get dateRange {
    final start = _started, end = _ended;
    final full = DateFormat('MMM d, y');
    if (start != null && end != null && !end.isBefore(start)) {
      if (DetailFormat.daysBetween(start, end) == 0) return full.format(end);
      final first = start.year == end.year ? DateFormat('MMM d') : full;
      return '${first.format(start)} – ${full.format(end)}';
    }
    if (end != null) return 'Finished ${full.format(end)}';
    return start == null ? null : 'Started ${full.format(start)}';
  }

  /// How long the book is: minutes for an audiobook, else pages.
  int get length =>
      ((isAudio ? row['duration_minutes'] : row['page_count']) as int?) ?? 0;

  int get _done => isAudio ? journey.minutes : journey.pages;

  /// How far in, 0–1, as the book page has it. Null without a length or
  /// anything read.
  double? get progress =>
      length <= 0 || _done <= 0 ? null : (_done / length).clamp(0.0, 1.0);

  String get where => isAudio
      ? '${DetailFormat.time(_done)} of ${DetailFormat.time(length)}'
      : currentPage > 0
      ? 'Page ${DetailFormat.number(currentPage)} of ${DetailFormat.number(length)}'
      : '${DetailFormat.number(_done)} of ${DetailFormat.number(length)} pages';

  int get _timesFinished => reads.where((r) => r.isFinished).length;

  static String _ordinal(int n) => switch (n) {
    2 => '2nd',
    3 => '3rd',
    _ => '${n}th',
  };

  /// Where the book is with the reader, and since when.
  String? status({required bool dates}) {
    String? day(String column) {
      final at = dates ? DetailFormat.parse(row[column]) : null;
      return at == null ? null : DateFormat('MMM d, y').format(at);
    }

    final finished = day('date_finished');
    return switch (state) {
      BookShareState.finished when _timesFinished > 1 =>
        '${_ordinal(_timesFinished)} read${finished == null ? '' : ' · $finished'}',
      BookShareState.finished =>
        finished == null ? 'Finished' : 'Finished $finished',
      BookShareState.reading => switch (day('date_started')) {
        final d? => 'Reading since $d',
        null => 'Reading now',
      },
      BookShareState.unfinished => 'Unfinished',
      BookShareState.wantToRead => 'Want to read',
      BookShareState.none => null,
    };
  }

  /// Goes beside the image in a message.
  String get caption {
    final name =
        '“${book.title}”${book.author.isEmpty ? '' : ' by ${book.author}'}';
    return switch (state) {
      BookShareState.finished when _timesFinished > 1 => 'Reread $name.',
      BookShareState.finished => 'Finished $name.',
      BookShareState.reading => 'Reading $name.',
      BookShareState.wantToRead => 'Next on my list: $name.',
      BookShareState.unfinished => 'Set aside $name.',
      BookShareState.none => '$name.',
    };
  }
}
