import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/goal.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/utils/reading_clock.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_calendar.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_daily_chart.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_day_sheet.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_goals.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_hero.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_highlights.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_month_button.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_numbers.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_section.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_share_cards.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_shelf.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_time_split.dart';
import 'package:read_stats/ui/widgets/month_picker_popup.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// A month of reading, on its own page: the month just gone by default, with
/// every earlier month still reachable.
///
/// Laid out like an issue of a magazine about the reader's month rather than
/// a dashboard: a cover (the month's books fanned over a blur of their art,
/// the month's name set large, one line on what kind of month it was), its
/// three big figures, then numbered chapters — goals, the books finished,
/// how much was read day by day, where the time went, the calendar,
/// how it was read — and at the foot, the issue before and the one after.
///
/// Distinct from the yearly recap on purpose: that one is an event told a
/// slide at a time; this is one page, read top to bottom, that a reader can
/// come back to and compare.
///
/// Reads the app-level book and session lists rather than the database, so the
/// cover paths have already been resolved and switching months costs nothing —
/// a recap is a pass over rows the app is already holding.
class MonthlyRecapPage extends StatefulWidget {
  final List<Map<String, dynamic>> books;
  final List<Map<String, dynamic>> sessions;

  /// Which month to open on. Defaults to the last completed month, since that
  /// is the one a recap is about; falls back to the current month on an install
  /// with no history behind it.
  final DateTime? initialMonth;

  /// Opens a book's page from its cover. Null where the opener has no book
  /// page to offer, and then covers simply don't respond.
  final ValueChanged<int>? onBookTap;

  const MonthlyRecapPage({
    super.key,
    required this.books,
    required this.sessions,
    this.initialMonth,
    this.onBookTap,
  });

  @override
  State<MonthlyRecapPage> createState() => _MonthlyRecapPageState();
}

class _MonthlyRecapPageState extends State<MonthlyRecapPage> {
  /// Anchors the month picker on the cover's month name. Replaced with each
  /// month: the outgoing month's cover is still on screen while the new one
  /// slides in, and two widgets can't hold the same GlobalKey.
  GlobalKey _monthLabelKey = GlobalKey();

  /// Which way the last month change went, so the outgoing month leaves the
  /// side the incoming one came from. +1 is forward in time.
  int _monthStepDirection = 1;

  late List<DateTime> _months;
  late DateTime _selected;
  late MonthlyRecap _recap;

  /// The months either side, for the buttons at the foot; null past either
  /// end of the range.
  MonthlyRecap? _older;
  MonthlyRecap? _newer;

  /// Minutes in every month, for calling a month the biggest yet.
  late Map<int, int> _minutesByMonth;

  /// Every goal with its target history, loaded once; [_recapGoals] is how
  /// they came out for the month on show.
  List<(Goal, List<GoalTargetChange>)> _goals = const [];
  List<RecapGoal> _recapGoals = const [];

  /// Whether the page has scrolled past the cover, so the app bar takes a
  /// background and the month's name.
  bool _scrolled = false;

