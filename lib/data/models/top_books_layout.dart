/// How the Profile's Top books card lays out its covers. Two ways:
///
/// * Highlight top 3 — the top 5 as a block, #1 twice the size and #2–#5
///   beside it (#2 and #3 set apart by their medals rather than size), then
///   the rest of [count] in rows of five: 5 · 5+5 · 5+5+5 …
/// * A plain grid of [columns] × [rows], every place the same size.
///
/// Rows are worked out here; sizes are the grid widget's job.
class TopBooksLayout {
  final bool highlightTop3;

  /// How many places, with the top three highlighted.
  final int count;

  /// The grid's width and height, without.
  final int columns;
  final int rows;

  /// "1. Title — Author" under the covers.
  final bool showTitles;

  const TopBooksLayout({
    required this.highlightTop3,
    required this.count,
    required this.columns,
    required this.rows,
    required this.showTitles,
  });

  /// The counts offered with the top three highlighted, and the most a list
  /// holds.
  static const counts = [5, 10, 15, 20, 25];
  static const maxCount = 25;

  static const minColumns = 2;
  static const maxColumns = 6;
  static const maxRows = 5;

  /// The defaults: Top 5, the top three highlighted; with that off, a year
  /// a grid five wide and two high, all time five by four.
  static const standardYear = TopBooksLayout(
    highlightTop3: true,
    count: 5,
    columns: 5,
    rows: 2,
    showTitles: false,
  );
  static const standardAllTime = TopBooksLayout(
    highlightTop3: true,
    count: 5,
    columns: 5,
    rows: 4,
    showTitles: false,
  );

  /// How many places the card shows.
  int get places => highlightTop3 ? count : columns * rows;

  /// The plain grid's rows for [n] places — [n] can pass [places] on the
  /// ranking page, where books ranked past the card follow on.
  List<int> rowsFor(int n) => [
    for (var left = n; left > 0; left -= columns) left.clamp(0, columns),
  ];

  TopBooksLayout copyWith({
    bool? highlightTop3,
    int? count,
    int? columns,
    int? rows,
    bool? showTitles,
  }) => TopBooksLayout(
    highlightTop3: highlightTop3 ?? this.highlightTop3,
    count: count ?? this.count,
    columns: columns ?? this.columns,
    rows: rows ?? this.rows,
    showTitles: showTitles ?? this.showTitles,
  );

  String encode() =>
      'v3,${highlightTop3 ? 1 : 0},$count,$columns,$rows,${showTitles ? 1 : 0}';

  /// v4 is v3 with a by-rating flag on the end, from a style since taken
  /// out; the flag is ignored. Anything else — nothing saved, or an earlier
  /// layout — reads as [fallback].
  static TopBooksLayout decode(String? value, TopBooksLayout fallback) {
    final parts = value?.split(',');
    final ok = switch (parts) {
      ['v3', _, _, _, _, _] || ['v4', _, _, _, _, _, _] => true,
      _ => false,
    };
    if (parts == null || !ok) return fallback;
    final n = parts.skip(1).map(int.tryParse).toList();
    if (n.contains(null)) return fallback;
    return TopBooksLayout(
      highlightTop3: n[0] == 1,
      count: counts.contains(n[1]) ? n[1]! : fallback.count,
      columns: n[2]!.clamp(minColumns, maxColumns),
      rows: n[3]!.clamp(1, maxRows),
      showTitles: n[4] == 1,
    );
  }
}
