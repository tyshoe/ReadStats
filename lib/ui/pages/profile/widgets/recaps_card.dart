import 'package:flutter/material.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/domain/recap_teaser.dart';
import 'package:read_stats/domain/year_wrapped.dart';
import 'package:read_stats/ui/pages/profile/widgets/recap_entry_card.dart';
import 'package:read_stats/ui/pages/statistics/monthly_recap_page.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_page.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_style.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// The way into the recaps on Profile: the newest yearly one beside last
/// month's. Earlier years are under Past years; earlier months are in the
/// monthly recap itself.
///
/// Both wear the app's accent, like the rest of Profile, and a New pill until
/// opened, with a tint to the card. The yearly one is the year's big event, so
/// all through December, opened or not, it has its own colors, the first
/// slide's; from January it is a card like the month's.
///
/// They are looks back at a finished stretch, so they sit with the medals and
/// top books rather than on Stats, where a year filter runs the page.
class RecapsCard extends StatefulWidget {
  final List<Map<String, dynamic>> books;
  final List<Map<String, dynamic>> sessions;
  final Color accent;

  /// Opens a book's page from its cover in the monthly recap.
  final ValueChanged<int> onBookTap;

  const RecapsCard({
    super.key,
    required this.books,
    required this.sessions,
    required this.accent,
    required this.onBookTap,
  });

  @override
  State<RecapsCard> createState() => _RecapsCardState();
}

class _RecapsCardState extends State<RecapsCard> {
  // Worked out once per pair of lists: each is a pass over every session, and
  // Profile rebuilds as it scrolls.
  late MonthlyRecap _lastMonth;
  YearWrapped? _lastYear;

  /// Years with a recap to open, newest first: the current year from December
  /// 1st, every earlier year with reading in it always.
  late List<int> _years;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void didUpdateWidget(RecapsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.books, widget.books) ||
        !identical(oldWidget.sessions, widget.sessions)) {
      _compute();
    }
  }

  void _compute() {
    final month = MonthlyRecap.previousMonthOf(DateTime.now());
    _lastMonth = MonthlyRecap.forMonth(
      books: widget.books,
      sessions: widget.sessions,
      year: month.year,
      month: month.month,
    );
    _years = YearWrapped.availableYears(
      books: widget.books,
      sessions: widget.sessions,
    );
    _lastYear = _years.isEmpty
        ? null
        : YearWrapped.forYear(
            books: widget.books,
            sessions: widget.sessions,
            year: _years.first,
          );
  }

  void _openMonth() {
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => MonthlyRecapPage(
          books: widget.books,
          sessions: widget.sessions,
          onBookTap: widget.onBookTap,
        ),
      ),
    );
  }

  void _openYear(int year) {
    Navigator.of(context).push(
      WrappedPage.route(
        books: widget.books,
        sessions: widget.sessions,
        year: year,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final year = _lastYear;
    // The year leads in December and January, around its end; the rest of the
    // time last month is the fresher of the two.
    final month = DateTime.now().month;
    final yearLeads = month == 12 || month == 1;

    return Padding(
      // First under the header, which has its own room below.
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            // As tall with one year as with the link to the others.
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            child: Row(
              children: [
                Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    'Recaps',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Spacer(),
                if (_years.length > 1)
                  TapArea(
                    alignment: Alignment.centerRight,
                    child: _pastYears(theme),
                  ),
              ],
            ),
          ),
          if (year == null)
            _monthCard(theme, compact: false)
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (yearLeads) ...[
                    Expanded(child: _yearCard(theme, year)),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: _monthCard(theme, compact: true)),
                  if (!yearLeads) ...[
                    const SizedBox(width: 8),
                    Expanded(child: _yearCard(theme, year)),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _pastYears(ThemeData theme) => PopupMenuButton<int>(
    tooltip: 'Past years',
    position: PopupMenuPosition.under,
    onSelected: _openYear,
    itemBuilder: (_) => [
      for (final year in _years.skip(1))
        PopupMenuItem(value: year, child: Text('$year recap')),
    ],
    child: Semantics(
      // A popup menu around its own label says no role.
      button: true,
      child: Text(
        'Past years',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.accentText,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  /// Always there, so a quiet month doesn't cut off the ones before it.
  Widget _monthCard(ThemeData theme, {required bool compact}) {
    final recap = _lastMonth;
    final hasHistory = widget.sessions.isNotEmpty || widget.books.isNotEmpty;
    return ValueListenableBuilder<int>(
      valueListenable: RecapStore.instance.lastSeenMonth,
      builder: (context, lastSeen, _) {
        final unseen = !recap.isEmpty && recap.key > lastSeen;
        final tint = widget.accent.withValues(alpha: 0.16);
        return RecapEntryCard(
          compact: compact,
          onTap: _openMonth,
          icon: Icons.calendar_month,
          title: recap.isEmpty
              ? 'Monthly recap'
              : '${recap.monthNameOnly} recap',
          subtitle: !recap.isEmpty
              ? recapTeaser(
                  books: recap.booksFinishedCount,
                  minutes: recap.minutes,
                  pages: recap.pages,
                  sessions: recap.sessions,
                )
              : hasHistory
              ? 'No reading in ${recap.monthNameOnly}'
              : 'Your reading, month by month',
          unseen: unseen,
          accent: widget.accent,
          iconBackground: tint,
          titleColor: theme.colorScheme.onSurface,
          mutedColor: theme.colorScheme.onSurfaceVariant,
          gradient: unseen ? LinearGradient(colors: [tint, tint]) : null,
        );
      },
    );
  }

  /// In the yearly recap's own colors all December; otherwise a card like the
  /// month's.
  Widget _yearCard(ThemeData theme, YearWrapped year) {
    const palette = WrappedPalette.intro;
    final store = RecapStore.instance;
    final now = DateTime.now();
    // The current year only has a recap in December.
    final event = year.year == now.year;
    final teaser = recapTeaser(
      books: year.booksFinished,
      minutes: year.minutes,
      pages: year.displayPages,
      sessions: year.sessions,
    );
    return ListenableBuilder(
      listenable: Listenable.merge([
        store.lastSeenWrappedYear,
        store.lastSeenFinishedYear,
      ]),
      builder: (context, _) {
        final unseen = store.isYearNew(year.year, now);
        final tint = widget.accent.withValues(alpha: 0.16);
        return RecapEntryCard(
          compact: true,
          onTap: () => _openYear(year.year),
          icon: Icons.history,
          title: '${year.year} recap',
          subtitle: event ? '$teaser so far' : teaser,
          unseen: unseen,
          accent: event ? palette.accent : widget.accent,
          iconBackground: event ? Colors.white.withValues(alpha: 0.16) : tint,
          titleColor: event ? Colors.white : theme.colorScheme.onSurface,
          mutedColor: event
              ? Colors.white.withValues(alpha: 0.8)
              : theme.colorScheme.onSurfaceVariant,
          pillTextColor: event ? Colors.black : null,
          gradient: event
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette.gradient,
                )
              : unseen
              ? LinearGradient(colors: [tint, tint])
              : null,
        );
      },
    );
  }
}
