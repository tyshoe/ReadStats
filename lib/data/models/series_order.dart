/// The order a series is read in. Stored by [id] in `series.reading_order`.
enum SeriesOrder {
  /// By the books' numbers: the order they came out in.
  release(0, 'Release order'),

  /// By where each falls in the story. Follows the numbers until the reader
  /// drags a book somewhere else.
  timeline(1, 'Timeline order');

  final int id;
  final String label;
  const SeriesOrder(this.id, this.label);

  static SeriesOrder fromId(int? id) =>
      id == timeline.id ? timeline : release;
}
