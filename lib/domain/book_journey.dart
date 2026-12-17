/// One day of a [BookJourney]: what was read on it.
typedef JourneyDay = ({DateTime day, int minutes, int pages});

/// One read of a book, day by day: which days it was read on and how much,
/// from the first session to the last. What the share cards draw.
class BookJourney {
  /// The days read on, oldest first, each once.
  final List<JourneyDay> days;
  final int sessions;
  final int minutes;
  final int pages;

  /// Minutes in the longest session.
  final int longest;

  const BookJourney._({
    required this.days,
    required this.sessions,
    required this.minutes,
    required this.pages,
    required this.longest,
  });

  /// From the read's session rows, in any order. Rows without a date count
  /// toward the totals but have no day to go on.
  factory BookJourney.from(Iterable<Map<String, dynamic>> sessions) {
    final byDay = <DateTime, (int, int)>{};
    var count = 0, minutes = 0, pages = 0, longest = 0;
    for (final s in sessions) {
      final m = (s['duration_minutes'] as num?)?.toInt() ?? 0;
      final p = (s['pages_read'] as num?)?.toInt() ?? 0;
      count++;
      minutes += m;
      pages += p;
      if (m > longest) longest = m;
      final at = DateTime.tryParse(s['date']?.toString() ?? '');
      if (at == null) continue;
      final day = DateTime(at.year, at.month, at.day);
      final (dm, dp) = byDay[day] ?? (0, 0);
      byDay[day] = (dm + m, dp + p);
    }
    final order = byDay.keys.toList()..sort();
    return BookJourney._(
      days: [
        for (final d in order)
          (day: d, minutes: byDay[d]!.$1, pages: byDay[d]!.$2),
      ],
      sessions: count,
      minutes: minutes,
      pages: pages,
      longest: longest,
    );
  }

  /// Whether amounts are compared by time. Sessions logged by pages alone
  /// have none to compare.
  bool get byTime => minutes > 0;

  int amountOf(JourneyDay day) => byTime ? day.minutes : day.pages;

  /// First day to last, both counted.
  int get span =>
      days.isEmpty ? 0 : _between(days.first.day, days.last.day) + 1;

  /// The amount read along the way, one bar a day, days not read as 0. A read
  /// longer than [most] days is cut into stretches of equal length instead.
  List<int> bars(int most) {
    if (days.isEmpty) return const [];
    final step = (span / most).ceil();
    final bars = List.filled((span / step).ceil(), 0);
    for (final d in days) {
      bars[_between(days.first.day, d.day) ~/ step] += amountOf(d);
    }
    return bars;
  }

  // In UTC, so a clock change can't make a day 23 hours long.
  static int _between(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
