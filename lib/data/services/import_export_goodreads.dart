part of 'import_export_service.dart';

/// Reading a Goodreads library export into ReadStats books.
extension _GoodreadsImport on ImportExportService {
  List<List<dynamic>> _parseGoodreadsCSV(String csvString) {
    final raw = CsvToListConverter(
      eol: '\n',
      fieldDelimiter: ',',
      textDelimiter: '"',
      shouldParseNumbers: false,
    ).convert(csvString);

    return raw.map((row) => row.map((cell) {
      if (cell is String) {
        return cell.replaceAll(RegExp(r'^="|"$'), '').replaceAll('""', '"');
      }
      return cell;
    }).toList()).toList();
  }

  Future<int> _parseAndInsertGoodreadsBooks(List<List<dynamic>> rows) async {
    if (rows.isEmpty) return 0;

    final header = rows.first.map((e) {
      return e.toString()
          .replaceAll(RegExp(r'^="|"$'), '')
          .replaceAll('""', '"')
          .trim();
    }).toList();

    final colIndex = <String, int>{
      for (var i = 0; i < header.length; i++) header[i]: i,
    };

    String? getString(List<dynamic> row, String name) {
      if (!colIndex.containsKey(name) || colIndex[name]! >= row.length) return null;
      return row[colIndex[name]!]?.toString()
          .replaceAll(RegExp(r'^="|"$'), '')
          .replaceAll('""', '"');
    }

    DateTime? parseGoodreadsDate(String? s) {
      if (s == null || s.isEmpty) return null;
      try {
        final parts = s.split('/');
        if (parts.length == 3) {
          return DateTime(
            int.parse(parts[0]),
            int.parse(parts[1]),
            int.parse(parts[2]),
          );
        }
      } catch (_) {}
      return null;
    }

    final books = <Book>[];
    // Each book's Read Count, in step with [books].
    final readCounts = <int>[];
    for (final row in rows.skip(1)) {
      try {
        final r = row.map((cell) => cell is String
            ? cell.replaceAll(RegExp(r'^="|"$'), '').replaceAll('""', '"')
            : cell).toList();

        final isCompleted = getString(r, 'Date Read')?.isNotEmpty ?? false;
        final dateRead = parseGoodreadsDate(getString(r, 'Date Read'))
            ?.toIso8601String()
            .split('T')[0];

        // The shelf Goodreads has the book on. Its own three map across, and
        // did-not-finish, where ReadStats' export puts unfinished books;
        // anything else (another custom exclusive shelf, or an export
        // without the column) goes by whether the book was read.
        final shelfId = switch (getString(r, 'Exclusive Shelf')?.trim()) {
          'read' => Shelf.finished,
          'currently-reading' => Shelf.currentlyReading,
          'to-read' => Shelf.wantToRead,
          'did-not-finish' => Shelf.unfinished,
          _ => isCompleted ? Shelf.finished : Shelf.wantToRead,
        };

        // Goodreads puts the series in the title: "Legendary (Caraval #2)".
        final rawTitle = getString(r, 'Title') ?? 'Unknown';
        final series = SeriesTitle.parse(rawTitle);

        books.add(Book(
          id: null,
          title: series?.title ?? rawTitle,
          seriesName: series?.series,
          seriesPosition: series?.position,
          author: getString(r, 'Author') ?? 'Unknown',
          wordCount: 0,
          pageCount: int.tryParse(getString(r, 'Number of Pages') ?? '') ?? 0,
          // Goodreads rates 1 to 5 and writes 0 for a book you haven't
          // rated — which here is no rating, not a rating of 0 stars.
          rating: switch (double.tryParse(getString(r, 'My Rating') ?? '')) {
            final stars? when stars > 0 => stars,
            _ => null,
          },
          isFavorite: false,
          bookTypeId: _bookTypeIdFromBinding(getString(r, 'Binding') ?? ''),
          dateAdded: parseGoodreadsDate(getString(r, 'Date Added'))
              ?.toIso8601String()
              .split('T')[0] ??
              DateTime.now().toIso8601String().split('T')[0],
          dateStarted: isCompleted ? dateRead : null,
          dateFinished: isCompleted ? dateRead : null,
          shelfId: shelfId,
          isbn: getString(r, 'ISBN13'),
          // Goodreads writes a review's line breaks as <br/>.
          userReview: getString(r, 'My Review')
              ?.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n'),
          // The work's year, not the edition's ("Year Published").
          firstPublished: switch (
              int.tryParse(getString(r, 'Original Publication Year') ?? '')) {
            final year? when year > 0 => year,
            _ => null,
          },
        ));
        readCounts.add(int.tryParse(getString(r, 'Read Count') ?? '') ?? 0);
      } catch (e) {
        if (kDebugMode) print('Skipping Goodreads row: $e');
      }
    }

    await SeriesRepository().resolveNames(books);
    if (books.isEmpty) return 0;
    final ids = await bookRepository.addBooksBatch(books);

    // A book read more times than its one pair of dates shows gets the
    // earlier reads, undated (see ImportedReads.withEarlierReads).
    final readRepository = ReadRepository();
    for (final (i, id) in ids.indexed) {
      if (id <= 0 || readCounts[i] <= 1) continue;
      final reads = await readRepository.getReads(id);
      final all = ImportedReads.withEarlierReads(reads,
          readCount: readCounts[i], shelfId: books[i].shelfId);
      if (all.length > reads.length) {
        await readRepository.importReads(id, all);
      }
    }
    return books.length;
  }

