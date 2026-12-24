import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/domain/chart_descriptions.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/widgets/chart_semantics.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// What the recap's daily chart is measured in. Readers don't all log the
/// same thing: a timer user's month can be empty in pages, and a page
/// counter's empty in minutes.
enum RecapMetric { time, pages, sessions }

/// How much was read each day: one bar a day, to scale with the biggest.
/// Shows whether the month was steady or came in bursts, which neither the
/// totals nor the calendar's covers can say.
///
/// Tapping a bar puts that day in the line above the chart, which then opens
/// the day itself.
class RecapDailyChart extends StatefulWidget {
  final MonthlyRecap recap;

  /// What the reader last picked. A month without any of it is drawn in what
  /// it does have, and the pick is kept for the next month.
  final RecapMetric metric;
  final ValueChanged<RecapMetric> onMetricChanged;

  /// Opens a day with reading on it.
  final ValueChanged<int>? onDayTap;

  const RecapDailyChart({
    super.key,
    required this.recap,
    required this.metric,
    required this.onMetricChanged,
    this.onDayTap,
  });

  @override
  State<RecapDailyChart> createState() => _RecapDailyChartState();
}

class _RecapDailyChartState extends State<RecapDailyChart> {
  static const double _chartHeight = 120;
  static const double _axisHeight = 20;

  /// A day read for two minutes still gets a bar that can be seen.
  static const double _minBarHeight = 3;

  /// Days read before an average means anything.
  static const int _minAverageDays = 3;

  /// The day tapped, or null while the line above sums up the month.
  int? _selectedDay;

  MonthlyRecap get _recap => widget.recap;

  List<RecapMetric> get _available => [
    if (_recap.minutes > 0) RecapMetric.time,
    if (_recap.pages > 0) RecapMetric.pages,
    if (_recap.sessions > 0) RecapMetric.sessions,
  ];

  Map<int, int> _byDay(RecapMetric metric) => switch (metric) {
    RecapMetric.time => _recap.minutesByDay,
    RecapMetric.pages => _recap.pagesByDay,
    RecapMetric.sessions => _recap.sessionsByDay,
  };

  static String _name(RecapMetric metric) => switch (metric) {
    RecapMetric.time => 'Time',
    RecapMetric.pages => 'Pages',
    RecapMetric.sessions => 'Sessions',
  };

  static String _amount(RecapMetric metric, int value) => switch (metric) {
    RecapMetric.time => MonthlyRecap.formatMinutes(value),
    RecapMetric.pages =>
      '${NumberFormat('#,###').format(value)} ${value == 1 ? 'page' : 'pages'}',
    RecapMetric.sessions => '$value ${value == 1 ? 'session' : 'sessions'}',
  };

  /// Sessions keep a decimal: most days have one or two, and rounded to
  /// either the average says nothing.
  static String _averageAmount(RecapMetric metric, double value) {
    if (metric != RecapMetric.sessions) return _amount(metric, value.round());
    final text = NumberFormat('0.#').format(value);
    return '$text ${text == '1' ? 'session' : 'sessions'}';
  }

  static String _spoken(RecapMetric metric, int value) =>
      metric == RecapMetric.time ? spokenMinutes(value) : _amount(metric, value);

  String _dayName(int day) =>
      DateFormat('EEE d').format(DateTime(_recap.year, _recap.month, day));

  void _onChartTap(double x, double width, int lastDay) {
    final days = _recap.daysInMonth;
    final day = (x / width * days).floor().clamp(0, days - 1) + 1;
    // A day still to come has nothing to say; the same day again goes back
    // to the month.
    setState(
      () => _selectedDay = day > lastDay || day == _selectedDay ? null : day,
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = _available;
    if (available.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final metric = available.contains(widget.metric)
        ? widget.metric
        : available.first;
    final byDay = _byDay(metric);

    var bestDay = 0;
    var peak = 0;
    var total = 0;
    var daysRead = 0;
    for (var day = 1; day <= _recap.daysInMonth; day++) {
      final value = byDay[day] ?? 0;
      if (value <= 0) continue;
      total += value;
      daysRead++;
      if (value > peak) {
        peak = value;
        bestDay = day;
      }
    }
    if (peak == 0) return const SizedBox.shrink();

    // Over the days read, not the whole month, so a bar above the line was a
    // good day by the reader's own standard.
    final average = daysRead < _minAverageDays ? null : total / daysRead;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (available.length > 1) _buildMetricTabs(theme, available, metric),
        _buildReadout(theme, metric, byDay, bestDay, peak, average),
        _buildChart(theme, metric, byDay, bestDay, peak, average),
      ],
    );
  }

