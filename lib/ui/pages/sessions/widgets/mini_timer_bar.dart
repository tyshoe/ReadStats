import 'package:flutter/material.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/sessions/widgets/spoken_elapsed.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// The running session, shrunk to one line: the live timer bar shown on every
/// page but the timer's own (see LiveTimerBar), so the reader always knows a
/// session is going and can pause it from anywhere.
class MiniTimerBar extends StatelessWidget {
  final ReadingTimerService timerService;
  final Map<String, dynamic>? book;
  final Color accent;

  /// Opens the full timer — the bar is a stand-in for it, not a second set
  /// of controls.
  final VoidCallback onTap;

  const MiniTimerBar({
    super.key,
    required this.timerService,
    required this.book,
    required this.accent,
    required this.onTap,
  });

  static String _format(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: timerService,
      builder: (context, _) {
        final isRunning = timerService.state == TimerState.running;
        final coverPath = book?['cover_path'] as String?;

        return Material(
          color: theme.colorScheme.surfaceContainerHigh,
          elevation: 3,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                child: Row(
                  children: [
                    if (coverPath != null && coverPath.isNotEmpty) ...[
                      BookCover(
                        path: coverPath,
                        semanticLabel: null,
                        shape: book?['cover_shape'] as int?,
                        width: 24,
                        borderRadius: 3,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      _format(timerService.elapsed),
                      semanticsLabel:
                          'Reading timer, ${spokenElapsed(timerService.elapsed)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isRunning
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isRunning
                            ? (book?['title'] as String? ?? '')
                            : 'Paused · ${book?['title'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    // Labelled through semantics, not a tooltip: docked under the
                    // navigator, the bar has no overlay for a tooltip to use.
                    Semantics(
                      label: isRunning ? 'Pause' : 'Resume',
                      button: true,
                      onTap: isRunning ? timerService.pause : timerService.resume,
                      excludeSemantics: true,
                      child: IconButton(
                        icon: Icon(isRunning ? Icons.pause : Icons.play_arrow),
                        color: accent,
                        onPressed:
                            isRunning ? timerService.pause : timerService.resume,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
