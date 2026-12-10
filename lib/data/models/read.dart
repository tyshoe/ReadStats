import 'package:read_stats/data/models/read_status.dart';

/// One time through a book: started, and maybe finished or given up on. A
/// book read twice has two.
///
/// The book row's `date_started`, `date_finished`, `rating` and
/// `user_review` are a mirror of its reads (`BookMirror`), so screens that
/// only need the current state keep reading the book.
class Read {
  /// Null until stored.
  final int? id;
  final int bookId;

  /// A [ReadStatus].
  final int status;

  /// ISO strings, as the book's dates are. Either may be missing: old data
  /// often has no start, and a book can be finished without a date.
  final String? startedAt;

  /// When a finished or abandoned read ended. Null on a reading read.
  final String? finishedAt;

  /// The reader's rating of this read; null is "not rated", not 0 stars.
  final double? rating;
  final String? review;

  /// When the read was made, the tiebreak when its dates say nothing.
  final String createdAt;

  const Read({
    this.id,
    required this.bookId,
    required this.status,
    this.startedAt,
    this.finishedAt,
    this.rating,
    this.review,
    required this.createdAt,
  });

  bool get isReading => status == ReadStatus.reading;
  bool get isFinished => status == ReadStatus.finished;
  bool get isAbandoned => status == ReadStatus.abandoned;
  bool get isEnded => ReadStatus.isEnded(status);

  static const Object _keep = Object();

  /// A copy with the fields given changed; pass null to clear a nullable one.
  Read copyWith({
    Object? id = _keep,
    int? bookId,
    int? status,
    Object? startedAt = _keep,
    Object? finishedAt = _keep,
    Object? rating = _keep,
    Object? review = _keep,
    String? createdAt,
  }) =>
      Read(
        id: identical(id, _keep) ? this.id : id as int?,
        bookId: bookId ?? this.bookId,
        status: status ?? this.status,
        startedAt:
            identical(startedAt, _keep) ? this.startedAt : startedAt as String?,
        finishedAt: identical(finishedAt, _keep)
            ? this.finishedAt
            : finishedAt as String?,
        rating: identical(rating, _keep) ? this.rating : rating as double?,
        review: identical(review, _keep) ? this.review : review as String?,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toMap() => {
        'id': ?id,
        'book_id': bookId,
        'status': status,
        'started_at': startedAt,
        'finished_at': finishedAt,
        'rating': rating,
        'review': review,
        'created_at': createdAt,
      };

  factory Read.fromMap(Map<String, dynamic> map) => Read(
        id: _int(map['id']),
        bookId: _int(map['book_id']) ?? 0,
        status: _int(map['status']) ?? ReadStatus.finished,
        startedAt: _text(map['started_at']),
        finishedAt: _text(map['finished_at']),
        rating: (map['rating'] is num)
            ? (map['rating'] as num).toDouble()
            : double.tryParse(map['rating']?.toString() ?? ''),
        review: _text(map['review']),
        createdAt: _text(map['created_at']) ?? '',
      );

  static int? _int(Object? v) =>
      v is int ? v : int.tryParse(v?.toString() ?? '');

  static String? _text(Object? v) {
    final s = v?.toString();
    return s == null || s.isEmpty ? null : s;
  }

  @override
  String toString() => 'Read($id, book $bookId, status $status, '
      '$startedAt → $finishedAt, rating $rating)';
}
