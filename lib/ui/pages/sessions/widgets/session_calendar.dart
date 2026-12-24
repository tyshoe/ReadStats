import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// One month of reading as a habit calendar, weeks starting on Sunday. The
/// weekday letters over it are [SessionsCalendarWeekdays], kept apart so they
/// hold still while months slide under them in [SessionsCalendarPager].
///
/// It answers one question — which days were read — so a day read is simply
/// marked, never shaded by how much: the month's totals sit above it and the
/// sessions below. Days read back to back within a week merge into one capsule,
/// so runs read at a glance; a day read on its own is a circle. Days not read
/// are only their number, and days still to come are dimmer. Today is ringed.
///
/// Beside each week, the weekly streak, one mark per week: weeks read in a
/// row join into one pill down the column, a dot for each week and a flame
/// with how many weeks it ran on the last — the live streak in the accent,
/// past ones in grey. A week with no reading is an empty ring, so the week
/// that broke a streak sits right under it; the week in progress rings in the
/// accent while a streak still rides on it. Runs crossing into another month
/// stay open at that edge, and count every week of the run, not just this
/// month's.
class SessionsCalendar extends StatelessWidget {
  /// Any day in the month to show.
  final DateTime month;

  /// Every session, not just this month's: a streak runs across months.
  final List<Map<String, dynamic>> sessions;

  const SessionsCalendar({
    super.key,
    required this.month,
    required this.sessions,
  });

  /// The streak column, and its gap from Saturday.
  static const _trackWidth = 32.0;
  static const _pillWidth = 26.0;
  static const _markSize = 8.0;
  static const _trackGap = 8.0;

  /// How many week rows [month] spans, four to six.
  static int weeksIn(DateTime month) {
    final leading = DateTime(month.year, month.month).weekday % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    return ((leading + days) / 7).ceil();
  }

  /// A day's share of the width, up to what a tablet still reads as a
  /// calendar rather than a grid of buttons.
  static double _cellFor(double width) =>
      math.min((width - _trackWidth - _trackGap) / 7, 52);

  /// One week row's height in a calendar [width] wide.
  static double rowHeightFor(double width) => _cellFor(width) * 0.92;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final readDays = <int>{};
    final weeksRead = <int>{};
    for (final s in sessions) {
      final date = DateTime.tryParse(s['date']?.toString() ?? '');
      if (date == null) continue;
      weeksRead.add(ReadingStats.weekOrdinal(date));
      if (date.year == month.year && date.month == month.month) {
        readDays.add(date.day);
      }
    }
    final thisWeek = ReadingStats.weekOrdinal(DateTime.now());

    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    final leading = DateTime(month.year, month.month).weekday % 7;
    final weeks = weeksIn(month);
    final fill = scheme.primary.withValues(alpha: 0.2);

