import 'package:flutter_test/flutter_test.dart';
import 'package:read_stats/data/demo/demo_data.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_state.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/domain/read_plan.dart';
import 'package:read_stats/domain/reads_from_book_row.dart';

/// The v19 migration leaves every count where it was. Each book goes through
/// `ReadsFromBookRow` and back through `BookMirror`, as the upgrade does, and
/// the rows that come out count the same finished books per year, month and
/// season, and in all, as the rows that went in. The only changes allowed
/// are the two made on purpose: a To Read book with a finish date moves to
/// Finished, and a book being reread shows the reread's start.
void main() {
  final now = DateTime(2026, 12, 9, 0, 45);

  /// The rows after migrating [books], with what changed.
  (List<Map<String, dynamic>>, List<String>) migrate(
    List<Map<String, dynamic>> books,
    List<Map<String, dynamic>> sessions,
  ) {
    final after = <Map<String, dynamic>>[];
    final changes = <String>[];
    var nextId = 1;
    for (final book in books) {
      final mine = [
        for (final s in sessions)
          if (s['book_id'] == book['id'])
            (id: s['id'] as int, date: s['date'] as String, readId: null),
      ];
      final plan = ReadsFromBookRow.derive(book, mine, now: now);
      final reads = [
        for (final r in plan.reads) r.copyWith(id: nextId++),
      ];
      final row = {
        ...book,
        ...?BookMirror.of(reads),
        'shelf_id': ?plan.shelfId,
      };
      for (final key in ['shelf_id', ...BookMirror.columns]) {
        if ('${book[key] ?? ''}' != '${row[key] ?? ''}') {
          changes.add('${book['id']} $key');
        }
      }
      // Every session has a read, and the result holds together.
      final links = [
        for (final s in mine)
          (id: s.id, readId: reads[plan.sessionReads[s.id]!].id),
      ];
      expect(ReadIntegrity.check(row, reads, links), isEmpty,
          reason: 'book ${book['id']}');
      after.add(row);
    }
    return (after, changes);
  }

  Map<String, int> counts(List<Map<String, dynamic>> books) {
    final result = <String, int>{
      'lifetime': books.where(ReadState.isCompleted).length,
    };
    for (final b in books) {
      final d = ReadState.completedAt(b);
      if (d == null) continue;
      for (final key in ['${d.year}', '${d.year}-${d.month}']) {
        result[key] = (result[key] ?? 0) + 1;
      }
    }
    return result;
  }

  test('every §4 row', () {
    const start = '2025-03-01T20:00:00.000';
    const finish = '2025-03-20T21:00:00.000';
    var id = 0;
    Map<String, dynamic> row(int shelf, {String? s, String? f, double? r}) => {
          'id': ++id,
          'shelf_id': shelf,
          'date_started': s,
          'date_finished': f,
          'rating': r,
          'user_review': null,
        };
    final books = [
      row(Shelf.wantToRead),
      row(Shelf.wantToRead, r: 3),
      row(Shelf.wantToRead, s: start),
      row(Shelf.wantToRead, s: start, f: finish), // 4: to Finished
      row(9, f: finish), // 5: custom shelf, to Finished
      row(Shelf.currentlyReading),
      row(Shelf.currentlyReading, s: start),
      row(Shelf.currentlyReading, s: start, f: finish, r: 4), // 8: reread
      row(Shelf.currentlyReading, s: '2025-05-01', f: finish),
      row(Shelf.finished),
      row(Shelf.finished, s: start, f: finish, r: 5),
      row(Shelf.finished, s: '2025-04-01', f: finish),
      row(Shelf.unfinished),
      row(Shelf.unfinished, s: start, f: finish, r: 0),
    ];
    final sessions = [
      {'id': 1, 'book_id': 8, 'date': '2025-03-10T20:00:00.000'},
      {'id': 2, 'book_id': 8, 'date': '2025-06-10T20:00:00.000'},
      {'id': 3, 'book_id': 7, 'date': '2025-03-02T20:00:00.000'},
      {'id': 4, 'book_id': 14, 'date': '2025-03-02T20:00:00.000'},
      {'id': 5, 'book_id': 3, 'date': '2025-03-02T20:00:00.000'},
    ];
    final (after, changes) = migrate(books, sessions);
    expect(counts(after), counts(books));
    expect(changes, ['4 shelf_id', '5 shelf_id', '8 date_started']);
  });

  test('the demo library', () {
    final demo = DemoData.generate(now);
    final books = [for (final b in demo.books) b.toMap()];
    var sid = 0;
    final sessions = [
      for (final s in demo.sessions) {...s.toMap(), 'id': ++sid},
    ];
    final (after, changes) = migrate(books, sessions);
    expect(counts(after), counts(books));
    // A Christmas Carol: the reread starts on its first session since.
    final carol =
        demo.books.indexWhere((b) => b.title == 'A Christmas Carol') + 1;
    expect(changes, ['$carol date_started']);
  });

  test("the demo's rereads hold together as the loader restores them", () {
    final demo = DemoData.generate(now);
    expect(demo.reads, isNotEmpty);
    var nextId = 1;
    final byBook = <int, List<Read>>{};
    for (final r in demo.reads) {
      byBook.putIfAbsent(r.bookId, () => []).add(r.copyWith(id: nextId++));
    }
    for (final MapEntry(key: id, value: reads) in byBook.entries) {
      final book = demo.books[id - 1].toMap();
      final links = [
        for (final (i, s) in demo.sessions.indexed)
          if (s.bookId == id)
            (id: i, readId: ReadHistory.forSession(reads, s.date)?.id),
      ];
      expect(ReadIntegrity.check(book, reads, links), isEmpty,
          reason: book['title'] as String);
      // Each read has its own sittings.
      expect({for (final l in links) l.readId}, hasLength(reads.length),
          reason: book['title'] as String);
    }
    // Every finished read counts: the 36 other finished books, plus the rereads'
    // seven finishes.
    final rows = [
      for (final b in demo.books)
        if (byBook[b.id] case final reads?)
          {
            ...b.toMap(),
            ReadState.column: [
              for (final r in reads)
                if (r.isFinished)
                  '${r.id}|${r.startedAt}|${r.finishedAt}|${r.rating}',
            ].join(';'),
          }
        else
          b.toMap(),
    ];
    final lifetime = [
      for (final b in rows) ...ReadState.completions(b),
    ];
    expect(lifetime, hasLength(43));
  });

  test('order of reads made together is stable', () {
    final reads = [
      for (var i = 0; i < 3; i++)
        Read(bookId: 1, status: 2, createdAt: now.toIso8601String()),
    ];
    final o = ReadHistory.ordered(reads);
    for (var i = 0; i < 3; i++) {
      expect(identical(o[i], reads[i]), isTrue);
    }
    // A plan's session indexes point into its own list.
    final plan = ReadPlan.assignSessions(reads, [(id: 1, date: '', readId: null)]);
    expect(plan[1], isNotNull);
  });
}
