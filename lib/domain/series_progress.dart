import 'package:read_stats/data/models/series_order.dart';
import 'package:read_stats/data/models/shelf.dart';

/// Where one number of a series stands for the reader.
enum SeriesSlotState { finished, reading, unfinished, toRead, missing }

/// One number in a series: the books the reader has at that number (often
/// one; a paperback and an audiobook of the same book make two), or none.
class SeriesSlot {
  final double position;
  final List<Map<String, dynamic>> books;
  final SeriesSlotState state;

  /// A number held for a book the reader doesn't have yet — `id`, `title`.
  /// Only on missing slots: a book at the same number takes its place.
  final Map<String, dynamic>? placeholder;

  const SeriesSlot(this.position, this.books, this.state, {this.placeholder});

  /// Where this number falls in the story: the earliest place any of its
  /// books (or its placeholder) was given, else its number. A number with
  /// nothing at it goes last — where its book falls in the story isn't known.
  double get timeline {
    if (books.isEmpty && placeholder == null) return double.infinity;
    double? earliest;
    for (final b in books) {
      final t = (b['series_timeline'] as num?)?.toDouble();
      if (t != null && (earliest == null || t < earliest)) earliest = t;
    }
    return earliest ??
        (placeholder?['timeline'] as num?)?.toDouble() ??
        position;
  }

  /// The year the book here first came out, where any copy records it.
  int? get firstPublished {
    int? earliest;
    for (final b in books) {
      final y = b['first_published'] as int?;
      if (y != null && (earliest == null || y < earliest)) earliest = y;
    }
    return earliest;
  }

  bool get isMissing => books.isEmpty;

  /// Missing, but held by a placeholder.
  bool get isPlanned => books.isEmpty && placeholder != null;

  /// The placeholder's title, if it has one.
  String? get plannedTitle => placeholder?['title'] as String?;

  /// The copy to open — the one furthest along.
  Map<String, dynamic>? get book => books.isEmpty ? null : books.first;
}

/// A series as the reader has it: every number from 1 to the highest they
/// own (gaps included), what state each is in, and what comes next.
///
/// Built from the books in one series. Shared by the Library's series rows,
/// the Series page and the book detail strip, so all three agree.
class SeriesProgress {
  final int seriesId;
  final String name;

  /// The order [slots] are in, which "Up next" follows.
  final SeriesOrder order;

  /// Every number, in [order].
  final List<SeriesSlot> slots;

  /// Books with no number. Counted, but not placed in the strip.
  final List<Map<String, dynamic>> unnumbered;

  SeriesProgress._(
      this.seriesId, this.name, this.order, this.slots, this.unnumbered);

  /// [placeholders] are rows of `series_placeholders`: numbers held for
  /// books not in the library. They count toward the series, unread.
  ///
  /// In [SeriesOrder.timeline], numbers go by [SeriesSlot.timeline]; one
  /// with no place of its own sits where its number does.
  factory SeriesProgress.from(
    int seriesId,
    List<Map<String, dynamic>> books, {
    List<Map<String, dynamic>> placeholders = const [],
    SeriesOrder order = SeriesOrder.release,
  }) {
    final name = books
            .map((b) => b['series_name'] as String?)
            .firstWhere((n) => n != null && n.isNotEmpty, orElse: () => null) ??
        'Series';

    final byPosition = <double, List<Map<String, dynamic>>>{};
    final unnumbered = <Map<String, dynamic>>[];
    for (final b in books) {
      final p = (b['series_position'] as num?)?.toDouble();
      if (p == null) {
        unnumbered.add(b);
      } else {
        byPosition.putIfAbsent(p, () => []).add(b);
      }
    }

    final planned = <double, Map<String, dynamic>>{
      for (final p in placeholders)
        if ((p['position'] as num?) != null)
          (p['position'] as num).toDouble(): p,
    };

    // Whole numbers up to the highest one owned or planned, so a gap shows
    // as a gap; in-between numbers (a #1.5 novella) only when they're there.
    final positions = <double>{...byPosition.keys, ...planned.keys};
    if (positions.isNotEmpty) {
      final top = positions.reduce((a, b) => a > b ? a : b).floor();
      for (var i = 1; i <= top; i++) {
        positions.add(i.toDouble());
      }
    }
    final ordered = positions.toList()..sort();

    final slots = [
      for (final p in ordered)
        _slot(p, byPosition[p] ?? const [], planned[p]),
    ];
    if (order == SeriesOrder.timeline) {
      slots.sort((a, b) {
        final byTimeline = a.timeline.compareTo(b.timeline);
        return byTimeline != 0 ? byTimeline : a.position.compareTo(b.position);
      });
    }
    return SeriesProgress._(seriesId, name, order, slots, unnumbered);
  }

