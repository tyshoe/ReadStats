import 'package:flutter/foundation.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which monthly recap the reader has already opened.
///
/// One value — the newest month whose recap has been seen, as `yyyyMM` — so the
/// Profile tab can mark a finished month as new without the reader having to
/// rely on catching the notification. Kept out of `SettingsViewModel` because
/// it is bookkeeping rather than a preference: nothing in Settings sets it, and
/// it should not travel with a settings backup.
///
/// Also holds the book each year's Wrapped was told to name book of the year.
/// That one is the reader's own choice rather than bookkeeping, so it does
/// travel with a backup — by book id, which a restore keeps.
class RecapStore {
  static const _key = 'lastSeenRecapMonth';

  RecapStore._();

  static final RecapStore instance = RecapStore._();

  /// 0 until something has been seen, which reads as "every month is new" —
  /// correct for a fresh install, where the first finished month should be
  /// announced.
  final ValueNotifier<int> lastSeenMonth = ValueNotifier(0);

  static const _wrappedKey = 'lastSeenWrappedYear';

  /// The newest year whose Wrapped has been opened. 0 until one has.
  final ValueNotifier<int> lastSeenWrappedYear = ValueNotifier(0);

  static const _finishedKey = 'lastSeenFinishedYear';

  /// The newest year whose Wrapped has been opened since the year ended. One
  /// opened in December was still "so far", so the finished year is news again.
  final ValueNotifier<int> lastSeenFinishedYear = ValueNotifier(0);

  static const _promptedMonthKey = 'promptedRecapMonth';
  static const _promptedYearKey = 'promptedRecapYear';

  /// The newest month, and the newest year and stage of it, announced by the
  /// sheet at launch. Each is announced once, opened from there or not.
  int _promptedMonth = 0;
  int _promptedYear = 0;

  static const _openedKey = 'openedWrappedYears';

  /// Every year whose Wrapped has been opened, so a second visit can start on
  /// the summary instead of telling the story again.
  Set<int> _openedWrappedYears = const {};

  static const _picksKey = 'wrappedBookOfYearPicks';

