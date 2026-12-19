import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/open_library_update_service.dart';
import 'package:read_stats/domain/library_completeness.dart';

/// What Open Library could add to each book, for Library health' "could
/// be" and its "Review and add all": asked only when the reader taps
/// Check, and kept for the rest of the app's session, never stored. A
/// result stands while what the book is looked up by (its edition, else its
/// work and ISBN) and its format do — including the link that adding what
/// was found makes. Linked to another edition, it's unchecked again.
abstract final class LibraryCheckService {
  /// Books looked up at once: quick enough for a few hundred books, and
  /// gentle on Open Library, which asks apps not to flood it.
  static const _parallel = 2;

  static final _results =
      <int, ({Set<String> keys, OpenLibraryUpdate update})>{};

  /// What a result depends on: what the book is looked up by — its
  /// edition once it has one, else its work and ISBN — and its format.
  static String _keyOf(Map<String, dynamic> book) {
    final edition = book['open_library_edition_key'];
    final format = book['book_type_id'];
    return edition is String && edition.isNotEmpty
        ? 'edition|$edition|$format'
        : 'work|${book['open_library_key']}|${book['isbn']}|$format';
  }

  static const _labels = {
    BookDetail.cover: DetailLabel.cover,
    BookDetail.pages: DetailLabel.pages,
    BookDetail.length: DetailLabel.length,
    BookDetail.narrator: DetailLabel.narrator,
    BookDetail.isbn: DetailLabel.isbn,
    BookDetail.publisher: DetailLabel.publisher,
    BookDetail.editionYear: DetailLabel.editionYear,
    BookDetail.firstPublished: DetailLabel.firstPublished,
    BookDetail.language: DetailLabel.language,
    BookDetail.description: DetailLabel.description,
  };

  /// What [book] was checked against, with what Open Library could add —
  /// or null if it hasn't been checked since it was last linked.
  static OpenLibraryUpdate? updateFor(Map<String, dynamic> book) {
    final result = _results[book['id'] as int];
    return result != null && result.keys.contains(_keyOf(book))
        ? result.update
        : null;
  }

  /// The details Open Library was found to have for [book], by their
  /// Library health names, or null if it hasn't been checked.
  static Set<String>? availableFor(Map<String, dynamic> book) {
    final update = updateFor(book);
    return update == null
        ? null
        : {for (final c in update.changes) ?_labels[c.detail]};
  }

  /// Of what Open Library could add to [book], what it's still missing —
  /// the [missing] labels of its count. A detail filled in since the check
  /// drops out.
  static List<DetailChange> pendingFor(
    Map<String, dynamic> book,
    List<String> missing,
  ) => [
    for (final c in updateFor(book)?.changes ?? const <DetailChange>[])
      if (missing.contains(_labels[c.detail])) c,
  ];

  /// Every checked book's [availableFor], by id.
  static Map<int, Set<String>> available(
    Iterable<Map<String, dynamic>> books,
  ) => {for (final book in books) book['id'] as int: ?availableFor(book)};

  /// Asks Open Library about each of [books] not checked yet, reporting
  /// [onProgress] (done, of) after each. Stops early once [isCancelled]
  /// says so; what was found by then is kept.
  ///
  /// Throws [BookSearchException] when Open Library can't be reached, also
  /// keeping what was found.
  static Future<void> check(
    List<Map<String, dynamic>> books, {
    required void Function(int done, int of) onProgress,
    required bool Function() isCancelled,
  }) async {
    final queue = [
      for (final b in books)
        if (availableFor(b) == null) b,
    ];
    final of = queue.length;
    var next = 0;
    var done = 0;
    BookSearchException? failure;
    onProgress(0, of);

    Future<void> worker() async {
      while (next < queue.length && failure == null && !isCancelled()) {
        final book = queue[next++];
        try {
          final cover = book['cover_path'] as String?;
          final update = await OpenLibraryUpdate.additions(
            book,
            hasCover: cover != null && cover.isNotEmpty,
          );
          final linkedTo = update.edition?.key;
          _results[book['id'] as int] = (
            keys: {
              _keyOf(book),
              // Adding what was found links the book to the edition it was
              // found in (one found by its ISBN): the same answer holds.
              if (linkedTo != null) 'edition|$linkedTo|${book['book_type_id']}',
            },
            update: update,
          );
        } on BookSearchException catch (e) {
          failure ??= e;
          return;
        }
        onProgress(++done, of);
      }
    }

    await Future.wait([for (var i = 0; i < _parallel; i++) worker()]);
    if (failure != null) throw failure!;
  }
}
