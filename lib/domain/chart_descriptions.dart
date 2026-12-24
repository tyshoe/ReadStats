import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:read_stats/domain/spending_summary.dart';

// What a screen reader says in place of a chart: what it shows, its highest
// and lowest, and where it is heading. Never every bar, and never what stands
// in text beside it.

/// One bar of a chart, or one stretch of a line.
class ChartPoint {
  /// As it is said: "March", not "Mar".
  final String name;
  final int value;

  /// Cut short — a month still under way. It can be the highest, but a low
  /// figure means nothing yet, so it is never called the lowest.
  final bool partial;

  const ChartPoint(this.name, this.value, {this.partial = false});
}

/// "By month, January to December. Highest: March, 5 books. Lowest: July,
/// 1 book. Rising toward the end."
///
/// [lead] says what the chart is, and [unit] what one point of it is.
/// [amount] puts a value into words; without it only the names are given.
/// With [running] the chart draws a total growing, so the points are what
/// each added to it. [trend] is for charts through time.
String describeChart(
  List<ChartPoint> points, {
  required String lead,
  required String unit,
  String Function(int value)? amount,
  bool running = false,
  bool trend = false,
}) {
  final start = points.length > 1
      ? '$lead, ${points.first.name} to ${points.last.name}.'
      : '$lead.';
  final some = [
    for (final p in points)
      if (p.value > 0) p,
  ];
  if (some.isEmpty) return '$start Nothing logged.';

  String said(List<ChartPoint> which) {
    final names = _names([for (final p in which) p.name], unit);
    if (amount == null) return names;
    final each = which.length > 1 ? ' each' : '';
    return '$names, ${amount(which.first.value)}$each';
  }

  if (points.length == 1) return '$start ${said(some)}.';
  if (some.length == 1) return '$start Only ${said(some)}.';

  final high = some.map((p) => p.value).reduce(math.max);
  if (points.every((p) => p.value == high)) {
    final same = amount == null ? '' : ', ${amount(high)}';
    return '$start The same every $unit$same.';
  }

  final whole = [
    for (final p in points)
      if (!p.partial) p,
  ];
  final low = whole.isEmpty ? high : whole.map((p) => p.value).reduce(math.min);
  final lowest = [
    for (final p in whole)
      if (p.value == low) p,
  ];
  return [
    start,
    '${running ? 'Most added' : 'Highest'}: '
        '${said([for (final p in some)
          if (p.value == high) p])}.',
    if (low == 0)
      'None: ${_names([for (final p in lowest) p.name], unit)}.'
    else if (low < high)
      '${running ? 'Least added' : 'Lowest'}: ${said(lowest)}.',
    if (trend) ?_trend(whole, running: running),
  ].join(' ');
}

/// Whether the second half held clearly more or less than the first. Null for
/// a chart with too little on it to have a direction, or without one.
String? _trend(List<ChartPoint> points, {required bool running}) {
  if (points.where((p) => p.value > 0).length < 4) return null;
  final half = points.length ~/ 2;
  int sum(Iterable<ChartPoint> which) => which.fold(0, (s, p) => s + p.value);
  final before = sum(points.take(half));
  final after = sum(points.skip(points.length - half));
  // A running total only ever climbs.
  if (after >= before * 1.5) {
    return running
        ? 'Climbing faster toward the end.'
        : 'Rising toward the end.';
  }
  if (before >= after * 1.5) {
    return running ? 'Slowing toward the end.' : 'Falling toward the end.';
  }
  return null;
}

/// "March", "March and May", "March, May and June", then "4 months".
String _names(List<String> names, String unit) => switch (names.length) {
  1 => names.single,
  <= 3 => '${names.take(names.length - 1).join(', ')} and ${names.last}',
  _ => '${names.length} ${unit}s',
};

/// The days with reading on them between [from] and [to], told by month: a
/// year of squares or dots.
String describeReadingDays(
  Iterable<DateTime> days, {
  required DateTime from,
  required DateTime to,
}) {
  final counts = <(int, int), int>{};
  for (final d in days) {
    if (d.isBefore(from) || d.isAfter(to)) continue;
    counts.update((d.year, d.month), (n) => n + 1, ifAbsent: () => 1);
  }
  // A year ending today has the same month at both ends.
  final name = DateFormat(from.year == to.year ? 'MMMM' : 'MMMM y');
  return describeChart(
    [
      for (
        var m = DateTime(from.year, from.month);
        !m.isAfter(to);
        m = DateTime(m.year, m.month + 1)
      )
        ChartPoint(
          name.format(m),
          counts[(m.year, m.month)] ?? 0,
          partial:
              m.isBefore(from) || DateTime(m.year, m.month + 1, 0).isAfter(to),
        ),
    ],
    lead: 'Days read by month',
    unit: 'month',
    amount: (n) => spokenCount(n, 'day'),
    trend: true,
  );
}

/// The spending line: since when, and the month that added most to it. The
/// total stands in text above it.
String describeSpending(
  List<PricedBook> books, {
  required String Function(double paid) amount,
}) {
  if (books.isEmpty) return 'Running total. Nothing logged.';
  final byMonth = <DateTime, double>{};
  for (final b in books) {
    byMonth.update(
      DateTime(b.bought.year, b.bought.month),
      (paid) => paid + b.paid,
      ifAbsent: () => b.paid,
    );
  }
  final months = byMonth.keys.toList()..sort();
  final name = DateFormat('MMMM y');
  final start = 'Running total since ${name.format(months.first)}.';
  final most = byMonth.values.reduce(math.max);
  if (most <= 0 || months.length == 1) return start;
  final top = [
    for (final m in months)
      if (byMonth[m] == most) name.format(m),
  ];
  return '$start Most in one month: ${_names(top, 'month')}, '
      '${amount(most)}${top.length > 1 ? ' each' : ''}.';
}

/// "5 hours 12 minutes", where the screen has "5h 12m".
String spokenMinutes(int minutes) {
  final hours = minutes ~/ 60, rest = minutes % 60;
  return [
    if (hours > 0) spokenCount(hours, 'hour'),
    if (rest > 0 || hours == 0) spokenCount(rest, 'minute'),
  ].join(' ');
}

/// "1 book", "1,240 pages".
String spokenCount(int count, String noun) =>
    '${NumberFormat('#,###').format(count)} $noun${count == 1 ? '' : 's'}';
