/// Where one read of a book stands. Stable ids, stored in `reads.status`.
abstract final class ReadStatus {
  /// Being read now. A book has at most one.
  static const int reading = 1;

  /// Read to the end. Counts as a book finished.
  static const int finished = 2;

  /// Given up on, or put back on the pile part-way. Never counts as finished.
  static const int abandoned = 3;

  /// Whether a read with [status] is over, one way or the other.
  static bool isEnded(int status) => status != reading;
}
