import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/services/book_search_service.dart';

/// What the lookup for a scanned ISBN came back with.
enum ScanMatch {
  found,

  /// Open Library has no book with that ISBN.
  notFound,

  /// Open Library couldn't be reached; trying again may find it.
  offline,
}

/// One scanned book waiting in a batch: matched on Open Library, or not —
/// then the reader fills in its details before it can be added.
class ScanItem {
  ScanItem.found(this.isbn, BookSearchResult this.result)
    : match = ScanMatch.found,
      isbnValue = isbn,
      title = result.title,
      author = result.author,
      pageCount = result.pageCount;

  ScanItem.unmatched(this.isbn, this.match)
    : result = null,
      isbnValue = isbn,
      title = '',
      author = '',
      selected = false;

  /// The scanned barcode.
  final String isbn;
  final ScanMatch match;

  /// The lookup's book; null when unmatched.
  final BookSearchResult? result;

  // Editable copies of every field that gets saved, so the user can correct a
  // bad match in the review sheet. Seeded from the lookup / batch defaults.
  String title;
  String author;
  String isbnValue;
  int? pageCount;
  int bookTypeId = 1;
  int shelfId = Shelf.wantToRead;
  double? rating;
  bool isFavorite = false;

  // The cover as it will be saved, and the one the strip and review list
  // draw: the lookup's once it has downloaded, or whatever the edit screen
  // handed back. Drawing the lookup's URL instead showed covers whose
  // download had failed, which then weren't saved.
  final ValueNotifier<File?> cover = ValueNotifier(null);
  // Lookup-cover download kicked off at scan time so it's ready (local) by
  // the time the user saves — keeps the save fast and covers present up front.
  Future<void>? coverFetch;
  // Set once the edit screen has had its say: the cover is then exactly what
  // it returned, even if that is none, and the lookup's no longer applies.
  bool coverEdited = false;
  // The series Open Library puts the book in, looked up at scan time like
  // the cover; the edit screen's answer replaces it.
  String? seriesName;
  double? seriesPosition;
  Future<void>? seriesFetch;
  // What the book is about, looked up at scan time the same way.
  String? description;
  Future<void>? descriptionFetch;
  // Per-book tags chosen in the edit screen (merged with the batch-wide tags).
  Set<int> tagIds = {};
  // Full field map returned by the edit screen — persisted verbatim so every
  // edited field sticks. Null until the book is opened in the editor.
  Map<String, dynamic>? editedData;
  // Title+author already in the library. Still addable — just flagged.
  bool isDuplicate = false;
  bool selected = true;

  /// A retry of an [ScanMatch.offline] lookup is under way.
  bool retrying = false;

  /// Unmatched and not yet filled in: nothing to add.
  bool get needsDetails => match != ScanMatch.found && editedData == null;

  /// What waiting for the background lookups means before saving.
  Iterable<Future<void>> get fetches => [
    if (!coverEdited && coverFetch != null) coverFetch!,
    if (editedData == null && seriesFetch != null) seriesFetch!,
    if (editedData == null && descriptionFetch != null) descriptionFetch!,
  ];
}

/// The batch scanner's books, newest first, and the barcodes still being
/// looked up — shared by the scanner and its review sheet, which both
/// redraw as it changes.
class ScanQueue extends ChangeNotifier {
  final List<ScanItem> items = [];

  /// ISBNs scanned whose lookups haven't come back yet, newest first.
  final List<String> pending = [];

  bool get isEmpty => items.isEmpty && pending.isEmpty;

  /// The books that would be added.
  List<ScanItem> get toAdd =>
      [for (final i in items) if (i.selected && !i.needsDetails) i];

  /// How many times [isbn] is in this batch, looked up or not.
  int count(String isbn) =>
      pending.where((p) => p == isbn).length +
      items.where((i) => i.isbn == isbn).length;

  void startLookup(String isbn) {
    pending.insert(0, isbn);
    notifyListeners();
  }

  /// [item] in, its lookup done.
  void finishLookup(String isbn, ScanItem item) {
    pending.remove(isbn);
    items.insert(0, item);
    notifyListeners();
  }

  /// [old]'s place taken by [fresh], from a retried lookup.
  void replace(ScanItem old, ScanItem fresh) {
    final at = items.indexOf(old);
    if (at < 0) return;
    items[at] = fresh;
    notifyListeners();
  }

  void remove(ScanItem item) {
    items.remove(item);
    notifyListeners();
  }

  void removeAll(Iterable<ScanItem> gone) {
    final set = gone.toSet();
    items.removeWhere(set.contains);
    notifyListeners();
  }

  /// Something about an item changed.
  void changed() => notifyListeners();
}
