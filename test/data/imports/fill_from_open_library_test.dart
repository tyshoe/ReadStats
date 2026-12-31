import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/import_export_service.dart';

import '../../helpers/backup.dart';
import '../../helpers/test_env.dart';

ImportCandidate _book(
  String title, {
  String? isbn,
  int pages = 0,
  int type = BookType.paperback,
}) =>
    ImportCandidate(
      book: Book(
        title: title,
        author: 'Ada Vale',
        wordCount: 0,
        pageCount: pages,
        rating: null,
        isFavorite: false,
        bookTypeId: type,
        dateAdded: '2026-01-02',
        shelfId: Shelf.wantToRead,
        isbn: isbn,
      ),
    );

/// Open Library with three editions: books 1 and 2 of one series, which shares
/// a word with their publisher, and 3 in a publisher's line. Book 1's cover fails to download the first time.
/// Anything else it is asked for isn't there.
var _coverTries = 0;
final _openLibrary = MockClient((request) async {
  if (request.url.host == 'covers.openlibrary.org') {
    return _coverTries++ == 0
        ? http.Response('', 503)
        : http.Response.bytes(List.filled(200, 1), 200);
  }
  final n = RegExp(r'/isbn/978000000000(\d)').firstMatch(request.url.path)?[1];
  return n == '1' || n == '2' || n == '3'
      ? http.Response(
          jsonEncode({
            'key': '/books/OL${n}M',
            'title': 'Another title',
            'number_of_pages': 300,
            if (n == '1') 'covers': [7],
            'publishers': [n == '3' ? 'Harbour Press' : 'Vale & Harbour Press'],
            'series': [n == '3' ? 'Harbour reprints' : 'The Vale, #$n'],
            'works': [
              {'key': '/works/OL${n}W'},
            ],
          }),
          200,
        )
      : http.Response('', 404);
});

void main() {
  useTestEnv();

  test('an import is linked by ISBN and only its gaps are filled', () async {
    final service = backupService();
    final books = [
      _book('One', isbn: '9780000000001', pages: 120),
      _book('Two', isbn: '9780000000002'),
      _book('Three', isbn: '9780000000003'),
      _book('Unknown', isbn: '9780000000009'),
      _book('No ISBN', type: BookType.audiobook),
    ];
    await service.importCandidates(books, ImportSource.storygraph);
    final outcome = await http.runWithClient(
      () => service.fillFromOpenLibrary(books),
      () => _openLibrary,
    );
    expect(outcome.linked, 3);
    expect(outcome.covers, 1, reason: 'a failed cover is tried again');
    expect(outcome.unreachable, isFalse);

    final rows = {
      for (final r in await BookRepository().getBookRows()) r['title']: r,
    };
    final one = rows['One']!, two = rows['Two']!;
    expect(one['page_count'], 120, reason: 'the file’s own pages stay');
    expect(two['page_count'], 300);
    expect(one['cover_path'], isNotNull);
    expect(one['cover_shape'], CoverShape.portrait);
    expect(rows['No ISBN']!['cover_shape'], CoverShape.square);
    expect(one['edition_publisher'], 'Vale & Harbour Press');
    expect(one['open_library_edition_key'], '/books/OL1M');
    expect(one['open_library_key'], '/works/OL1W');
    expect(two['series_position'], 2);
    expect(one['series_id'], isNotNull);
    expect(one['series_id'], two['series_id'], reason: 'one series, not two');
    expect(rows['Three']!['series_id'], isNull, reason: 'not a story series');
    for (final title in ['Unknown', 'No ISBN']) {
      expect(rows[title]!['open_library_key'], isNull);
    }
  });

  test('with Open Library down the books stay as they came', () async {
    final service = backupService();
    final books = [
      for (var i = 0; i < 6; i++) _book('Book $i', isbn: '978000000001$i'),
    ];
    await service.importCandidates(books, ImportSource.goodreads);
    // One book runs out before the lookups are given up on.
    for (final some in [books, books.take(1).toList()]) {
      final outcome = await http.runWithClient(
        () => service.fillFromOpenLibrary(some),
        () => MockClient((_) async => http.Response('', 503)),
      );
      expect(outcome.unreachable, isTrue);
    }
    expect(await BookRepository().getBookRows(), hasLength(6));
  });
}
