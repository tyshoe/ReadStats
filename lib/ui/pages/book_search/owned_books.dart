import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/data/services/cover_service.dart';

/// The library as the book search sees it: which of Open Library's books and
/// editions the reader already has. They can have several copies of one book,
/// so everything here answers with a list.
class OwnedBooks {
  const OwnedBooks([this.books = const []]);

  final List<Book> books;

  static Future<OwnedBooks> load() async {
    final books = await BookRepository().getBooks();
    for (final book in books) {
      final cover = book.coverPath;
      if (cover != null && cover.isNotEmpty) {
        book.coverPath = await CoverService.resolveFullPath(cover);
      }
    }
    return OwnedBooks(books);
  }

  /// The copies of [result], in any edition: the same Open Library work, or
  /// the same title and author for a book that isn't linked to one.
  List<Book> copiesOf(BookSearchResult result) {
    final title = _key(result.title, result.author);
    return [
      for (final b in books)
        if ((result.workKey != null && b.openLibraryKey == result.workKey) ||
            _key(b.title, b.author) == title)
          b,
    ];
  }

  /// The books a search for [query] could be after: its ISBN, or every word
  /// of it starting a word of their title, author or series.
  List<Book> matching(String query) {
    final isbn = BookSearchService.asIsbn(query);
    if (isbn != null) {
      return [
        for (final b in books)
          if (b.isbn != null && BookSearchService.asIsbn(b.isbn!) == isbn) b,
      ];
    }
    final wanted = _words(query);
    if (wanted.isEmpty) return const [];
    return [
      for (final b in books)
        if (_hasWords('${b.title} ${b.author} ${b.seriesName ?? ''}', wanted))
          b,
    ];
  }

  bool hasEdition(BookEdition edition) => books.any(
    (b) =>
        b.openLibraryEditionKey == edition.key ||
        ((b.isbn?.isNotEmpty ?? false) && edition.hasIsbn(b.isbn!)),
  );

  static bool _hasWords(String text, List<String> wanted) {
    final words = _words(text);
    return wanted.every((w) => words.any((word) => word.startsWith(w)));
  }

  static List<String> _words(String text) => text
      .toLowerCase()
      .replaceAll(RegExp("['\u2019]"), '')
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.isNotEmpty)
      .toList();

  static String _key(String title, String author) =>
      '${title.trim().toLowerCase()}|${author.trim().toLowerCase()}';
}
