import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/domain/time_left.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/pages/book/widgets/time_left_sheet.dart';
import 'package:read_stats/ui/pages/sessions/widgets/spoken_elapsed.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/progress_on_return.dart';

/// One card for the read itself: progress while reading (or when it was
/// read, once done), then every number that has a value, three to a row.
/// While reading, the time left opens [showTimeLeftSheet] to explain itself.
/// While this book is being timed, a row above the progress says so and
/// opens the timer. Check [isEmpty] before showing it.
class BookReadingCard extends StatelessWidget {
  final Map<String, dynamic> book;
  final Map<String, dynamic> stats;

  /// The book's sessions rows, for the time-left estimate.
  final List<Map<String, dynamic>> sessions;

  /// The page the last session ended on, or 0.
  final int currentPage;
  final DateFormat dateFormat;

  /// Opens the session timer, given only while this book's session is
  /// running or paused: the card then leads with that session.
  final VoidCallback? onOpenSession;

  const BookReadingCard({
    super.key,
    required this.book,
    required this.stats,
    required this.sessions,
    required this.currentPage,
    required this.dateFormat,
    this.onOpenSession,
  });

  bool get _isAudio => book['book_type_id'] == BookType.audiobook;
  bool get _reading => book['shelf_id'] == Shelf.currentlyReading;
  int get _total => _isAudio
      ? (book['duration_minutes'] as int?) ?? 0
      : (book['page_count'] as int?) ?? 0;

  /// Nothing to say: no sessions, and no progress or dates to show.
  bool get isEmpty {
    final hasTop = _reading
        ? _total > 0
        : DetailFormat.parse(book['date_started']) != null ||
              DetailFormat.parse(book['date_finished']) != null;
    return onOpenSession == null && !hasTop && _statCells().isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );

    final top = _reading ? _progress(context, theme) : _dates(theme);
    final cells = _statCells();
    final onOpen = onOpenSession;

