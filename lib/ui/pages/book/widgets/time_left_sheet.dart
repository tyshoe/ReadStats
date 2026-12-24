import 'package:flutter/material.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/domain/time_left.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';

/// Shows how the book page's "time left" was worked out: the read and unread
/// parts of the book, then the sum one step at a time, each result carried
/// into the next, ending on the figure the reader tapped.
Future<void> showTimeLeftSheet(
  BuildContext context,
  TimeLeftEstimate estimate,
) {
  AnalyticsService.instance.timeLeftExplained(audio: estimate.isAudio);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _TimeLeftSheet(estimate),
  );
}

class _TimeLeftSheet extends StatelessWidget {
  final TimeLeftEstimate e;

  const _TimeLeftSheet(this.e);

  static String _pages(int n) =>
      '${DetailFormat.number(n)} ${n == 1 ? 'page' : 'pages'}';

  static String _sessions(int n) => n == 1 ? 'one session' : '$n sessions';

  /// The steps of the sum: what it is, how it's reached, and what it comes to.
  List<({String label, String working, String result})> _steps() {
    final time = DetailFormat.time;
    if (e.isAudio) {
      return [
        (
          label: 'Time left',
          working: '${time(e.total)} long − ${time(e.done)} listened',
          result: time(e.minutesLeft),
        ),
      ];
    }
    return [
      (
        label: 'Pages left',
        working:
            '${DetailFormat.number(e.total)} in the book − '
            '${DetailFormat.number(e.done)} read',
        result: _pages(e.remaining),
      ),
      (
        label: 'Your pace',
        working:
            '${_pages(e.pacePages)} in ${time(e.paceMinutes)}, '
            'over ${_sessions(e.paceSessions)}',
        result: '${e.pagesPerHour} pages/hr',
      ),
      (
        label: 'Time left',
        working:
            '${_pages(e.remaining)} ÷ ${e.pagesPerHour} pages/hr',
        result: time(e.minutesLeft),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant,
    );
    final steps = _steps();
    final unit = e.isAudio ? 'listened' : 'read';
    final doneLabel = e.isAudio
        ? DetailFormat.time(e.done)
        : _pages(e.done);
    final leftLabel = e.isAudio
        ? DetailFormat.time(e.remaining)
        : _pages(e.remaining);

    final notes = <String>[
      if (e.skippedSessions > 0)
        '${e.skippedSessions == 1 ? 'One session' : '${e.skippedSessions} sessions'}'
            ' without both pages and a time '
            '${e.skippedSessions == 1 ? 'isn’t' : 'aren’t'} counted in your pace.',
      e.isAudio
          ? 'Updates with every session you log.'
          : 'Your pace updates with every session you log, so the estimate '
                'sharpens as you read.',
    ];

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Handle and header follow the bulk tag sheet, like the app's
          // other sheets.
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.onSurfaceVariant.withAlpha(80),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    '${DetailFormat.time(e.minutesLeft)} left',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Text('How this is worked out', style: muted),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The same split as the card's bar, named at both ends.
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: e.done / e.total,
                    minHeight: 10,
                    backgroundColor: cs.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: Text('$doneLabel $unit', style: muted)),
                    Text('$leftLabel to go', style: muted),
                  ],
                ),
                const SizedBox(height: 20),
                for (var i = 0; i < steps.length; i++)
                  _StepRow(
                    number: steps.length > 1 ? i + 1 : null,
                    label: steps[i].label,
                    working: steps[i].working,
                    result: steps[i].result,
                    last: i == steps.length - 1,
                  ),
                if (e.sessionsLeft > 0) ...[
                  const SizedBox(height: 4),
                  _SessionsLeft(e),
                ],
                const SizedBox(height: 14),
                for (final note in notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(note, style: muted),
                  ),
              ],
            ),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }
}

/// One line of the sum: a numbered step with its working beneath, and what it
/// comes to on the right. The last step, the answer, is in the accent colour.
class _StepRow extends StatelessWidget {
  final int? number;
  final String label;
  final String working;
  final String result;
  final bool last;

  const _StepRow({
    required this.number,
    required this.label,
    required this.working,
    required this.result,
    required this.last,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (number != null) ...[
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: last ? cs.accentFill : cs.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$number',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: last ? cs.onPrimary : cs.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  working,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            result,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: last ? cs.accentText : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// The answer in sittings: how many average sessions of this book it comes to.
class _SessionsLeft extends StatelessWidget {
  final TimeLeftEstimate e;

  const _SessionsLeft(this.e);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final n = e.sessionsLeft;
    final count = n == 1 ? 'one more session' : '$n more sessions';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.event_repeat, size: 20, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: theme.textTheme.bodyMedium,
                children: [
                  const TextSpan(text: 'About '),
                  TextSpan(
                    text: count,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: ' at ${DetailFormat.time(e.averageSession)}, '
                        'your average session with this book.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