  /// Book of the year as the reader chose it, by year. Stored as `year:id`
  /// strings.
  Map<int, int> _bookOfYearPicks = const {};

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    lastSeenMonth.value = prefs.getInt(_key) ?? 0;
    // Looking at the month in progress used to count as opening its recap.
    final now = DateTime.now();
    if (lastSeenMonth.value >= MonthlyRecap.monthKey(now.year, now.month)) {
      final last = MonthlyRecap.previousMonthOf(now);
      lastSeenMonth.value = MonthlyRecap.monthKey(last.year, last.month);
      await prefs.setInt(_key, lastSeenMonth.value);
    }
    lastSeenWrappedYear.value = prefs.getInt(_wrappedKey) ?? 0;
    lastSeenFinishedYear.value = prefs.getInt(_finishedKey) ?? 0;
    _promptedMonth = prefs.getInt(_promptedMonthKey) ?? 0;
    _promptedYear = prefs.getInt(_promptedYearKey) ?? 0;
    _openedWrappedYears = {
      for (final y in prefs.getStringList(_openedKey) ?? const <String>[])
        ?int.tryParse(y),
    };
    _bookOfYearPicks = {
      for (final entry in prefs.getStringList(_picksKey) ?? const <String>[])
        if (_parsePick(entry) case final pick?) pick.$1: pick.$2,
    };
  }

  static (int, int)? _parsePick(String entry) {
    final parts = entry.split(':');
    if (parts.length != 2) return null;
    final y = int.tryParse(parts[0]);
    final i = int.tryParse(parts[1]);
    return y == null || i == null ? null : (y, i);
  }

  /// The book the reader named [year]'s book of the year, if they did.
  int? bookOfYearPick(int year) => _bookOfYearPicks[year];

  /// Every year's chosen book, for a backup.
  Map<int, int> get bookOfYearPicks => Map.unmodifiable(_bookOfYearPicks);

  /// Replaces every year's choice at once — a restore's, or none when the
  /// books they pointed at are gone. Kept in step with each year's #1 in
  /// TopBooksStore, which is where a pick is made: name one through
  /// TopBooksStore.setBookOfYear.
  Future<void> replaceBookOfYearPicks(Map<int, int> picks) async {
    final prefs = await SharedPreferences.getInstance();
    if (picks.isEmpty) {
      await prefs.remove(_picksKey);
    } else {
      await prefs.setStringList(
          _picksKey, [for (final e in picks.entries) '${e.key}:${e.value}']);
    }
    _bookOfYearPicks = Map.of(picks);
  }

  /// Whether [year]'s Wrapped has been opened before. The newest seen year
  /// counts too, for Wrappeds opened before each year was remembered.
  bool wasWrappedOpened(int year) =>
      _openedWrappedYears.contains(year) || year == lastSeenWrappedYear.value;

  /// Whether [year]'s Wrapped is news the reader hasn't opened: in December,
  /// when it arrives, and again in January, when the year is complete. Never
  /// later, so a library imported in June doesn't announce last year.
  bool isYearNew(int year, DateTime now) {
    if (now.year == year) return year > lastSeenWrappedYear.value;
    return now.year == year + 1 &&
        now.month == 1 &&
        year > lastSeenFinishedYear.value;
  }

  /// A year is announced twice at most: in December, and once complete.
  static int _yearStage(int year, DateTime now) =>
      year * 10 + (now.year > year ? 1 : 0);

  /// Whether the launch sheet has yet to announce this month's recap, by its
  /// `MonthlyRecap.key`.
  bool shouldPromptMonth(int key) =>
      key > lastSeenMonth.value && key > _promptedMonth;

  bool shouldPromptYear(int year, DateTime now) =>
      isYearNew(year, now) && _yearStage(year, now) > _promptedYear;

  Future<void> markMonthPrompted(int key) async {
    if (key <= _promptedMonth) return;
    _promptedMonth = key;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_promptedMonthKey, key);
  }

  Future<void> markYearPrompted(int year, DateTime now) async {
    final stage = _yearStage(year, now);
    if (stage <= _promptedYear) return;
    _promptedYear = stage;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_promptedYearKey, stage);
  }

  /// Records that [year]'s Wrapped has been opened. [lastSeenWrappedYear] only
  /// moves forward, for the same reason as [markSeen].
  Future<void> markWrappedSeen(int year) async {
    final prefs = await SharedPreferences.getInstance();
    if (!_openedWrappedYears.contains(year)) {
      _openedWrappedYears = {..._openedWrappedYears, year};
      await prefs.setStringList(
          _openedKey, [for (final y in _openedWrappedYears) '$y']);
    }
    if (year < DateTime.now().year && year > lastSeenFinishedYear.value) {
      await prefs.setInt(_finishedKey, year);
      lastSeenFinishedYear.value = year;
    }
    if (year <= lastSeenWrappedYear.value) return;
    await prefs.setInt(_wrappedKey, year);
    lastSeenWrappedYear.value = year;
  }

  /// Records that [year]/[month]'s recap has been opened. Only ever moves
  /// forward — opening an old month back in the history must not make the
  /// newest one look unseen again. A month still in progress doesn't count:
  /// its recap isn't ready until the 1st.
  ///
  /// Written before the notifier is updated, so listeners are told once the
  /// value is durable — and, just as importantly, from a later microtask. The
  /// recap page marks the month seen as it builds, and notifying synchronously
  /// from there would rebuild Profile in the middle of a build.
  Future<void> markSeen(int year, int month) async {
    final key = MonthlyRecap.monthKey(year, month);
    final now = DateTime.now();
    if (key <= lastSeenMonth.value ||
        key >= MonthlyRecap.monthKey(now.year, now.month)) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_key, key);
    lastSeenMonth.value = key;
  }
}
