import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/session.dart';
import 'package:read_stats/domain/imported_reads.dart';
import 'package:read_stats/domain/read_history.dart';

/// Reads: each time through a book. Every change to a book's shelf, reading
/// dates, rating or review goes through its reads, which keep the book's
/// columns in step (see `BookMirror`); [BookRepository]'s shelf, rating and
/// review methods route here too.
class ReadRepository {
  final DatabaseHelper _db;

  ReadRepository([DatabaseHelper? db]) : _db = db ?? DatabaseHelper();

  /// One book's reads, oldest first.
  Future<List<Read>> getReads(int bookId) => _db.getReadsForBook(bookId);

  /// Every read, for backups.
  Future<List<Read>> getAllReads() => _db.getAllReads();

  /// The day of the first session of the read going on now (or about to
  /// start): what an empty start date is filled with on a shelf move.
  Future<DateTime?> firstSessionOfCurrentRead(int bookId) =>
      _db.firstSessionOfCurrentRead(bookId);

  /// Saves a session page's session and its shelf move together, so the
  /// session lands in the right read. See `ReadMoves.move` for the move.
  Future<int> saveSessionWithMove(
    Session session, {
    int? shelfId,
    Map<String, String?> dates = const {},
    required DateTime day,
  }) =>
      _db.saveSessionWithMove(session,
          shelfId: shelfId, dates: dates, day: day);

  /// Gives every book whose row says it was read, but has no reads, its
  /// reads, and every session without a read its one. [moveShelves] for old
  /// backups: a To Read book with a finish date moves to Finished.
  Future<int> deriveMissingReads({bool moveShelves = false}) =>
      _db.deriveMissingReads(moveShelves: moveShelves);

  /// Changes one read from a book's reading history: its dates, how it
  /// ended and its rating. See `ReadMoves.edit`.
  Future<void> editRead(
    Read read, {
    required String? startedAt,
    required String? finishedAt,
    int? status,
    required double? rating,
  }) =>
      _db.editRead(read.bookId, read.id!,
          startedAt: startedAt,
          finishedAt: finishedAt,
          status: status,
          rating: rating);

  /// Deletes one read and every session logged in it. See
  /// `ReadMoves.delete`.
  Future<void> deleteRead(Read read) => _db.deleteRead(read.bookId, read.id!);

  /// Whether a session of [bookId] on [date] starts a new read — a reread,
  /// or a book picked back up — which the session pages offer Reading for.
  /// See [ReadHistory.startsNewRead].
  Future<bool> startsNewRead(int bookId, DateTime date) async =>
      ReadHistory.startsNewRead(await getReads(bookId), date.toIso8601String());

  /// Gives [bookId] the reads an importer found, in place of the ones its
  /// row gave; see [ImportedReads.plan].
  Future<void> importReads(int bookId, List<Read> reads) =>
      _db.changeReads(bookId, (state) => ImportedReads.plan(state, reads));

  /// Restores a backup's reads; returns how many books had to have theirs
  /// made again from the row because they didn't hold together.
  Future<int> restoreReads(List<Read> reads, Map<int, int> sessionReads) =>
      _db.restoreReads(reads, sessionReads);
}
