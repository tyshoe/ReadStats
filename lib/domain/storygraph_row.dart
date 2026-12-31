import 'package:read_stats/data/models/book.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/shelf.dart';

/// One row of a StoryGraph library export, keyed by its column names, as the
/// book, tags and Read Count an import brings in.
///
/// StoryGraph exports no series, page count, publisher or publication year,
/// and no journal entries or goals.
class StoryGraphRow {
  final Book book;
  final List<String> tags;

  /// How many times the book was read, of which only the last has dates.
  final int readCount;

  const StoryGraphRow._(this.book, this.tags, this.readCount);

  /// The columns a file needs to be a StoryGraph export. Goodreads' export
  /// has neither "Read Status" nor "Authors".
  static const requiredColumns = ['Title', 'Authors', 'Read Status'];

  /// Null for a row without a title. [today] stands in for a missing
  /// Date Added.
  static StoryGraphRow? parse(
    Map<String, String> row, {
    required DateTime today,
  }) {
    String cell(String name) => (row[name] ?? '').trim();

    final title = cell('Title');
    if (title.isEmpty) return null;

    final lastRead = _date(cell('Last Date Read'));
    final shelfId = switch (cell('Read Status').toLowerCase()) {
      'read' => Shelf.finished,
      'currently-reading' || 'paused' => Shelf.currentlyReading,
      'to-read' => Shelf.wantToRead,
      'did-not-finish' => Shelf.unfinished,
      _ => lastRead != null ? Shelf.finished : Shelf.wantToRead,
    };

    final tags = <String>[];
    final seen = <String>{};
    var favorite = false;
    for (final raw in cell('Tags').split(',')) {
      final tag = raw.trim();
      final key = tag.toLowerCase();
      if (key == 'favorites' || key == 'favourites') {
        favorite = true;
      } else if (tag.isNotEmpty && seen.add(key)) {
        tags.add(tag);
      }
    }
    // ReadStats has no owned field, so ownership comes across as a tag.
    if (cell('Owned?').toLowerCase() == 'yes' && seen.add('owned')) {
      tags.add('owned');
    }

    final bookTypeId = switch (cell('Format').toLowerCase()) {
      'audio' || 'audiobook' => BookType.audiobook,
      'digital' || 'ebook' => BookType.ebook,
      'hardcover' => BookType.hardback,
      _ => BookType.paperback,
    };

    // StoryGraph rates in quarter stars; blank is unrated.
    final stars = double.tryParse(cell('Star Rating'));
    final review = _plainText(cell('Review'));
    final author = cell('Authors');

    final book = Book(
      title: title,
      author: author.isEmpty ? 'Unknown' : author,
      wordCount: 0,
      pageCount: 0,
      rating: stars != null && stars > 0 ? stars : null,
      isFavorite: favorite,
      bookTypeId: bookTypeId,
      dateAdded: _date(cell('Date Added')) ?? _iso(today),
      dateStarted: lastRead == null
          ? null
          : _start(cell('Dates Read'), lastRead),
      dateFinished: lastRead,
      shelfId: shelfId,
      isbn: _isbn(cell('ISBN/UID')),
      userReview: review.isEmpty ? null : review,
      narrator: bookTypeId == BookType.audiobook
          ? _narrators(cell('Contributors'))
          : null,
    );

    return StoryGraphRow._(book, tags, int.tryParse(cell('Read Count')) ?? 0);
  }

  static String _iso(DateTime d) => d.toIso8601String().split('T')[0];

  /// "2026/08/06" as "2026-08-06"; null for anything else.
  static String? _date(String s) {
    final m = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$').firstMatch(s);
    if (m == null) return null;
    return _iso(DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)));
  }

  /// The start of the read that ended on [finished], when "Dates Read" gives
  /// it as a "start-finish" range; otherwise [finished], as the Goodreads
  /// import does.
  static String _start(String datesRead, String finished) {
    const day = r'(\d{4}/\d{1,2}/\d{1,2})';
    for (final m in RegExp('$day\\s*-\\s*$day').allMatches(datesRead)) {
      final start = _date(m[1]!);
      if (start != null && _date(m[2]!) == finished) return start;
    }
    return finished;
  }

  /// ISBN-10 or 13 only: the column also holds StoryGraph's own ids.
  static String? _isbn(String s) {
    final digits = s.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    return RegExp(r'^(\d{9}[\dX]|\d{13})$').hasMatch(digits) ? digits : null;
  }

  /// The "(Narrator)" entries of "Name (Role), Name (Role)", each once.
  static String? _narrators(String contributors) {
    final names = <String>{
      for (final m in RegExp(r'([^,()]+)\(Narrator\)').allMatches(contributors))
        m[1]!.trim(),
    }..remove('');
    return names.isEmpty ? null : names.join(', ');
  }

  /// A review without the HTML it may be written in.
  static String _plainText(String s) => s
      .replaceAll(
        RegExp(r'<br\s*/?>|</(p|div|li)>', caseSensitive: false),
        '\n',
      )
      .replaceAll(
        RegExp(
          r'</?(p|div|span|em|strong|b|i|u|ul|ol|li|blockquote)\b[^>]*>',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