  int _bookTypeIdFromBinding(String binding) {
    final b = binding.toLowerCase();
    if (['audible audio', 'audio cassette', 'audio cd', 'audiobook'].contains(b)) return 4;
    if (['kindle edition', 'nook', 'ebook', 'digital', 'epub', 'pdf', 'mobi'].contains(b)) return 3;
    if (['hardcover', 'board book', 'library binding', 'leather bound', 'hardback'].contains(b)) return 2;
    return 1;
  }
}

/// Writing the library as a Goodreads library export: the CSV Goodreads
/// imports, and the one Open Library's importer reads too.
extension _GoodreadsExport on ImportExportService {
  /// Goodreads' columns, in its order. Open Library reads only ISBN, ISBN13,
  /// Title, My Rating, Exclusive Shelf and Date Read, and Book Id for the
  /// books without an ISBN, which it lists but can't import.
  static const _header = [
    'Book Id',
    'Title',
    'Author',
    'Author l-f',
    'Additional Authors',
    'ISBN',
    'ISBN13',
    'My Rating',
    'Average Rating',
    'Publisher',
    'Binding',
    'Number of Pages',
    'Year Published',
    'Original Publication Year',
    'Date Read',
    'Date Added',
    'Bookshelves',
    'Bookshelves with positions',
    'Exclusive Shelf',
    'My Review',
    'Spoiler',
    'Private Notes',
    'Read Count',
    'Recommended For',
    'Recommended By',
    'Owned Copies',
    'Original Purchase Date',
    'Original Purchase Location',
    'Condition',
    'Condition Description',
    'BCID',
  ];

  /// [isbn] as bare digits (an ISBN-10 may end in X), or '' when it isn't
  /// an ISBN-10 or 13.
  static String _isbnDigits(String? isbn) {
    final digits = (isbn ?? '')
        .replaceAll(RegExp('[^0-9Xx]'), '')
        .toUpperCase();
    return RegExp(r'^(\d{9}[\dX]|\d{13})$').hasMatch(digits) ? digits : '';
  }

  /// [isbn] as an ISBN-10 and an ISBN-13, each worked out from the other as
  /// Goodreads fills both. ReadStats' own import reads only the 13, and
  /// numbers starting 979 have no 10.
  static (String, String) _isbnPair(String? isbn) {
    final d = _isbnDigits(isbn);
    if (d.length == 10) {
      final core = '978${d.substring(0, 9)}';
      var sum = 0;
      for (var i = 0; i < 12; i++) {
        sum += int.parse(core[i]) * (i.isEven ? 1 : 3);
      }
      return (d, '$core${(10 - sum % 10) % 10}');
    }
    if (d.length == 13 && d.startsWith('978')) {
      final core = d.substring(3, 12);
      var sum = 0;
      for (var i = 0; i < 9; i++) {
        sum += (10 - i) * int.parse(core[i]);
      }
      final check = (11 - sum % 11) % 11;
      return ('$core${check == 10 ? 'X' : check}', d);
    }
    return ('', d);
  }

