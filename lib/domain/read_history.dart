import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/models/shelf.dart';

/// How a book's reads are ordered, and which of them the book shows.
///
/// One place, so nothing orders reads two ways:
/// * Ended reads (finished or abandoned) by when they began — the start,
///   else the end, else when the read was made — then by id.
/// * The reading read, if any, always last: it is the one going on now.
abstract final class ReadHistory {
  /// [reads] in order, oldest first.
  static List<Read> ordered(Iterable<Read> reads) {
    int byOrder((int, Read) x, (int, Read) y) {
      final (a, b) = (x.$2, y.$2);
      if (a.isReading != b.isReading) return a.isReading ? 1 : -1;
      final byKey = _key(a).compareTo(_key(b));
      if (byKey != 0) return byKey;
      // Stored reads before new ones, then as given.
      final ai = a.id, bi = b.id;
      if (ai != null && bi != null && ai != bi) return ai.compareTo(bi);
      if ((ai == null) != (bi == null)) return ai == null ? 1 : -1;
      return x.$1.compareTo(y.$1);
    }

    final list = reads.indexed.toList()..sort(byOrder);
    return [for (final (_, r) in list) r];
  }

  static DateTime _key(Read r) =>
      parse(r.startedAt) ??
      parse(r.finishedAt) ??
      parse(r.createdAt) ??
      DateTime(0);

  /// The read going on now, if any.
  static Read? current(Iterable<Read> reads) {
    for (final r in reads) {
      if (r.isReading) return r;
    }
    return null;
  }

  /// The last read in [ordered] order.
  static Read? latest(Iterable<Read> reads) {
    final o = ordered(reads);
    return o.isEmpty ? null : o.last;
  }

  /// The most recent finished read.
  static Read? lastFinished(Iterable<Read> reads) {
    Read? found;
    for (final r in ordered(reads)) {
      if (r.isFinished) found = r;
    }
    return found;
  }

  /// The read a rating or review belongs to: the latest one that has ended,
  /// else the current one. So a rating stays in view while the book is being
  /// read again.
  static Read? rated(Iterable<Read> reads) {
    final o = ordered(reads);
    for (final r in o.reversed) {
      if (r.isEnded) return r;
    }
    return o.isEmpty ? null : o.last;
  }

  /// The read a session on [date] belongs to: the current read if the
  /// session comes after every ended read; else the ended read whose span
  /// holds it; else the nearest read begun before it; else the first.
  /// Null when there are no reads.
  static Read? forSession(Iterable<Read> reads, Object? date) {
    final o = ordered(reads);
    if (o.isEmpty) return null;
    final day = dayOf(date);
    if (day == null) return current(o) ?? o.last;

    final cur = current(o);
    DateTime? lastEnd;
    for (final r in o) {
      if (!r.isEnded) continue;
      final end = dayOf(r.finishedAt);
      if (end != null && (lastEnd == null || end.isAfter(lastEnd))) {
        lastEnd = end;
      }
    }
    if (cur != null && (lastEnd == null || day.isAfter(lastEnd))) return cur;

    Read? holding;
    for (final r in o) {
      if (!r.isEnded) continue;
      final start = dayOf(r.startedAt), end = dayOf(r.finishedAt);
      if ((start == null || !day.isBefore(start)) &&
          (end == null || !day.isAfter(end))) {
        holding = r;
      }
    }
    if (holding != null) return holding;

    Read? before;
    for (final r in o) {
      final begun = dayOf(r.startedAt) ?? dayOf(r.finishedAt);
      if (begun != null && !begun.isAfter(day)) before = r;
    }
    return before ?? o.first;
  }

  /// Whether a session on [date] starts a new read rather than joining one:
  /// none is going on, and the last read has ended — on a day before this
  /// one. A reread's first session, or picking a book back up after giving
  /// up on it. A read that ended without a date can't be placed after, so a
  /// session then joins it, as [forSession] has it.
  static bool startsNewRead(Iterable<Read> reads, Object? date) {
    final o = ordered(reads);
    if (o.isEmpty || current(o) != null) return false;
    final day = dayOf(date);
    final end = dayOf(o.last.finishedAt);
    return day != null && end != null && day.isAfter(end);
  }