  /// Orders two books of one series the way [order] reads them: by number
  /// or by place in the story, unnumbered last — for lists built straight
  /// from book rows, like the Library's series groups.
  static int compareBooks(
      Map<String, dynamic> a, Map<String, dynamic> b, SeriesOrder order) {
    final byKey = orderKey(a, order).compareTo(orderKey(b, order));
    if (byKey != 0) return byKey;
    return ((a['series_position'] as num?) ?? double.infinity)
        .compareTo((b['series_position'] as num?) ?? double.infinity);
  }

  /// Where a book row falls in [order]: its number, or its place in the
  /// story (its number when it has none). Unnumbered books come last.
  static double orderKey(Map<String, dynamic> book, SeriesOrder order) {
    final position = (book['series_position'] as num?)?.toDouble();
    if (position == null) return double.infinity;
    if (order == SeriesOrder.release) return position;
    return (book['series_timeline'] as num?)?.toDouble() ?? position;
  }

  /// Every number, lowest first, whatever [order] is.
  List<SeriesSlot> get byNumber =>
      [...slots]..sort((a, b) => a.position.compareTo(b.position));

  /// Whether any book or placeholder has been given a place in the story of
  /// its own, so the timeline no longer simply follows the numbers.
  bool get hasTimeline => slots.any((s) =>
      s.books.any((b) => b['series_timeline'] != null) ||
      s.placeholder?['timeline'] != null);

  /// When the numbers look like story order rather than release order — a
  /// prequel written later numbered #0, say — the renumbering that fixes it:
  /// new numbers by the year each book first came out, with the old numbers
  /// kept as the timeline. Null when there's nothing to fix or not enough to
  /// go on:
  ///
  /// * the reader has already set a timeline of their own;
  /// * a number is missing with nothing holding it (where would it go?);
  /// * an owned book has no year;
  /// * a placeholder sits between owned books — it may be out already, and
  ///   a placeholder has no year to place it by.
  ///
  /// Placeholders follow the owned books, in their order, as books not out
  /// yet do. Unnumbered books aren't touched.
  SeriesRenumber? get releaseFix {
    if (hasTimeline) return null;
    final numbered = byNumber;
    final owned = [for (final s in numbered) if (!s.isMissing) s];
    final planned = [for (final s in numbered) if (s.isPlanned) s];
    if (owned.length < 2) return null;
    if (numbered.any((s) => s.isMissing && !s.isPlanned)) return null;
    if (owned.any((s) => s.firstPublished == null)) return null;
    if (planned.isNotEmpty &&
        planned.first.position < owned.last.position) {
      return null;
    }

    var outOfOrder = false;
    for (var i = 1; i < owned.length; i++) {
      if (owned[i].firstPublished! < owned[i - 1].firstPublished!) {
        outOfOrder = true;
        break;
      }
    }
    if (!outOfOrder) return null;

    final released = [...owned]..sort((a, b) {
        final byYear = a.firstPublished!.compareTo(b.firstPublished!);
        return byYear != 0 ? byYear : a.position.compareTo(b.position);
      });
    final books = <int, ({double position, double timeline})>{};
    final placeholders = <int, ({double position, double timeline})>{};
    var number = 0.0;
    for (final s in released) {
      number++;
      for (final b in s.books) {
        books[b['id'] as int] = (position: number, timeline: s.position);
      }
    }
    for (final s in planned) {
      number++;
      placeholders[s.placeholder!['id'] as int] =
          (position: number, timeline: s.position);
    }
    return SeriesRenumber(books, placeholders);
  }

