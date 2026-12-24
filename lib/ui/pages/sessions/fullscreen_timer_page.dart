import 'dart:async';
import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/sessions/post_session_page.dart';
import 'package:read_stats/ui/pages/sessions/widgets/countdown_sheet.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_routes.dart';
import 'package:read_stats/ui/pages/sessions/widgets/resume_sheen.dart';
import 'package:read_stats/ui/pages/sessions/widgets/spoken_elapsed.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// Immersive version of the inline reading timer. Pops with the finished book
/// (or null) once the session has been saved or discarded, so the caller can
/// pick the flow back up.
class FullscreenTimerPage extends StatefulWidget {
  final ReadingTimerService timerService;
  final Map<String, dynamic> book;
  final SessionRepository sessionRepository;
  final BookRepository bookRepository;
  final SettingsViewModel settingsViewModel;
  final VoidCallback onSessionSaved;

  const FullscreenTimerPage({
    super.key,
    required this.timerService,
    required this.book,
    required this.sessionRepository,
    required this.bookRepository,
    required this.settingsViewModel,
    required this.onSessionSaved,
  });

  @override
  State<FullscreenTimerPage> createState() => _FullscreenTimerPageState();
}

/// What the light behind the clock is doing.
enum _Glow { off, steady, breathing }

class _FullscreenTimerPageState extends State<FullscreenTimerPage>
    with SingleTickerProviderStateMixin {
  /// How long the page stays lit before settling into its dark reading state.
  static const _sleepAfter = Duration(seconds: 30);

  /// Well under the device's media volume — this is a nudge, not an alarm.
  static const _chimeVolume = 0.25;

  late final AnimationController _pulse;
  _Glow _glow = _Glow.off;
  final AudioPlayer _chime = AudioPlayer();
  Timer? _sleepTimer;
  bool _asleep = false;
  bool? _wasRunning;
  bool _alertedTimeUp = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('fullscreen_timer');
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
    widget.timerService.addListener(_onTimerChanged);
    _syncSleep(widget.timerService.state == TimerState.running);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse(widget.timerService.state == TimerState.running);
  }

  @override
  void dispose() {
    widget.timerService.removeListener(_onTimerChanged);
    _sleepTimer?.cancel();
    _chime.dispose();
    _pulse.dispose();
    super.dispose();
  }

  /// Fires once a second while the session runs, plus on every state change.
  /// All the page's side effects hang off it so that [build] stays pure.
  void _onTimerChanged() {
    final isRunning = widget.timerService.state == TimerState.running;
    _syncPulse(isRunning);
    _syncSleep(isRunning);
    if ((_isOvertime || widget.timerService.pausedBySleep) && !_alertedTimeUp) {
      _handleTimeUp();
    }
  }

  // The page opens bright and only sleeps once the user has settled into
  // reading; pausing or touching the screen wakes it straight back up.
  void _syncSleep(bool isRunning) {
    if (_wasRunning == isRunning) return;
    _wasRunning = isRunning;
    if (isRunning) {
      _scheduleSleep();
    } else {
      _sleepTimer?.cancel();
      _sleepTimer = null;
      if (_asleep) setState(() => _asleep = false);
    }
  }

  void _scheduleSleep() {
    _sleepTimer?.cancel();
    _sleepTimer = Timer(_sleepAfter, () {
      if (mounted) setState(() => _asleep = true);
    });
  }

  void _wake() {
    if (_asleep) setState(() => _asleep = false);
    // Only a running session settles back down on its own; a paused one stays
    // lit, since the reader is being asked what to do next.
    if (widget.timerService.state == TimerState.running) _scheduleSleep();
  }

  bool get _isOvertime {
    final remaining = widget.timerService.remaining;
    return remaining != null && remaining.inMilliseconds <= 0;
  }

  // Countdown finished: wake the screen, buzz and chime, and let the countdown
  // chip carry the message. Under `chime` the session keeps running, so nothing
  // is lost if the user is deep in a chapter and ignores it; under `pause` the
  // service has already stopped the clock and this is just the announcement.
  void _handleTimeUp() {
    if (_alertedTimeUp) return;
    _alertedTimeUp = true;
    if (_asleep) setState(() => _asleep = false);
    // Hold the page lit for a minute after the alert, then let it settle back
    // down rather than burning the screen all evening.
    _sleepTimer?.cancel();
    _sleepTimer = Timer(const Duration(minutes: 1), () {
      if (mounted) setState(() => _asleep = true);
    });
    _playAlert();
  }

  // A soft chime over three long buzzes — enough to feel through a pocket or
  // a cushion, unhurried enough not to jolt someone out of a chapter.
  Future<void> _playAlert() async {
    unawaited(_playChime());
    for (var i = 0; i < 4; i++) {
      HapticFeedback.vibrate();
      await Future.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
    }
  }

  // Audio can fail for reasons that have nothing to do with the session (no
  // audio focus, a stale install missing the plugin) — fall back to the system
  // tone rather than letting the alert throw.
  Future<void> _playChime() async {
    try {
      await _chime.play(
        AssetSource('sounds/timer_chime.wav'),
        volume: _chimeVolume,
      );
    } catch (_) {
      SystemSound.play(SystemSoundType.alert);
    }
  }

  void _stopCountdown() {
    _alertedTimeUp = false;
    _wake();
    // Notifies its listeners, so the chip and clock rebuild on their own.
    widget.timerService.startCountdown(null);
  }

  Future<void> _openCountdownSheet() async {
    _wake();
    final picked = await showCountdownSheet(
      context: context,
      current: widget.timerService.countdown,
      currentEnd: widget.timerService.countdownEnd,
      accent: widget.settingsViewModel.accentColorNotifier.value,
    );
    if (picked == null || !mounted) return;

    _alertedTimeUp = false;
    widget.timerService.startCountdown(
      picked.duration == Duration.zero ? null : picked.duration,
      end: picked.end,
    );
    if (widget.timerService.state == TimerState.running) _scheduleSleep();
  }

  // While reading, the ambient wash breathes between a floor and full
  // strength; pausing eases it away instead of snapping off. With reduced
  // motion it comes up once and stays.
  void _syncPulse(bool isRunning) {
    final glow = !isRunning
        ? _Glow.off
        : reduceMotionOf(context)
        ? _Glow.steady
        : _Glow.breathing;
    if (glow == _glow) return;
    _glow = glow;
    if (glow == _Glow.breathing) {
      _pulse.repeat(min: 0.7, max: 1, reverse: true);
    } else {
      _pulse.animateTo(
        glow == _Glow.steady ? 1 : 0,
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _handleFinish() async {
    if (widget.timerService.state == TimerState.running) {
      widget.timerService.pause();
    }

    final result = await Navigator.push<Map<String, dynamic>?>(
      context,
      MaterialPageRoute(
        settings: LiveTimer.timerRouteSettings,
        builder: (_) => PostSessionPage(
          book: widget.book,
          timerService: widget.timerService,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
          settingsViewModel: widget.settingsViewModel,
          onSaved: widget.onSessionSaved,
        ),
      ),
    );

    if (!mounted) return;
    // Saved or discarded — there is no session left to show full screen.
    // Otherwise the user backed out and the timer is still theirs to run.
    if (widget.timerService.state == TimerState.idle) {
      Navigator.pop(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = widget.settingsViewModel.accentColorNotifier.value;
    final coverPath = widget.book['cover_path'] as String?;

    final large = hasLargeText(context);
    final clock = ListenableBuilder(
      listenable: widget.timerService,
      builder: (context, _) =>
          _buildClock(theme: theme, accent: accent, stacked: large),
    );

    // Everything on the page dims with the background once it has gone to
    // sleep; it comes back to full strength on pause or on a tap anywhere.
    // Only the clock and the buttons listen to the timer, so the cover and
    // title are not rebuilt on every tick.
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildBackground(cs, accent, coverPath),
          GestureDetector(
            // Only lights the page back up, which a screen reader can't use.
            excludeFromSemantics: true,
            behavior: HitTestBehavior.translucent,
            onTap: _wake,
            // The light fills a tablet; the clock and buttons keep to a
            // phone-like column in the middle.
            child: PageFrame(
              color: Colors.transparent,
              child: AnimatedOpacity(
              opacity: _asleep ? 0.62 : 1,
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOut,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Outside the SafeArea on purpose: the clock is centered on
                  // the screen itself, not on the space between the chrome.
                  if (!large) RepaintBoundary(child: clock),
                  SafeArea(
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                            child: IconButton(
                              tooltip: 'Minimize',
                              icon: const Icon(Icons.close_fullscreen),
                              color: cs.onSurface.withAlpha(180),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ),
                        ),
                        // With large text there is no room around the
                        // middle of the screen, so the clock goes under the
                        // book instead, and both scroll if they must.
                        if (large)
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                children: [
                                  _buildBookHeader(theme, coverPath),
                                  const SizedBox(height: 16),
                                  RepaintBoundary(child: clock),
                                ],
                              ),
                            ),
                          )
                        else ...[
                          _buildBookHeader(theme, coverPath),
                          const Spacer(),
                        ],
                        ListenableBuilder(
                          listenable: widget.timerService,
                          builder: (context, _) => _buildControls(
                            theme,
                            accent,
                            widget.timerService.state == TimerState.running,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Reading is the eyes-off state, so a settled page goes dark and quiet: the
  // cover drains to near-grey behind a heavy veil, lit only by accent light
  // breathing in from the corners. It starts bright, and pausing or a tap
  // brings it back up — those are the moments the user is actually looking.
  Widget _buildBackground(ColorScheme cs, Color accent, String? coverPath) {
    // `begin` only applies on the very first build; afterwards a changed `end`
    // animates from wherever the value currently sits, which is what carries
    // the page between its lit and settled looks.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: _asleep ? 1 : 0, end: _asleep ? 1 : 0),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOut,
      builder: (context, dim, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: cs.surface),
            if (coverPath != null)
              ColorFiltered(
                colorFilter:
                    ColorFilter.matrix(_saturationMatrix(1 - 0.55 * dim)),
                // The blur is by far the most expensive thing on the page —
                // cache its raster so the breathing glow above cannot force it
                // to be recomputed every frame.
                child: RepaintBoundary(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
                    child: Image.file(
                      File(coverPath),
                      excludeFromSemantics: true,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: coverPath == null
                      ? [cs.surface, cs.surface]
                      : [
                          cs.surface.withAlpha(186),
                          cs.surface.withAlpha(216),
                        ],
                ),
              ),
            ),
            // The dimmer itself.
            DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.62 * dim),
              ),
            ),
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) {
                  final glow = _pulse.value;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      _accentBlob(
                        accent,
                        const Alignment(-0.9, -0.95),
                        1.15,
                        0.42 * glow,
                      ),
                      _accentBlob(
                        accent,
                        const Alignment(0.95, 0.9),
                        1.25,
                        0.34 * glow,
                      ),
                      _accentBlob(
                        accent,
                        const Alignment(0, -0.1),
                        1.3,
                        0.10 * glow,
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _accentBlob(Color accent, Alignment center, double radius, double alpha) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: center,
          radius: radius,
          colors: [accent.withValues(alpha: alpha), Colors.transparent],
        ),
      ),
    );
  }

  // 1 = the cover's own colors, 0 = fully grey.
  List<double> _saturationMatrix(double s) {
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final ir = (1 - s) * lr, ig = (1 - s) * lg, ib = (1 - s) * lb;
    return [
      ir + s, ig, ib, 0, 0,
      ir, ig + s, ib, 0, 0,
      ir, ig, ib + s, 0, 0,
      0, 0, 0, 1, 0,
    ];
  }

  Widget _buildBookHeader(ThemeData theme, String? coverPath) {
    final cs = theme.colorScheme;
    final title = widget.book['title'] as String? ?? '';
    final author = widget.book['author'] as String?;
    // The cover stands beside the words, or over them with large text.
    final large = hasLargeText(context);
    final beside = coverPath != null && !large;

    final details = Column(
      crossAxisAlignment:
          beside ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: beside ? TextAlign.start : TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (author?.isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Text(
            author!,
            textAlign: beside ? TextAlign.start : TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.mutedText,
            ),
          ),
        ],
      ],
    );

    final cover = coverPath == null
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(coverPath),
              excludeFromSemantics: true,
              height: large ? 112 : 168,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 0),
      child: cover == null
          ? details
          : large
          ? Column(children: [cover, const SizedBox(height: 12), details])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(child: cover),
                const SizedBox(width: 20),
                Expanded(child: details),
              ],
            ),
    );
  }

  Widget _buildClock({
    required ThemeData theme,
    required Color accent,
    required bool stacked,
  }) {
    final cs = theme.colorScheme;
    final service = widget.timerService;
    final elapsed = service.elapsed;
    final remaining = service.remaining;
    final timeUp = remaining != null && remaining.inMilliseconds <= 0;
    final isRunning = service.state == TimerState.running;

    final clock = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _formatClock(elapsed),
          semanticsLabel: '${spokenElapsed(elapsed)} read',
          style: theme.textTheme.displayLarge?.copyWith(
            fontSize: 92,
            height: 1.05,
            fontWeight: FontWeight.w700,
            fontFeatures: [const FontFeature.tabularFigures()],
            letterSpacing: 1,
            // Dimmed while paused, as on the timer card and mini bar.
            color: isRunning ? cs.onSurface : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
    // The countdown lives directly above the clock — both as the readout
    // and as the control that starts, changes and stops it.
    final countdown = _CountdownChip(
      remaining: remaining,
      end: service.countdownEnd,
      timeUp: timeUp,
      accent: accent,
      onTap: _openCountdownSheet,
      onStop: _stopCountdown,
    );
    final status = _StatusPill(
      isRunning: isRunning,
      pausedBySleep: service.pausedBySleep,
      accent: accent,
    );
    if (stacked) return Column(children: [countdown, clock, status]);

    // Three full-screen layers, each centred and then offset: the clock stays
    // exactly on the screen's center point, and the chips above and below it
    // stay tappable (a Positioned child hanging outside its Stack would not).
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(child: clock),
        Center(
          child: Transform.translate(
            offset: const Offset(0, -90),
            child: countdown,
          ),
        ),
        Center(
          child: Transform.translate(
            offset: const Offset(0, 88),
            child: status,
          ),
        ),
      ],
    );
  }

  // Same buttons as the inline timer, just taller. The two never move: the
  // left one toggles Pause and Resume, and Finish stays on the right in both
  // states, so a session ends in one tap and a thumb learns where each is.
  Widget _buildControls(ThemeData theme, Color accent, bool isRunning) {
    final textStyle =
        theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, hasLargeText(context) ? 24 : 64),
      child: Row(
              children: [
                Expanded(
                  child: ResumeSheen(
                    active: !isRunning,
                    child: FilledButton.icon(
                      onPressed: isRunning
                          ? widget.timerService.pause
                          : widget.timerService.resume,
                      icon: Icon(
                        isRunning ? Icons.pause : Icons.play_arrow,
                        size: 24,
                      ),
                      label: Text(isRunning ? 'Pause' : 'Resume'),
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.accentFill,
                        minimumSize: const Size.fromHeight(60),
                        textStyle: textStyle,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Neutral, so the accent marks only the action that carries
                // the session on; a translucent tint, like the chips above,
                // so it sits on the blurred cover rather than over it.
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _handleFinish,
                    icon: const Icon(Icons.flag, size: 24),
                    label: const Text('Finish'),
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          theme.colorScheme.onSurface.withValues(alpha: 0.10),
                      foregroundColor: theme.colorScheme.onSurface,
                      minimumSize: const Size.fromHeight(60),
                      textStyle: textStyle,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

String _formatClock(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// The optional countdown, sitting directly above the session clock so the two
/// read as separate things: one counts the session up, this one counts down.
/// It doubles as its own control — tap to set or change it, ✕ to stop it.
class _CountdownChip extends StatelessWidget {
  final Duration? remaining;
  final CountdownEnd end;
  final bool timeUp;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback onStop;

  const _CountdownChip({
    required this.remaining,
    required this.end,
    required this.timeUp,
    required this.accent,
    required this.onTap,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final left = remaining;

    final isSleep = end == CountdownEnd.pause;

    final String label;
    if (left == null) {
      // Named for the mode it now opens on, and the one worth advertising —
      // a chime countdown is one tap further in.
      label = 'Sleep timer';
    } else if (timeUp) {
      label = "Time's up · +${_formatClock(-left)}";
    } else if (isSleep) {
      label = 'Sleeps in ${_formatClock(left)}';
    } else {
      label = '${_formatClock(left)} left';
    }

    final spoken = left == null
        ? label
        : timeUp
        ? "Time's up"
        : isSleep
        ? 'Sleep timer, ${spokenElapsed(left)} left'
        : 'Countdown, ${spokenElapsed(left)} left';

    final foreground = timeUp
        ? cs.onPrimary
        : (left == null ? cs.mutedText : cs.onSurface.withAlpha(210));

    final chip = Material(
      color: timeUp
          ? theme.colorScheme.accentFill
          : cs.onSurface.withAlpha(left == null ? 12 : 18),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        // Said once, as it runs out.
        liveRegion: timeUp,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: left == null
                ? const EdgeInsets.fromLTRB(14, 8, 16, 8)
                : const EdgeInsets.fromLTRB(14, 2, 0, 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  left == null || isSleep ? Icons.bedtime : Icons.hourglass_top,
                  size: 18,
                  color: foreground,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    semanticsLabel: spoken,
                    style: (left == null
                            ? theme.textTheme.labelLarge
                            : theme.textTheme.titleMedium)
                        ?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: [const FontFeature.tabularFigures()],
                      color: foreground,
                    ),
                  ),
                ),
                if (left != null)
                  IconButton(
                    tooltip: 'Stop countdown',
                    icon: const Icon(Icons.close, size: 18),
                    color: foreground,
                    onPressed: onStop,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    // With its own button inside, the chip is already tall enough.
    return left == null ? TapArea(child: chip) : chip;
  }
}

/// Quiet reading/paused indicator: a tinted capsule that cross-fades between
/// the accent color and a neutral surface tone.
class _StatusPill extends StatelessWidget {
  final bool isRunning;
  final bool pausedBySleep;
  final Color accent;

  const _StatusPill({
    required this.isRunning,
    required this.pausedBySleep,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.mutedText;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
      padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
      decoration: BoxDecoration(
        color: isRunning ? accent.withAlpha(30) : cs.onSurface.withAlpha(14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: isRunning ? accent : muted,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 400),
            style: (theme.textTheme.labelMedium ?? const TextStyle()).copyWith(
              letterSpacing: 0.6,
              fontWeight: FontWeight.w600,
              color: isRunning ? theme.colorScheme.accentText : muted,
            ),
            child: Semantics(
              // Said when it changes: the sleep timer can pause a session by itself.
              liveRegion: true,
              child: Text(
                isRunning
                    ? 'Reading'
                    : pausedBySleep
                        ? 'Sleep timer ended'
                        : 'Paused',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
