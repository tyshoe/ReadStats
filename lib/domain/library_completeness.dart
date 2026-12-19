import 'package:read_stats/data/models/book_type.dart';

/// How a book is tied to Open Library, from most to least.
enum OpenLibraryLink {
  /// The reader's own edition is known: everything can be updated.
  edition,

  /// Only the work (the book in every edition): its author, series and
  /// description can be updated, but not the copy's pages, ISBN or cover.
  work,

  /// Not linked, but it has an ISBN, so "Update from Open Library" can find
  /// and link it.
  isbn,

  /// Nothing to find it by: an edition has to be chosen on its edit page.
  none;

  bool get linked => this == edition || this == work;
}

/// The names of the details looked for, shared with what reports which of
/// them Open Library has (see `LibraryCheckService`).
abstract final class DetailLabel {
  static const cover = 'Cover';
  static const length = 'Length';
  static const narrator = 'Narrator';
  static const pages = 'Pages';
  static const isbn = 'ISBN';
  static const publisher = 'Publisher';
  static const editionYear = 'Edition year';
  static const firstPublished = 'First published';
  static const language = 'Language';
  static const description = 'Description';
}

/// One detail looked for on a book.
typedef BookDetailCheck = ({String label, bool has});

/// How filled in one book is: what it's linked to, and each detail Open
/// Library could fill in for it, ticked or not — library health is about
/// what can come from there rather than be typed.
///
/// Only details that fit the book are counted: pages for print, length and
/// narrator for audiobooks. Title, author and format are always there;
/// series, tags, reviews and prices are the reader's choice; and ratings
/// and reading dates are the reader's own record, which no link can fill —
/// so none of those is counted.
class BookCompleteness {
  final Map<String, dynamic> book;
  final OpenLibraryLink link;
  final List<BookDetailCheck> checks;

  const BookCompleteness._(this.book, this.link, this.checks);

  factory BookCompleteness.of(Map<String, dynamic> book) {
    final audio = book['book_type_id'] == BookType.audiobook;
    BookDetailCheck ol(String label, bool has) => (label: label, has: has);

    return BookCompleteness._(book, linkOf(book), [
      ol(DetailLabel.cover, _text(book['cover_path'])),
      if (audio) ...[
        ol(DetailLabel.length, _positive(book['duration_minutes'])),
        ol(DetailLabel.narrator, _text(book['narrator'])),
      ] else
        ol(DetailLabel.pages, _positive(book['page_count'])),
      ol(DetailLabel.isbn, _text(book['isbn'])),
      ol(DetailLabel.publisher, _text(book['edition_publisher'])),
      ol(DetailLabel.editionYear, _positive(book['edition_year'])),
      ol(DetailLabel.firstPublished, _positive(book['first_published'])),
      ol(DetailLabel.language, _text(book['language'])),
      ol(DetailLabel.description, _text(book['description'])),
    ]);
  }

  static OpenLibraryLink linkOf(Map<String, dynamic> book) {
    if (_startsWith(book['open_library_edition_key'], '/books/')) {
      return OpenLibraryLink.edition;
    }
    if (_startsWith(book['open_library_key'], '/works/')) {
      return OpenLibraryLink.work;
    }
    final isbn = (book['isbn'] as String? ?? '').replaceAll(
      RegExp('[^0-9Xx]'),
      '',
    );
    if (isbn.length == 10 || isbn.length == 13) return OpenLibraryLink.isbn;
    return OpenLibraryLink.none;
  }

  int get id => book['id'] as int;
  int get has => checks.where((c) => c.has).length;
  int get of => checks.length;
  double get share => of == 0 ? 1 : has / of;
  bool get complete => has == of;

  /// Whether any detail Open Library could fill in is missing — the books
  /// worth asking it about. Every counted detail is one.
  bool get missesOpenLibraryDetail => !complete;

  /// How many of its missing details are among [available], what Open
  /// Library was found to have for it.
  int addable(Set<String>? available) =>
      available == null ? 0 : missing.where(available.contains).length;

  /// The labels of what's missing, in check order.
  List<String> get missing => [
    for (final c in checks)
      if (!c.has) c.label,
  ];

  static bool _text(Object? v) => v is String && v.trim().isNotEmpty;
  static bool _positive(Object? v) => v is num && v > 0;
  static bool _startsWith(Object? v, String prefix) =>
      v is String && v.trim().startsWith(prefix);
}

/// The whole library's picture: how much of it is linked to Open Library
/// and how much of what could be filled in is — the reader's "how well is
/// my library set up" score — plus which details are missing most.
class LibraryCompleteness {
  /// Every book, least filled in first, then by title.
  final List<BookCompleteness> books;

  const LibraryCompleteness._(this.books);

  factory LibraryCompleteness.from(Iterable<Map<String, dynamic>> rows) {
    final books = rows.map(BookCompleteness.of).toList()
      ..sort((a, b) {
        final byShare = a.share.compareTo(b.share);
        if (byShare != 0) return byShare;
        return (a.book['title'] as String? ?? '').toLowerCase().compareTo(
          (b.book['title'] as String? ?? '').toLowerCase(),
        );
      });
    return LibraryCompleteness._(books);
  }

  bool get isEmpty => books.isEmpty;

  int count(OpenLibraryLink link) => books.where((b) => b.link == link).length;
  int get linked => books.where((b) => b.link.linked).length;
  int get filled => books.fold(0, (n, b) => n + b.has);
  int get possible => books.fold(0, (n, b) => n + b.of);
  int get complete => books.where((b) => b.complete).length;

  double get linkedShare => books.isEmpty ? 0 : linked / books.length;
  double get filledShare => possible == 0 ? 0 : filled / possible;

  /// The details filled in were every one of [available] — what Open
  /// Library has for each checked book, by id — taken.
  int potentialFilled(Map<int, Set<String>> available) =>
      filled + books.fold(0, (n, b) => n + b.addable(available[b.id]));

  double potentialShare(Map<int, Set<String>> available) =>
      possible == 0 ? 0 : potentialFilled(available) / possible;

  /// Each missing detail and how many books lack it, most first.
  List<({String label, int books})> get mostMissing {
    final counts = <String, int>{};
    for (final b in books) {
      for (final label in b.missing) {
        counts[label] = (counts[label] ?? 0) + 1;
      }
    }
    final list = [
      for (final e in counts.entries) (label: e.key, books: e.value),
    ]..sort((a, b) => b.books.compareTo(a.books));
    return list;
  }
}