    return DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onOpen != null) ...[
            _SessionUnderway(onTap: onOpen),
            if (top != null || cells.isNotEmpty) const SizedBox(height: 14),
          ],
          // Keyed, so the row above coming and going (a session saved as
          // the progress moves) doesn't rebuild it and lose the fill.
          if (top != null) KeyedSubtree(key: const ValueKey('top'), child: top),
          if (top != null && cells.isNotEmpty)
            Divider(
              height: 24,
              color: cs.outlineVariant.withValues(alpha: 0.5),
            ),
          for (var r = 0; r < cells.length; r += 3) ...[
            if (r > 0) const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = r; i < r + 3; i++)
                  Expanded(
                    child: i < cells.length
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cells[i].$1,
                                maxLines: linesOf(context),
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(cells[i].$2, style: muted),
                            ],
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Big percentage, the bar, and where they are in it. With an estimate,
  /// the whole block opens the sheet that explains it.
  Widget? _progress(BuildContext context, ThemeData theme) {
    final cs = theme.colorScheme;
    final total = _total;
    if (total <= 0) return null;
    final done = _isAudio
        ? (stats['total_time'] as num?)?.toInt() ?? 0
        : (stats['total_pages'] as num?)?.toInt() ?? 0;
    final fraction = (done / total).clamp(0.0, 1.0);

    final estimate = TimeLeftEstimate.of(book, sessions);

    final where = _isAudio
        ? '${DetailFormat.time(done)} of ${DetailFormat.time(total)}'
        : currentPage > 0
        ? 'Page ${DetailFormat.number(currentPage)} of ${DetailFormat.number(total)}'
        : '${DetailFormat.number(done)} of ${DetailFormat.number(total)} pages';
    final start = DetailFormat.parse(book['date_started']);
    final since = start == null
        ? null
        : 'Day ${DetailFormat.daysBetween(start, DateTime.now()) + 1} · since ${DateFormat.MMMd().format(start)}';
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );

    final block = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            // The figure counts up with the bar after a session.
            ProgressOnReturn(
              value: fraction,
              builder: (context, v) => Text(
                '${(v * 100).round()}%',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.accentText,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                where,
                maxLines: linesOf(context),
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            if (estimate != null) ...[
              Text(
                '${DetailFormat.time(estimate.minutesLeft)} left',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.info, size: 16, color: cs.onSurfaceVariant),
            ],
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: ProgressOnReturn(
            value: fraction,
            builder: (context, v) => ExcludeSemantics(
              child: LinearProgressIndicator(
                value: v,
                minHeight: 8,
                backgroundColor: cs.surfaceContainerHighest,
              ),
            ),
          ),
        ),
        if (since != null) ...[
          const SizedBox(height: 6),
          Text(since, style: muted),
        ],
      ],
    );
    // Wrapped either way, so a first estimate arriving doesn't change the
    // tree around the bar and reset its fill.
    return Semantics(
      container: true,
      button: estimate != null,
      hint: estimate != null ? 'Shows how the time left is worked out' : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: estimate == null
            ? null
            : () => showTimeLeftSheet(context, estimate),
        child: block,
      ),
    );
  }

  /// "Oct 27 – Nov 5, 2026" with "10 days" at the end.
  Widget? _dates(ThemeData theme) {
    final cs = theme.colorScheme;
    final start = DetailFormat.parse(book['date_started']);
    final finish = DetailFormat.parse(book['date_finished']);
    final f = dateFormat;
    final String text;
    String? span;
    if (start != null && finish != null) {
      text = '${f.format(start)} – ${f.format(finish)}';
      final d = DetailFormat.daysTaken(start, finish);
      span = '$d ${d == 1 ? 'day' : 'days'}';
    } else if (start != null) {
      text = 'Started ${f.format(start)}';
    } else if (finish != null) {
      text = 'Finished ${f.format(finish)}';
    } else {
      return null;
    }
    return Row(
      children: [
        Icon(Icons.event, size: 18, color: cs.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (span != null)
          Text(
            span,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
      ],
    );
  }

  /// Every reading number that has a value.
  List<(String, String)> _statCells() {
    final sessions = (stats['session_count'] as int?) ?? 0;
    if (sessions == 0) return const [];
    final minutes = (stats['total_time'] as num?)?.toInt() ?? 0;
    final pages = (stats['total_pages'] as num?)?.toInt() ?? 0;
    final ppm = (stats['pages_per_minute'] as num?)?.toDouble() ?? 0;
    final wpm = (stats['words_per_minute'] as num?)?.toDouble() ?? 0;
    return [
      if (minutes > 0)
        (DetailFormat.time(minutes), _isAudio ? 'listened' : 'read time'),
      ('$sessions', sessions == 1 ? 'session' : 'sessions'),
      if (minutes > 0)
        (DetailFormat.time((minutes / sessions).round()), 'avg session'),
      // Progress already says how many pages while reading.
      if (!_isAudio && pages > 0 && !_reading)
        (DetailFormat.number(pages), 'pages read'),
      if (!_isAudio && ppm > 0) ('${(ppm * 60).round()}', 'pages/hr'),
      if (wpm > 0) ('${wpm.round()}', 'words/min'),
    ];
  }
}

/// The session being timed for this book, live: running or paused, and for
/// how long. Tapping it opens the timer, where it's paused, resumed or saved.
class _SessionUnderway extends StatelessWidget {
  final VoidCallback onTap;

  const _SessionUnderway({required this.onTap});

  static String _clock(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final timer = ReadingTimerService.instance;
    return Material(
      color: cs.primary.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        container: true,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            // Rebuilds on the timer's tick alone, not the whole card.
            child: ListenableBuilder(
              listenable: timer,
              builder: (context, _) {
                final paused = timer.state == TimerState.paused;
                return Row(
                  children: [
                    Icon(
                      paused ? Icons.pause_circle : Icons.timer,
                      size: 20,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        paused ? 'Session paused' : 'Session underway',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      _clock(timer.elapsed),
                      semanticsLabel: spokenElapsed(timer.elapsed),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cs.accentText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 20, color: cs.accentText),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