    return LayoutBuilder(
      builder: (context, constraints) {
        final daysWidth = constraints.maxWidth - _trackWidth - _trackGap;
        final column = daysWidth / 7;
        final mark = _cellFor(constraints.maxWidth) * 0.8;
        final rowHeight = rowHeightFor(constraints.maxWidth);

        Widget week(int index) {
          int dayAt(int c) => index * 7 + c - leading + 1;
          bool inMonth(int d) => d >= 1 && d <= daysInMonth;

          // Runs of days read back to back in this week, as column spans.
          final runs = <(int, int)>[];
          for (var c = 0; c < 7; c++) {
            final d = dayAt(c);
            if (!inMonth(d) || !readDays.contains(d)) continue;
            if (runs.isNotEmpty && runs.last.$2 == c - 1) {
              runs.last = (runs.last.$1, c);
            } else {
              runs.add((c, c));
            }
          }

          final days = SizedBox(
            width: daysWidth,
            height: rowHeight,
            child: Stack(
              children: [
                for (final (start, end) in runs)
                  Positioned(
                    left: start * column + (column - mark) / 2,
                    width: (end - start) * column + mark,
                    top: (rowHeight - mark) / 2,
                    height: mark,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(mark / 2),
                      ),
                    ),
                  ),
                Row(
                  children: [
                    for (var c = 0; c < 7; c++)
                      Expanded(child: _day(theme, dayAt(c), readDays, mark)),
                  ],
                ),
              ],
            ),
          );

          // DateTime rolls day 0 and below back into the month before.
          final sunday = DateTime(
            month.year,
            month.month,
            1 - leading + 7 * index,
          );
          final first = math.max(dayAt(0), 1);
          final last = math.min(
            dayAt(6),
            DateUtils.getDaysInMonth(month.year, month.month),
          );
          final read = _runs([
            for (var d = first; d <= last; d++)
              if (readDays.contains(d)) d,
          ]);
          // A week at a time for screen readers: which days were read is told
          // by the marks behind them. A week still to come has nothing to say.
          final ahead = DateTime(
            month.year,
            month.month,
            first,
          ).isAfter(DateTime.now());
          return Semantics(
            container: true,
            label: ahead
                ? null
                : [
                    '${DateFormat('MMMM').format(month)} '
                        '${_runs([for (var d = first; d <= last; d++) d])}',
                    if (read.isNotEmpty) 'read $read',
                  ].join(', '),
            child: Row(
            children: [
              ExcludeSemantics(child: days),
              const SizedBox(width: _trackGap),
              SizedBox(
                width: _trackWidth,
                height: rowHeight,
                child: _weekMark(
                  theme,
                  week: ReadingStats.weekOrdinal(sunday),
                  isLastRow: index == weeks - 1,
                  weeksRead: weeksRead,
                  thisWeek: thisWeek,
                  inset: (rowHeight - mark) / 2,
                ),
              ),
            ],
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [for (var i = 0; i < weeks; i++) week(i)],
        );
      },
    );
  }

  /// The streak column for one week: its piece of a streak's pill, with a
  /// dot — or the streak's flame and length where the run ends — or a ring
  /// for a week without reading.
  Widget _weekMark(
    ThemeData theme, {
    required int week,
    required bool isLastRow,
    required Set<int> weeksRead,
    required int thisWeek,
    required double inset,
  }) {
    final scheme = theme.colorScheme;

    if (weeksRead.contains(week)) {
      final joinsAbove = weeksRead.contains(week - 1);
      final joinsBelow = weeksRead.contains(week + 1);
      var start = week;
      while (weeksRead.contains(start - 1)) {
        start--;
      }
      var end = week;
      while (weeksRead.contains(end + 1)) {
        end++;
      }
      // Alive while it reaches this week or last — this week is still open.
      final live = end >= thisWeek - 1;
      final weeksSoFar = week - start + 1;
      // At the run's end — or the month's last row, for a run that goes on
      // into the next: the count there is the run so far.
      final labelled = !joinsBelow || isLastRow;
      final foreground = live ? scheme.accentText : scheme.onSurfaceVariant;
      const cap = Radius.circular(_pillWidth / 2);

      return Semantics(
        label: labelled
            ? '$weeksSoFar ${weeksSoFar == 1 ? 'week' : 'weeks'} in a row'
            : null,
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.only(
            top: joinsAbove ? 0 : inset,
            bottom: joinsBelow ? 0 : inset,
            left: (_trackWidth - _pillWidth) / 2,
            right: (_trackWidth - _pillWidth) / 2,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: live
                  ? scheme.primary.withValues(alpha: 0.2)
                  : scheme.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.vertical(
                top: joinsAbove ? Radius.zero : cap,
                bottom: joinsBelow ? Radius.zero : cap,
              ),
            ),
            child: labelled
                // The pill is as wide as its column and a week tall, so a
                // count too large for it is drawn smaller.
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.local_fire_department,
                          size: 13,
                          color: foreground,
                        ),
                        Text(
                          '$weeksSoFar',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  )
                : Center(
                    child: Container(
                      width: _markSize,
                      height: _markSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: foreground,
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    // The week in progress, with a streak riding on it: still to be earned.
    final atRisk = week == thisWeek && weeksRead.contains(week - 1);

    return Semantics(
      label: atRisk
          ? 'Read this week to keep the streak'
          : week > thisWeek
          ? null
          : 'No reading this week',
      child: Center(
        child: Container(
          width: _markSize,
          height: _markSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: atRisk
                  ? scheme.primary
                  : scheme.onSurface.withValues(alpha: 0.25),
              width: atRisk ? 2 : 1.5,
            ),
          ),
        ),
      ),
    );
  }

  /// Days in a row as one: "1 to 5, 8".
  static String _runs(List<int> days) {
    final runs = <(int, int)>[];
    for (final d in days) {
      if (runs.isNotEmpty && runs.last.$2 == d - 1) {
        runs.last = (runs.last.$1, d);
      } else {
        runs.add((d, d));
      }
    }
    return [
      for (final (from, to) in runs) from == to ? '$from' : '$from to $to',
    ].join(', ');
  }

  Widget _day(ThemeData theme, int day, Set<int> readDays, double mark) {
    final scheme = theme.colorScheme;
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);
    if (day < 1 || day > daysInMonth) return const SizedBox.shrink();

    final now = DateTime.now();
    final isThisMonth = now.year == month.year && now.month == month.month;
    final isToday = isThisMonth && day == now.day;
    final isFuture = isThisMonth && day > now.day;
    final isRead = readDays.contains(day);

    final Color color;
    if (isRead || isToday) {
      color = scheme.accentText;
    } else if (isFuture) {
      color = scheme.onSurface.withValues(alpha: 0.3);
    } else {
      color = scheme.onSurfaceVariant;
    }

    return Center(
      child: Container(
        width: mark,
        height: mark,
        alignment: Alignment.center,
        decoration: isToday
            ? BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: scheme.primary, width: 2),
              )
            : null,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$day',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: color,
              fontWeight: isRead || isToday ? FontWeight.w700 : FontWeight.w400,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// The weekday letters over [SessionsCalendar], and a flame heading its
/// streak column.
class SessionsCalendarWeekdays extends StatelessWidget {
  const SessionsCalendarWeekdays({super.key});

  static const _letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              for (final d in _letters)
                Expanded(
                  child: Center(child: Text(d, style: style)),
                ),
            ],
          ),
        ),
        const SizedBox(width: SessionsCalendar._trackGap),
        SizedBox(
          width: SessionsCalendar._trackWidth,
          child: Tooltip(
            message: 'Weekly streak',
            child: Icon(
              Icons.local_fire_department,
              size: 14,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Every month from [firstMonth] to [lastMonth] as a [SessionsCalendar], side
/// by side. A swipe carries the month along under the finger and settles on
/// the one before or after, and the height eases between months of different
/// week counts on the way. Being a page view, its sideways drag and the page's
/// vertical scroll take turns properly: whichever way the finger moves first
/// wins, so a slightly slanted scroll never flips the month.
///
/// [month] changed from outside — the arrows, the month picker — slides there
/// too; [onMonthChanged] reports the month a swipe lands on.
class SessionsCalendarPager extends StatefulWidget {
  final DateTime month;
  final DateTime firstMonth;
  final DateTime lastMonth;
  final List<Map<String, dynamic>> sessions;
  final ValueChanged<DateTime> onMonthChanged;

  /// Around each month, inside the sliding page, so a month slides out to
  /// the edge of what holds it.
  final EdgeInsets padding;

  const SessionsCalendarPager({
    super.key,
    required this.month,
    required this.firstMonth,
    required this.lastMonth,
    required this.sessions,
    required this.onMonthChanged,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<SessionsCalendarPager> createState() => _SessionsCalendarPagerState();
}

class _SessionsCalendarPagerState extends State<SessionsCalendarPager> {
  late final PageController _controller = PageController(
    initialPage: _indexOf(widget.month),
  );

  // Pages run newest first — so a month keeps its page when sessions further
  // back come or go — in a reversed view, which puts older months on the left.
  int _indexOf(DateTime month) =>
      (widget.lastMonth.year - month.year) * 12 +
      widget.lastMonth.month -
      month.month;

  DateTime _monthAt(int index) =>
      DateTime(widget.lastMonth.year, widget.lastMonth.month - index);

  int get _count => _indexOf(widget.firstMonth) + 1;

  @override
  void didUpdateWidget(covariant SessionsCalendarPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newLast = widget.lastMonth != oldWidget.lastMonth;
    if (widget.month != oldWidget.month || newLast) {
      // After the frame: moving the page mid-build would report a page
      // change, and so set the parent's state, while it is building.
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow(newLast));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Brings the page round to [SessionsCalendarPager.month]: a slide to a
  /// month nearby, a jump further, with reduced motion, or when the pages
  /// themselves shifted.
  void _follow(bool jump) {
    if (!mounted || !_controller.hasClients) return;
    final page = _controller.page;
    if (page == null) return;
    final target = _indexOf(widget.month).clamp(0, _count - 1);
    if (target == page.round()) return;
    if (jump || (target - page).abs() > 2 || reduceMotionOf(context)) {
      _controller.jumpToPage(target);
    } else {
      _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final row = SessionsCalendar.rowHeightFor(
          constraints.maxWidth - widget.padding.horizontal,
        );
        double heightAt(int index) =>
            SessionsCalendar.weeksIn(_monthAt(index.clamp(0, _count - 1))) *
                row +
            widget.padding.vertical;

        return AnimatedBuilder(
          animation: _controller,
          builder: (context, pages) {
            final page =
                (_controller.hasClients ? _controller.page : null) ??
                _indexOf(widget.month).toDouble();
            final below = page.floor();
            return SizedBox(
              height: lerpDouble(
                heightAt(below),
                heightAt(below + 1),
                page - below,
              ),
              child: pages,
            );
          },
          child: PageView.builder(
            controller: _controller,
            reverse: true,
            itemCount: _count,
            onPageChanged: (index) => widget.onMonthChanged(_monthAt(index)),
            // A month taller than the height mid-swipe runs on under the
            // clip, rather than squeezing.
            itemBuilder: (context, index) => OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: 0,
              maxHeight: double.infinity,
              child: Padding(
                padding: widget.padding,
                child: SessionsCalendar(
                  month: _monthAt(index),
                  sessions: widget.sessions,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
