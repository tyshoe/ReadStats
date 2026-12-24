import 'package:flutter/material.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/fullscreen_timer_page.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_routes.dart';
import 'package:read_stats/ui/pages/sessions/widgets/mini_timer_bar.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Opens the fullscreen timer for the running session, as Sessions's timer
/// card does, and offers the rating and what's next if the session finished
/// the book.
Future<void> openLiveTimer({
  required NavigatorState navigator,
  required Map<String, dynamic> book,
  required ReadingTimerService timerService,
  required SettingsViewModel settingsViewModel,
  required BookRepository bookRepository,
  required VoidCallback onSessionSaved,
}) async {
  final finished = await navigator.push<Map<String, dynamic>?>(
    MaterialPageRoute(
      settings: LiveTimer.timerRouteSettings,
      builder: (_) => FullscreenTimerPage(
        book: book,
        timerService: timerService,
        sessionRepository: SessionRepository(),
        bookRepository: bookRepository,
        settingsViewModel: settingsViewModel,
        onSessionSaved: onSessionSaved,
      ),
    ),
  );
  if (finished != null && navigator.mounted) {
    await afterFinishingBook(
      context: navigator.context,
      book: finished,
      bookRepository: bookRepository,
      settingsViewModel: settingsViewModel,
    );
  }
}

/// The bar itself, sliding open while [visible] and closed otherwise, so the
/// layout around it eases rather than jumps.
class LiveTimerBar extends StatelessWidget {
  final bool visible;
  final ReadingTimerService timerService;
  final Map<String, dynamic>? book;
  final Color accent;
  final VoidCallback onTap;
  final EdgeInsets padding;

  const LiveTimerBar({
    super.key,
    required this.visible,
    required this.timerService,
    required this.book,
    required this.accent,
    required this.onTap,
    required this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: motionDuration(context, const Duration(milliseconds: 220)),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: visible
          ? Padding(
              padding: padding,
              child: MiniTimerBar(
                timerService: timerService,
                book: book,
                accent: accent,
                onTap: onTap,
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}

/// Docks the live timer bar under every page that isn't the tab shell (which
/// shows its own above the navigation) or the timer itself. Wraps the whole
/// navigator, so the page above is laid out to end where the bar begins and
/// nothing is hidden behind it. Steps aside while the keyboard is up.
class LiveTimerDock extends StatelessWidget {
  final Widget child;
  final ReadingTimerService timerService;
  final List<Map<String, dynamic>> books;
  final SettingsViewModel settingsViewModel;
  final VoidCallback onOpen;

  const LiveTimerDock({
    super.key,
    required this.child,
    required this.timerService,
    required this.books,
    required this.settingsViewModel,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboardUp = media.viewInsets.bottom > 0;

    return ListenableBuilder(
      listenable: Listenable.merge([timerService, LiveTimer.spot]),
      // The navigator is passed through as the same child in every state —
      // swapping the tree around it would rebuild the whole app.
      child: child,
      builder: (context, child) {
        final book =
            books.where((b) => b['id'] == timerService.bookId).firstOrNull;
        final visible = timerService.state != TimerState.idle &&
            book != null &&
            LiveTimer.spot.value == LiveTimerSpot.page &&
            !keyboardUp;
        final theme = Theme.of(context);

        return Column(
          children: [
            Expanded(
              child: MediaQuery(
                // The bar takes the bottom inset when it shows; the page
                // above it no longer reaches the screen's edge.
                data: visible
                    ? media.removePadding(removeBottom: true).removeViewPadding(
                          removeBottom: true,
                        )
                    : media,
                child: child!,
              ),
            ),
            ColoredBox(
              color: theme.scaffoldBackgroundColor,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: PageFrame.maxPageWidth,
                  ),
                  child: LiveTimerBar(
                visible: visible,
                timerService: timerService,
                book: book,
                accent: settingsViewModel.accentColorNotifier.value,
                onTap: onOpen,
                padding: EdgeInsets.fromLTRB(
                  12,
                  6,
                  12,
                  6 + media.viewPadding.bottom,
                ),
              ),
            ),
              ),
            ),
          ],
        );
      },
    );
  }
}
