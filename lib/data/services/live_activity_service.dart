import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mirrors the reading session onto iOS's Lock Screen and Dynamic Island as a
/// Live Activity (ios/ReadingTimer, driven by Runner/ReadingTimerActivity).
///
/// Only the session's turns are sent — start, pause, resume, a sleep
/// countdown set, the end — never its ticks: the island counts the seconds
/// itself, so it keeps time with the app asleep. Elsewhere than iOS, and on
/// iPhones that can't show one, this does nothing; a failure here never
/// reaches the timer.
class LiveActivityService {
  static final LiveActivityService instance = LiveActivityService._();

  LiveActivityService._();

  static const _channel = MethodChannel('com.tyshoe.readstats/live_activity');

  ReadingTimerService? _timer;

  /// What was last sent, so the timer's every-second ticks send nothing.
  String? _sent;
  int? _sentSleepAt;

  /// The session's book, looked up once per session.
  ({int id, String title, String author})? _book;

  /// Follows [timer] from now on. Call once, after the timer is restored:
  /// a session left running by a closed app is picked up again, and a Live
  /// Activity left behind by one that's since ended is cleared.
  void attach(ReadingTimerService timer) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    if (_timer != null) return;
    _timer = timer..addListener(_sync);
    _sync();
  }

  Future<void> _sync() async {
    final timer = _timer!;
    final bookId = timer.bookId;
    if (timer.state == TimerState.idle || bookId == null) {
      if (_sent == 'idle') return;
      _sent = 'idle';
      await _invoke('end');
      return;
    }

    var book = _book;
    if (book == null || book.id != bookId) {
      book = await _lookUp(bookId);
      // The session moved on while the book loaded; that change syncs itself.
      if (timer.bookId != bookId || timer.state == TimerState.idle) return;
    }

    final running = timer.state == TimerState.running;
    // A sleep countdown stops the clock; the island is told when, as a moment
    // rather than a length, so it stays put from tick to tick.
    final remaining = timer.remaining;
    final sleepIn =
        running &&
            timer.countdownEnd == CountdownEnd.pause &&
            remaining != null &&
            remaining > Duration.zero
        ? remaining
        : null;
    final sleepAt = sleepIn == null
        ? null
        : DateTime.now().add(sleepIn).millisecondsSinceEpoch;
    final key = '$bookId|${timer.state.name}';
    final sameSleep = sleepAt == null || _sentSleepAt == null
        ? sleepAt == _sentSleepAt
        // Worked out afresh each tick, so it wobbles by a millisecond or so.
        : (sleepAt - _sentSleepAt!).abs() < 2000;
    if (key == _sent && sameSleep) return;
    _sent = key;
    _sentSleepAt = sleepAt;

    final prefs = await SharedPreferences.getInstance();
    final shown = await _invoke('show', {
      'bookId': bookId,
      'title': book.title,
      'author': book.author,
      // Set in Settings → Appearance (SettingsViewModel).
      'accent': prefs.getInt('accentColor') ?? 0xFF2196F3,
      'elapsedMs': timer.elapsed.inMilliseconds,
      'running': running,
      'sleepInMs': sleepIn?.inMilliseconds,
    });
    if (shown == 'started') AnalyticsService.instance.liveActivityStarted();
  }

  Future<({int id, String title, String author})> _lookUp(int bookId) async {
    Map<String, dynamic>? row;
    try {
      row = await BookRepository().getBookById(bookId);
    } on Exception {
      row = null;
    }
    final book = (
      id: bookId,
      title: row?['title'] as String? ?? 'Reading',
      author: row?['author'] as String? ?? '',
    );
    _book = book;
    return book;
  }

  Future<Object?> _invoke(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, args);
    } on Exception {
      // Not built into this app (an older build), or refused by iOS.
      return null;
    }
  }
}