  static SeriesSlot _slot(double position, List<Map<String, dynamic>> books,
      Map<String, dynamic>? placeholder) {
    if (books.isEmpty) {
      return SeriesSlot(position, const [], SeriesSlotState.missing,
          placeholder: placeholder);
    }
    final sorted = [...books]..sort((a, b) => _rank(a).compareTo(_rank(b)));
    return SeriesSlot(position, sorted, _stateOf(sorted.first));
  }

  /// Furthest along first: finished, reading, unfinished, to read.
  static int _rank(Map<String, dynamic> b) => switch (_stateOf(b)) {
        SeriesSlotState.finished => 0,
        SeriesSlotState.reading => 1,
        SeriesSlotState.unfinished => 2,
        _ => 3,
      };

  static SeriesSlotState _stateOf(Map<String, dynamic> b) =>
      switch (b['shelf_id'] as int?) {
        Shelf.finished => SeriesSlotState.finished,
        Shelf.currentlyReading => SeriesSlotState.reading,
        Shelf.unfinished => SeriesSlotState.unfinished,
        _ => SeriesSlotState.toRead,
      };

  /// Numbers in the strip plus unnumbered books.
  int get total => slots.length + unnumbered.length;

  int get read =>
      slots.where((s) => s.state == SeriesSlotState.finished).length +
      unnumbered
          .where((b) => _stateOf(b) == SeriesSlotState.finished)
          .length;

  bool get isComplete => total > 0 && read == total;

  /// Every book the reader owns, in reading order.
  List<Map<String, dynamic>> get books => [
        for (final s in slots) ...s.books,
        ...unnumbered,
      ];

  /// What to read next: the book in progress if there is one, otherwise the
  /// first number not yet read — owned or missing.
  SeriesSlot? get nextUp {
    for (final s in slots) {
      if (s.state == SeriesSlotState.reading) return s;
    }
    for (final s in slots) {
      if (s.state == SeriesSlotState.toRead ||
          s.state == SeriesSlotState.missing) {
        return s;
      }
    }
    return null;
  }

  /// The number a new book most likely takes: the first open gap, or one
  /// past the end.
  double get nextFreeNumber {
    final numbered = byNumber;
    for (final s in numbered) {
      if (s.isMissing && !s.isPlanned) return s.position;
    }
    if (numbered.isEmpty) return 1;
    return numbered.last.position.floorToDouble() + 1;
  }

  /// The most common author, for a series written by one person.
  String? get author {
    final counts = <String, int>{};
    for (final b in books) {
      final a = (b['author'] as String?)?.trim();
      if (a != null && a.isNotEmpty) counts[a] = (counts[a] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  /// "Book 3", or "Book 1.5" for an in-between number.
  static String label(double position) => 'Book ${formatNumber(position)}';

  static String formatNumber(double position) =>
      position == position.roundToDouble()
          ? position.toInt().toString()
          : position.toString();

  /// Groups [books] by series. Books without one are left out.
  static Map<int, List<Map<String, dynamic>>> bySeries(
    Iterable<Map<String, dynamic>> books,
  ) {
    final map = <int, List<Map<String, dynamic>>>{};
    for (final b in books) {
      final id = b['series_id'] as int?;
      if (id != null) map.putIfAbsent(id, () => []).add(b);
    }
    return map;
  }
}

/// New numbers for a series, and the places in its timeline that keep the
/// order it had — by book id and placeholder id. See
/// [SeriesProgress.releaseFix].
class SeriesRenumber {
  final Map<int, ({double position, double timeline})> books;
  final Map<int, ({double position, double timeline})> placeholders;

  const SeriesRenumber(this.books, this.placeholders);
}
