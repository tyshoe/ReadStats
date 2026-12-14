/// A book in Recently Deleted: what its row there shows. Everything needed to
/// bring it back stays in the database.
class DeletedBook {
  /// How long a deleted book can be recovered.
  static const int daysKept = 30;

  /// The id it had, and takes back when restored.
  final int id;
  final String title;
  final String author;
  final DateTime deletedAt;
  final int coverShape;

  /// Full path to its set-aside cover, or null if it had none.
  final String? coverPath;

  const DeletedBook({
    required this.id,
    required this.title,
    required this.author,
    required this.deletedAt,
    required this.coverShape,
    this.coverPath,
  });

  /// Days until it is gone for good, counting today.
  int daysLeft(DateTime now) =>
      (daysKept - now.difference(deletedAt).inDays).clamp(1, daysKept);
}