  /// [books] as Goodreads rows, header first. [reads] give each book's last
  /// finish and how many times it was read; [tags] become its shelves.
  List<List<String>> _goodreadsCsvRows(
    List<Book> books,
    List<Read> reads,
    Map<int, List<String>> tags,
  ) {
    final finishes = <int, List<String>>{};
    for (final read in reads) {
      if (!read.isFinished) continue;
      // Undated finishes still count as reads; '' keeps their place.
      finishes.putIfAbsent(read.bookId, () => []).add(read.finishedAt ?? '');
    }

    final day = DateFormat('yyyy/MM/dd');
    String date(String? iso) =>
        switch (iso == null ? null : DateTime.tryParse(iso)) {
          final d? => day.format(d),
          _ => '',
        };
    String number(double n) => n == n.roundToDouble() ? '${n.toInt()}' : '$n';
    // Goodreads wraps ISBNs as ="…" so spreadsheets keep them as text.
    String isbnCell(String digits) => '="$digits"';
    // "Mary Shelley" → "Shelley, Mary". Names already holding a comma (two
    // authors, or written last-first) are left alone.
    String lastFirst(String name) {
      final parts = name.trim().split(RegExp(r'\s+'));
      if (name.contains(',') || parts.length < 2) return name.trim();
      return '${parts.last}, ${parts.take(parts.length - 1).join(' ')}';
    }

    // Shelf names are lowercase words joined by hyphens.
    String shelf(String tag) => tag
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}_]+', unicode: true), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    return [
      _header,
      for (final b in books)
        () {
          final bookFinishes = finishes[b.id] ?? const <String>[];
          final dated = bookFinishes.where((f) => f.isNotEmpty).toList()
            ..sort();
          final finished = b.shelfId == Shelf.finished;
          final lastRead = dated.isNotEmpty
              ? dated.last
              : (finished ? b.dateFinished : null);
          // Open Library takes only Goodreads' three own shelves; a book
          // left unfinished goes on the shelf Goodreads readers use for it.
          final exclusive = switch (b.shelfId) {
            Shelf.currentlyReading => 'currently-reading',
            Shelf.wantToRead => 'to-read',
            Shelf.unfinished => 'did-not-finish',
            _ => 'read',
          };
          final (isbn10, isbn13) = _isbnPair(b.isbn);
          return [
            // Not a Goodreads id: Goodreads matches by ISBN, then title and
            // author. Prefixed so it can't be taken for one.
            'readstats-${b.id}',
            // Goodreads names the series in the title; the import reads it back.
            switch ((b.seriesName, b.seriesPosition)) {
              (final series?, final n?) =>
                '${b.title} ($series, #${number(n)})',
              _ => b.title,
            },
            b.author,
            lastFirst(b.author),
            '',
            isbnCell(isbn10),
            isbnCell(isbn13),
            // Whole stars; 0 is "not rated".
            '${(b.rating ?? 0).round().clamp(0, 5)}',
            '',
            b.editionPublisher ?? '',
            switch (b.bookTypeId) {
              BookType.hardback => 'Hardcover',
              BookType.ebook => 'ebook',
              BookType.audiobook => 'Audiobook',
              _ => 'Paperback',
            },
            (b.pageCount ?? 0) > 0 ? '${b.pageCount}' : '',
            b.editionYear?.toString() ?? '',
            b.firstPublished?.toString() ?? '',
            date(lastRead),
            date(b.dateAdded),
            {
              for (final tag in tags[b.id] ?? const <String>[]) shelf(tag),
              if (b.isFavorite) 'favorites',
              exclusive,
            }.where((s) => s.isNotEmpty).join(', '),
            '',
            exclusive,
            // One line per row: Open Library splits the file on line breaks.
            b.userReview?.replaceAll(RegExp(r'\r\n|\r|\n'), '<br/>') ?? '',
            '',
            '',
            '${bookFinishes.isEmpty && finished ? 1 : bookFinishes.length}',
            '',
            '',
            '0',
            '',
            '',
            '',
            '',
            '',
          ];
        }(),
    ];
  }
}