  /// What the daily chart is drawn in. Held here so the choice carries from
  /// one month to the next.
  RecapMetric _chartMetric = RecapMetric.time;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('monthly_recap');
    AnalyticsService.instance.recapOpened();
    _months = MonthlyRecap.availableMonths(
      books: widget.books,
      sessions: widget.sessions,
    );
    _minutesByMonth = MonthlyRecap.minutesByMonth(widget.sessions);
    _selected = _resolveInitialMonth();
    _recap = _computeFor(_selected);
    _computeNeighbours();
    RecapStore.instance.markSeen(_selected.year, _selected.month);
    _loadGoals();
  }

  Future<void> _loadGoals() async {
    final repo = GoalRepository();
    final goals = await repo.getGoals();
    final withTargets = [
      for (final goal in goals) (goal, await repo.getTargetChanges(goal)),
    ];
    if (!mounted) return;
    setState(() {
      _goals = withTargets;
      _recapGoals = _goalsFor(_selected);
    });
  }

  List<RecapGoal> _goalsFor(DateTime month) => MonthlyRecap.goalsFor(
    year: month.year,
    month: month.month,
    books: widget.books,
    sessions: widget.sessions,
    goals: _goals,
  );

  /// The requested month when it exists, else the newest completed month, else
  /// whatever the picker's first entry is (the current month).
  DateTime _resolveInitialMonth() {
    bool sameMonth(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month;

    final requested = widget.initialMonth;
    if (requested != null) {
      for (final month in _months) {
        if (sameMonth(month, requested)) return month;
      }
    }
    final now = DateTime.now();
    for (final month in _months) {
      if (!sameMonth(month, now)) return month;
    }
    return _months.first;
  }

  MonthlyRecap _computeFor(DateTime month) => MonthlyRecap.forMonth(
    books: widget.books,
    sessions: widget.sessions,
    year: month.year,
    month: month.month,
  );

  void _computeNeighbours() {
    _older = _canGoOlder
        ? _computeFor(DateTime(_selected.year, _selected.month - 1))
        : null;
    _newer = _canGoNewer
        ? _computeFor(DateTime(_selected.year, _selected.month + 1))
        : null;
  }

  void _select(DateTime month) {
    if (month == _selected) return;
    setState(() {
      // Set here rather than in the callers, so the swipe, the picker and the
      // buttons all slide the way the reader would expect from what they did.
      _monthStepDirection = month.isAfter(_selected) ? 1 : -1;
      _selected = month;
      _monthLabelKey = GlobalKey();
      _recap = _computeFor(month);
      _computeNeighbours();
      _recapGoals = _goalsFor(month);
      // The new month opens at its cover.
      _scrolled = false;
    });
    RecapStore.instance.markSeen(month.year, month.month);
  }

  void _share() => openRecapShare(
    context,
    recap: _recap,
    // How many days are left is for the reader, not who they send it to.
    overline: _recap.isInProgress ? 'Monthly recap · So far' : _overline,
    headline: _headlineFor(shared: true),
  );

  // ── navigation ─────────────────────────────────────────────────────────────

  /// The oldest month worth offering, and the newest. Any month between them
  /// can be looked at, including ones with nothing in them — those get the
  /// empty state, which is an answer in itself.
  DateTime get _firstMonth => _months.last;

  DateTime get _currentMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  bool get _canGoOlder => _selected.isAfter(_firstMonth);

  bool get _canGoNewer => _selected.isBefore(_currentMonth);

  /// Steps by the calendar rather than by the months that happen to have
  /// reading in them: the picker can land on any month in range, so stepping
  /// has to walk the same ground or it would strand a reader who jumped to an
  /// empty one.
  void _stepMonth(int delta) {
    final next = DateTime(_selected.year, _selected.month + delta);
    if (next.isBefore(_firstMonth) || next.isAfter(_currentMonth)) return;
    _select(next);
  }

  /// The year-and-grid chooser Sessions hangs off its own month label, here
  /// hung off the month's name on the cover.
  Future<void> _pickMonth() async {
    final picked = await showMonthPickerPopup(
      context: context,
      anchorKey: _monthLabelKey,
      selected: _selected,
      firstMonth: _firstMonth,
      lastMonth: _currentMonth,
    );
    if (picked != null && mounted) _select(picked);
  }

  /// Swiped the way Sessions's calendar is: left for the month after, right
  /// for the one before.
  void _onSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -200 && _canGoNewer) {
      _stepMonth(1);
    } else if (velocity > 200 && _canGoOlder) {
      _stepMonth(-1);
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final scrolled = notification.metrics.pixels > 240;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  // ── page ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    return Scaffold(
      // The cover runs up under the bar and the status bar; the bar only
      // takes a background once the cover has scrolled away.
      extendBodyBehindAppBar: true,
      appBar: GutteredAppBar(
        child: AppBar(
        backgroundColor: _scrolled
            ? theme.colorScheme.surfaceContainer
            : Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        title: AnimatedOpacity(
          opacity: _scrolled ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Text(_recap.monthLabel),
        ),
        actions: [
          IconButton(
            // The same mark the book detail sheet shares from, so the action
            // looks like one action wherever it is offered.
            icon: const Icon(FluentIcons.share_16_filled),
            tooltip: 'Share',
            // A month with nothing in it has no card worth making.
            onPressed: _recap.isEmpty ? null : _share,
          ),
        ],
        ),
      ),
      // The whole month is swipeable, empty state included.
      body: GestureDetector(
        // The arrows beside the month's name do the same.
        excludeFromSemantics: true,
        onHorizontalDragEnd: _onSwipe,
        behavior: HitTestBehavior.opaque,
        // Clipped because the two months are side by side while they cross.
        child: ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (child, animation) {
              if (reduceMotionOf(context)) {
                return FadeTransition(opacity: animation, child: child);
              }
              final incoming =
                  (child.key as ValueKey<DateTime>).value == _selected;
              // The month arriving comes from the side it was reached from;
              // the one leaving goes out the opposite side.
              final begin = Offset(
                incoming
                    ? _monthStepDirection.toDouble()
                    : -_monthStepDirection.toDouble(),
                0,
              );
              return SlideTransition(
                position: Tween<Offset>(begin: begin, end: Offset.zero).animate(
                  CurvedAnimation(parent: animation, curve: Curves.easeInOut),
                ),
                child: child,
              );
            },
            layoutBuilder: (currentChild, previousChildren) =>
                Stack(children: [...previousChildren, ?currentChild]),
            child: KeyedSubtree(
              key: ValueKey(_selected),
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: _buildIssue(theme),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIssue(ThemeData theme) {
    final recap = _recap;
    final media = MediaQuery.of(context);
    // A tablet keeps the issue to the page's column under a cover that
    // spans the screen; the margins still scroll it.
    final gutter = PageFrame.gutter(context);

    final sections = <(String, String?, Widget, EdgeInsets?)>[
      if (_recapGoals.isNotEmpty)
        ('Goals', null, RecapGoalsList(recap: recap, goals: _recapGoals), null),
      if (recap.booksFinished.isNotEmpty)
        (
          'Finished',
          '${recap.booksFinishedCount}',
          RecapShelf(recap: recap, onBookTap: widget.onBookTap),
          null,
        ),
      if (recap.sessions > 0)
        (
          'Day by day',
          null,
          RecapDailyChart(
            recap: recap,
            metric: _chartMetric,
            onMetricChanged: (metric) => setState(() => _chartMetric = metric),
            onDayTap: _openDay,
          ),
          null,
        ),
      if (recap.timeByBook.isNotEmpty)
        (
          'Where the time went',
          null,
          RecapTimeSplit(recap: recap, onBookTap: widget.onBookTap),
          null,
        ),
      if (!recap.isEmpty)
        (
          'Calendar',
          '${recap.activeDays} of ${recap.daysInMonth}',
          RecapCalendar(
            recap: recap,
            textColor: theme.colorScheme.onSurface,
            mutedColor: theme.colorScheme.onSurfaceVariant,
            background: theme.scaffoldBackgroundColor,
            accentColor: theme.colorScheme.primary,
            onDayTap: _openDay,
            // What's left under the app bar, less the section's heading and
            // a little air.
            maxHeight:
                media.size.height -
                media.padding.vertical -
                kToolbarHeight -
                56,
          ),
          const EdgeInsets.symmetric(horizontal: 12),
        ),
      if (_highlights.isNotEmpty)
        ('How you read', null, RecapHighlights(items: _highlights), null),
    ];

    return ListView(
      padding: EdgeInsets.only(bottom: media.padding.bottom + 32),
      children: [
        RecapHero(
          recap: recap,
          overline: _overline,
          headline: _headline,
          covers: recap.coverBooks,
          backdropPath: recap.leadCover,
          topInset: media.padding.top,
          gutter: gutter,
          monthKey: _monthLabelKey,
          onMonthTap: _pickMonth,
          onOlder: _canGoOlder ? () => _stepMonth(-1) : null,
          onNewer: _canGoNewer ? () => _stepMonth(1) : null,
        ),
        for (final child in [
          if (recap.isEmpty)
          _buildEmptyNote(theme)
        else ...[
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: RecapNumbers(recap: recap),
          ),
          for (var i = 0; i < sections.length; i++) ...[
            const SizedBox(height: 40),
            RecapSection(
              number: i + 1,
              title: sections[i].$1,
              trailing: sections[i].$2,
              contentPadding:
                  sections[i].$4 ?? const EdgeInsets.symmetric(horizontal: 20),
              child: sections[i].$3,
            ),
          ],
        ],
        const SizedBox(height: 40),
        _buildFooter(theme),
        ])
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: child,
          ),
      ],
    );
  }

  void _openDay(int day) => showRecapDaySheet(
    context: context,
    recap: _recap,
    day: day,
    onBookTap: widget.onBookTap,
  );

  // ── cover ──────────────────────────────────────────────────────────────────

  /// The month's issue number since the first month with any reading in it,
  /// or, for the month still going, how much of it is left.
  String get _overline {
    final recap = _recap;
    if (recap.isInProgress) {
      final left = recap.daysInMonth - DateTime.now().day;
      return left == 0
          ? 'IN PROGRESS · LAST DAY'
          : 'IN PROGRESS · $left ${left == 1 ? 'DAY' : 'DAYS'} LEFT';
    }
    final first = _firstMonth;
    final issue =
        (_selected.year - first.year) * 12 + _selected.month - first.month + 1;
    return 'MONTHLY RECAP · ISSUE $issue';
  }

  /// Bigger than every other month on record — with at least two others to
  /// beat, or a reader's second month would be "the biggest yet" by default.
  bool get _isBiggestMonth {
    if (_recap.minutes == 0) return false;
    final others = [
      for (final MapEntry(:key, :value) in _minutesByMonth.entries)
        if (key != _recap.key && value > 0) value,
    ];
    return others.length >= 2 && others.every((m) => _recap.minutes > m);
  }

  String get _headline => _headlineFor(shared: false);

  /// The one thing the month is remembered for, most remarkable first: said
  /// to the reader, or on a [shared] image, by them.
  String _headlineFor({required bool shared}) {
    final r = _recap;
    final your = shared ? 'my' : 'your';
    if (r.isEmpty) {
      return r.isInProgress ? 'Nothing logged yet' : 'A quiet month';
    }
    if (_isBiggestMonth) {
      return r.isInProgress
          ? 'Already $your biggest month yet'
          : '${shared ? 'My' : 'Your'} biggest reading month yet';
    }
    final daysSoFar = r.isInProgress ? DateTime.now().day : r.daysInMonth;
    if (r.activeDays == daysSoFar && daysSoFar >= 7) {
      return r.isInProgress ? 'Every day so far' : 'Not a single day missed';
    }
    final finished = r.booksFinishedCount;
    if (finished == 1) {
      final title = r.booksFinished.first.title;
      return shared ? 'Finished $title' : 'You finished $title';
    }
    // The image has the count among its figures.
    if (finished > 1 && !shared) return '$finished books finished';
    return 'Read on ${r.activeDays} of $daysSoFar days';
  }

  // ── chapters ───────────────────────────────────────────────────────────────

  /// The smaller facts. Only the ones with something to say are listed — a
  /// month with no timed session has no longest session.
  List<RecapHighlight> get _highlights {
    final r = _recap;
    final weekday = r.favoriteWeekday;
    final daypart = r.favoriteDaypart;
    final longestDay = r.longestSessionDay;
    final pace = r.pagesPerHour;
    final dayFormat = DateFormat('EEE d');
    return [
      if (r.longestDayStreak > 1)
        RecapHighlight('Longest streak', '${r.longestDayStreak} days'),
      if (longestDay != null)
        RecapHighlight(
          'Longest session, ${dayFormat.format(longestDay)}',
          MonthlyRecap.formatMinutes(r.longestSessionMinutes),
          onTap: () => _openDay(longestDay.day),
        ),
      // An average of one is just the longest session again.
      if (r.avgSessionMinutes > 0 &&
          r.avgSessionMinutes < r.longestSessionMinutes)
        RecapHighlight(
          'Average session',
          MonthlyRecap.formatMinutes(r.avgSessionMinutes),
        ),
      if (pace != null && pace > 0)
        RecapHighlight('Reading pace', '$pace pages an hour'),
      if (weekday != null)
        RecapHighlight('Favorite day', '${kWeekdayFull[weekday]}s'),
      if (daypart != null)
        RecapHighlight('Favorite time', '${kDaypartLabels[daypart]}s'),
    ];
  }

  Widget _buildEmptyNote(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
      child: Text(
        _recap.isInProgress
            ? 'Log a session and this month starts filling in.'
            : 'No reading was logged this month.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  /// Share, then the way on to the months either side.
  Widget _buildFooter(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_recap.isEmpty) ...[
            FilledButton.tonalIcon(
              onPressed: _share,
              icon: const Icon(FluentIcons.share_16_filled, size: 18),
              label: Text('Share ${_recap.monthNameOnly}'),
              style: FilledButton.styleFrom(
backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                minimumSize: const Size.fromHeight(48),
              ),
            ),
            const SizedBox(height: 24),
          ],
          // Each keeps its own side, so a month at either end of the range
          // leaves the other half empty rather than moving the button.
          Row(
            children: [
              Expanded(child: _buildMonthButton(_older, -1)),
              const SizedBox(width: 12),
              Expanded(child: _buildMonthButton(_newer, 1)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMonthButton(MonthlyRecap? month, int delta) {
    if (month == null) return const SizedBox();
    return RecapMonthButton(
      recap: month,
      older: delta < 0,
      showYear: month.year != _selected.year,
      onTap: () => _stepMonth(delta),
    );
  }
}