  static DateTime? parse(Object? v) {
    final s = v?.toString();
    if (s == null || s.isEmpty) return null;
    return DateTime.tryParse(s);
  }

  static DateTime? dayOf(Object? v) {
    final d = parse(v);
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }
}

/// The book columns that mirror its reads.
abstract final class BookMirror {
  static const columns = [
    'date_started',
    'date_finished',
    'rating',
    'user_review',
  ];

  /// What the book row shows for [reads], or null with no reads — then the
  /// row keeps its own values (a To Read book can still carry a rating).
  ///
  /// * `date_started`: the current read's start, else the latest read's.
  /// * `date_finished`: while a read is going on, the most recent finished
  ///   read's end — how a reread in progress has always looked, so
  ///   `ReadState` keeps counting the earlier read — otherwise the latest
  ///   read's end.
  /// * `rating`, `user_review`: the [ReadHistory.rated] read's.
  static Map<String, Object?>? of(Iterable<Read> reads) {
    final o = ReadHistory.ordered(reads);
    if (o.isEmpty) return null;
    final latest = o.last;
    final rated = ReadHistory.rated(o)!;
    return {
      'date_started': latest.startedAt,
      'date_finished': latest.isReading
          ? ReadHistory.lastFinished(o)?.finishedAt
          : latest.finishedAt,
      'rating': rated.rating,
      'user_review': rated.review,
    };
  }

  /// Whether [book]'s columns already show [mirror].
  static bool matches(Map<String, dynamic> book, Map<String, Object?> mirror) {
    for (final key in columns) {
      if (!_same(book[key], mirror[key])) return false;
    }
    return true;
  }

  static bool _same(Object? a, Object? b) {
    String? norm(Object? v) {
      final s = v?.toString();
      return s == null || s.isEmpty ? null : s;
    }

    if (a is num || b is num) {
      final x = a is num ? a.toDouble() : double.tryParse('${a ?? ''}');
      final y = b is num ? b.toDouble() : double.tryParse('${b ?? ''}');
      return x == y;
    }
    return norm(a) == norm(b);
  }
}

/// What can be wrong between a book, its reads and its sessions. Empty when
/// nothing is. Checked after every write in debug builds, and by migration
/// and restore.
abstract final class ReadIntegrity {
  static List<String> check(
    Map<String, dynamic> book,
    List<Read> reads,
    List<({int id, int? readId})> sessions,
  ) {
    final problems = <String>[];
    final id = book['id'];
    final reading = reads.where((r) => r.isReading).length;
    if (reading > 1) problems.add('book $id: $reading reading reads');

    final ids = {for (final r in reads) r.id};
    if (reads.any((r) => r.bookId != id)) {
      problems.add('book $id: a read of another book');
    }
    for (final s in sessions) {
      if (s.readId == null) {
        if (reads.isNotEmpty) problems.add('book $id: session ${s.id} has no read');
      } else if (!ids.contains(s.readId)) {
        problems.add('book $id: session ${s.id} points at read ${s.readId}');
      }
    }

    final mirror = BookMirror.of(reads);
    if (mirror != null && !BookMirror.matches(book, mirror)) {
      problems.add('book $id: mirror is out of step '
          '(${[for (final k in BookMirror.columns) '$k ${book[k]}≠${mirror[k]}'].join(', ')})');
    }

    final shelf = book['shelf_id'] is int
        ? book['shelf_id'] as int
        : int.tryParse('${book['shelf_id']}');
    final latest = ReadHistory.latest(reads);
    final hasReading = reading > 0;
    if ((shelf == Shelf.currentlyReading) != hasReading) {
      problems.add('book $id: shelf $shelf but '
          '${hasReading ? 'a read is going on' : 'no read is going on'}');
    }
    if (shelf == Shelf.finished && latest?.status != ReadStatus.finished) {
      problems.add('book $id: on Finished but the latest read is '
          '${latest?.status ?? 'missing'}');
    }
    if (shelf == Shelf.unfinished && latest?.status != ReadStatus.abandoned) {
      problems.add('book $id: on Unfinished but the latest read is '
          '${latest?.status ?? 'missing'}');
    }
    return problems;
  }
}
