import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/domain/read_history.dart';

/// A session as the read logic sees it.
typedef SessionLink = ({int id, String date, int? readId});

/// A book as the read logic sees it: its row, reads and sessions.
class BookReadState {
  final Map<String, dynamic> book;
  final List<Read> reads;
  final List<SessionLink> sessions;

  const BookReadState({
    required this.book,
    required this.reads,
    this.sessions = const [],
  });

  int get bookId => book['id'] as int;

  int? get shelfId {
    final v = book['shelf_id'];
    return v is int ? v : int.tryParse('${v ?? ''}');
  }
}

/// What a change does to one book's reads, for the database to apply in one
/// transaction. Pure data: nothing here touches SQL.
class ReadPlan {
  /// The book's reads afterwards. Ones with a null id are new; stored reads
  /// missing from here are deleted.
  final List<Read> reads;

  /// Sessions whose read changes, by session id, as an index into [reads].
  final Map<int, int> sessionReads;

  /// The shelf to move the book to, or null to leave it.
  final int? shelfId;

  /// Mirrored columns to write on a book that has no reads (a rating on a
  /// To Read book). With reads, the mirror decides them.
  final Map<String, Object?> bookWrites;

  /// Sessions to delete with the reads they belonged to.
  final Set<int> deletedSessions;

  const ReadPlan({
    required this.reads,
    this.sessionReads = const {},
    this.shelfId,
    this.bookWrites = const {},
    this.deletedSessions = const {},
  });

  /// [reads] with every session in [sessions] that has no read, or one that
  /// isn't among [reads], given one by [ReadHistory.forSession].
  static Map<int, int> assignSessions(
    List<Read> reads,
    List<SessionLink> sessions,
  ) {
    final result = <int, int>{};
    if (reads.isEmpty) return result;
    final ids = {for (final r in reads) ?r.id};
    for (final s in sessions) {
      if (s.readId != null && ids.contains(s.readId)) continue;
      final read = ReadHistory.forSession(reads, s.date);
      final i = reads.indexWhere((r) => identical(r, read));
      if (i >= 0) result[s.id] = i;
    }
    return result;
  }
}
