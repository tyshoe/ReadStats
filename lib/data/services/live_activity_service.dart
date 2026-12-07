import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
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
///
/// On iOS 17 the activity's buttons come back the other way as `action`
/// calls: Pause and Resume go straight to the timer, at the moment they were
/// tapped, and Finish pauses it and raises [finishRequested] for the app to
/// open the save page (app.dart).
class LiveActivityService {
  static final LiveActivityService instance = LiveActivityService._();

  LiveActivityService._();

  static const _channel = MethodChannel('com.tyshoe.readstats/live_activity');

  ReadingTimerService? _timer;

  /// What was last sent, so the timer's every-second ticks send nothing.
  String? _sent;
  int? _sentSleepAt;

  /// The session's book, looked up once per session.
  _Book? _book;

  /// Set when Finish is tapped on the Live Activity; whoever opens the save
  /// page sets it back to false.
  final ValueNotifier<bool> finishRequested = ValueNotifier(false);

  /// The last button tap handled, by when it was tapped: one can arrive both
  /// as a call and from the pending store, and must only count once.
  int? _lastActionAtMs;

  /// Follows [timer] from now on. Call once, after the timer is restored:
  /// a session left running by a closed app is picked up again, and a Live
  /// Activity left behind by one that's since ended is cleared.
  void attach(ReadingTimerService timer) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    if (_timer != null) return;
    _timer = timer..addListener(_sync);
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'action') throw MissingPluginException();
      return _handleAction(call.arguments);
    });
    _sync();
    // A tap that launched the app before this was listening waits on the
    // native side until collected.
    _invoke('takeAction').then(_handleAction);
  }

  bool _handleAction(Object? args) {
    if (args is! Map) return false;
    final action = args['action'];
    final atMs = (args['atMs'] as num?)?.toInt();
    final timer = _timer;
    if (timer == null) return false;
    if (atMs != null && atMs == _lastActionAtMs) return true;
    _lastActionAtMs = atMs;
    final at = atMs == null ? null : DateTime.fromMillisecondsSinceEpoch(atMs);
    switch (action) {
      case 'pause':
        timer.pause(at: at);
      case 'resume':
        timer.resume(at: at);
      case 'finish':
        if (timer.state == TimerState.idle) return true;
        timer.pause(at: at);
        finishRequested.value = true;
      default:
        return false;
    }
    AnalyticsService.instance.liveActivityAction(action as String);
    return true;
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
    final key = '$bookId|${timer.state.name}|${timer.pausedBySleep}';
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
      'pausedBySleep': timer.pausedBySleep,
      // Read only when the activity starts, to make its thumbnail.
      'coverPath': book.coverPath,
    });
    if (shown == 'started') AnalyticsService.instance.liveActivityStarted();
  }

  Future<_Book> _lookUp(int bookId) async {
    Map<String, dynamic>? row;
    try {
      row = await BookRepository().getBookById(bookId);
    } on Exception {
      row = null;
    }
    String? coverPath;
    final stored = row?['cover_path'] as String?;
    if (stored != null && stored.isNotEmpty) {
      final path = await CoverService.resolveFullPath(stored);
      if (await File(path).exists()) coverPath = path;
    }
    final book = (
      id: bookId,
      title: row?['title'] as String? ?? 'Reading',
      author: row?['author'] as String? ?? '',
      coverPath: coverPath,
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

typedef _Book = ({int id, String title, String author, String? coverPath});
