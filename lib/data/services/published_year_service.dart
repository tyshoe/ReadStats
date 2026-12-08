import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/book_search_service.dart';

/// Looks up, in the background, the year books first came out — what a
/// series' release order is checked against. Each book's year comes from its
/// Open Library work (see [BookSearchService.firstPublishedYear]), one book
/// at a time, and every year found is written in one go.
///
/// Run for every series book whenever the app loads its books — at start,
/// and after imports, restores and the demo — and by the Series page for its
/// own. Each book is asked about once a run, so the reloads cost nothing.
class PublishedYearService {
  PublishedYearService._();
  static final instance = PublishedYearService._();

  final _books = BookRepository();

  /// Books already asked about since the app started, found or not — by
  /// work, or by title and author for a book without one.
  final _asked = <String>{};

  /// Fills in the year for those of [books] (book rows) that have none yet:
  /// books from before years were kept, imports, and books typed in by hand.
  /// A book linked to Open Library is looked up by its work; one that isn't
  /// is matched by title and author (see [BookSearchService.findWorkKey]) —
  /// only its year is kept, never the match, so a wrong one can't give the
  /// book another's page or cover. Returns how many it filled.
  Future<int> fillMissing(Iterable<Map<String, dynamic>> books) async {
    final todo = <int, ({String? work, String title, String author})>{};
    for (final b in books) {
      if (b['first_published'] != null) continue;
      final work = b['open_library_key'] as String?;
      final title = (b['title'] as String? ?? '').trim();
      final author = (b['author'] as String? ?? '').trim();
      final asking = work != null && work.isNotEmpty
          ? work
          : title.isEmpty || author.isEmpty
              ? null
              : '$title|$author'.toLowerCase();
      if (asking == null || !_asked.add(asking)) continue;
      todo[b['id'] as int] = (
        work: work == null || work.isEmpty ? null : work,
        title: title,
        author: author,
      );
    }
    if (todo.isEmpty) return 0;

    final years = <int, int>{};
    for (final MapEntry(key: id, value: book) in todo.entries) {
      final work =
          book.work ?? await BookSearchService.findWorkKey(book.title, book.author);
      final year = await BookSearchService.firstPublishedYear(work);
      if (year != null) years[id] = year;
    }
    await _books.setFirstPublished(years);
    return years.length;
  }

  /// Puts the agreed year on books just added from a lookup, in place of
  /// search's earliest-edition year they were saved with — by book id.
  Future<int> refine(Map<int, String> workKeysById) async {
    if (workKeysById.isEmpty) return 0;
    _asked.addAll(workKeysById.values);
    final years = <int, int>{};
    for (final MapEntry(key: id, value: work) in workKeysById.entries) {
      final year = await BookSearchService.firstPublishedYear(work);
      if (year != null) years[id] = year;
    }
    await _books.setFirstPublished(years);
    return years.length;
  }
}