  Widget _buildMetricTabs(
    ThemeData theme,
    List<RecapMetric> available,
    RecapMetric selected,
  ) {
    final cs = theme.colorScheme;
    return Row(
      children: [
        for (final metric in available)
          Semantics(
            button: true,
            selected: metric == selected,
            child: InkWell(
              onTap: () => widget.onMetricChanged(metric),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 11, 20, 11),
                child: Container(
                  padding: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        width: 2,
                        color: metric == selected
                            ? cs.primary
                            : Colors.transparent,
                      ),
                    ),
                  ),
                  child: Text(
                    _name(metric),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: metric == selected
                          ? cs.onSurface
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The month's average and best day, or the day tapped.
  Widget _buildReadout(
    ThemeData theme,
    RecapMetric metric,
    Map<int, int> byDay,
    int bestDay,
    int peak,
    double? average,
  ) {
    final cs = theme.colorScheme;
    final day = _selectedDay;

    final String text;
    if (day == null) {
      text = [
        if (average != null) 'Avg ${_averageAmount(metric, average)}',
        'Best ${_amount(metric, peak)}, ${_dayName(bestDay)}',
      ].join(' · ');
    } else {
      final value = byDay[day] ?? 0;
      final amount = value > 0
          ? _amount(metric, value)
          : (_recap.sessionsByDay[day] ?? 0) == 0
          ? 'No reading'
          : 'No ${_name(metric).toLowerCase()} logged';
      text = '${_dayName(day)} · $amount';
    }

    final open = widget.onDayTap;
    final canOpen =
        day != null &&
        open != null &&
        (_recap.calendar[day]?.books.isNotEmpty ?? false);

    return Semantics(
      container: true,
      button: canOpen,
      child: InkWell(
        onTap: canOpen ? () => open(day) : null,
        borderRadius: BorderRadius.circular(6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: kMinInteractiveDimension,
          ),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  text,
                  maxLines: linesOf(context),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: day == null ? cs.onSurfaceVariant : cs.onSurface,
                  ),
                ),
              ),
              if (canOpen)
                Icon(Icons.chevron_right, size: 18, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChart(
    ThemeData theme,
    RecapMetric metric,
    Map<int, int> byDay,
    int bestDay,
    int peak,
    double? average,
  ) {
    final cs = theme.colorScheme;
    final days = _recap.daysInMonth;
    final lastDay = _recap.isInProgress ? DateTime.now().day : days;
    final accentDay = _selectedDay ?? bestDay;

    Widget bar(int day) {
      final value = byDay[day] ?? 0;
      return AnimatedContainer(
        duration: motionDuration(context, const Duration(milliseconds: 250)),
        curve: Curves.easeOut,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        height: day > lastDay
            ? 0
            : value <= 0
            ? 1.5
            : math.max(_minBarHeight, value / peak * _chartHeight),
        decoration: BoxDecoration(
          color: value <= 0
              ? (day == _selectedDay ? cs.primary : cs.outlineVariant)
              : cs.primary.withValues(alpha: day == accentDay ? 1 : 0.4),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
        ),
      );
    }

    final spokenDay = DateFormat('EEEE, MMMM d');
    return ChartSemantics(
      // The best day and the average are in the line above.
      label: '${_name(metric)} by day.',
      steps: [
        for (var day = 1; day <= lastDay; day++)
          '${spokenDay.format(DateTime(_recap.year, _recap.month, day))}, '
              '${(byDay[day] ?? 0) > 0 ? _spoken(metric, byDay[day]!) : 'none'}',
      ],
      selected: _selectedDay == null ? null : _selectedDay! - 1,
      onStep: (i) => setState(() => _selectedDay = i + 1),
      child: LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The whole column of a day answers, not just its bar. Taps only: a
        // drag across the chart changes the month, as it does anywhere else.
        onTapUp: (details) =>
            _onChartTap(details.localPosition.dx, constraints.maxWidth, lastDay),
          child: Column(
            children: [
              SizedBox(
                height: _chartHeight,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var day = 1; day <= days; day++)
                            Expanded(child: bar(day)),
                        ],
                      ),
                    ),
                    if (average != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: average / peak * _chartHeight,
                        height: 1,
                        child: CustomPaint(
                          painter: _DashedLine(
                            cs.onSurface.withValues(alpha: 0.4),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              _buildAxis(theme, days),
            ],
          ),
      ),
      ),
    );
  }

  /// The date of each Sunday, where the app's weeks start. Wider than the
  /// column it names, so each number spills evenly to either side.
  Widget _buildAxis(ThemeData theme, int days) {
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    bool isSunday(int day) =>
        DateTime(_recap.year, _recap.month, day).weekday == DateTime.sunday;
    return SizedBox(
      height: _axisHeight,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Row(
          children: [
            for (var day = 1; day <= days; day++)
              Expanded(
                child: isSunday(day)
                    ? OverflowBox(
                        maxWidth: 40,
                        child: Text('$day', style: style, maxLines: 1),
                      )
                    : const SizedBox(),
              ),
          ],
        ),
      ),
    );
  }
}

/// The average, dashed so it reads as a note on the bars, not one of them.
class _DashedLine extends CustomPainter {
  final Color color;

  const _DashedLine(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(
        Offset(x, 0.5),
        Offset(math.min(x + 3, size.width), 0.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedLine old) => old.color != color;
}
