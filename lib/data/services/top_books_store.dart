import 'package:flutter/foundation.dart';
import 'package:read_stats/data/models/top_books_layout.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The reader's ranked favourites — one list for all time and one per year,
/// best first, by book id — and how the Profile card lays them out: one
/// layout for the years, one for all time.
///
/// Kept by book id like Wrapped's book of the year (RecapStore), which a
/// restore keeps; ids of books since deleted are skipped where the lists are
/// shown. The lists travel with a backup; the layout is a preference and
/// doesn't.
///
/// A year's #1 IS that year's book of the year in Wrapped, both ways: every
/// change to a year's list sets RecapStore's pick to its first book (or
/// clears it with the list), and Wrapped names a book through
/// [setBookOfYear], which moves it to #1. A pick made before the lists
/// existed starts its year's list.
class TopBooksStore {
  TopBooksStore._();

  static final TopBooksStore instance = TopBooksStore._();

  static const _listsKey = 'topBooksLists';
  /// The single layout before years and all time had their own; dropped.
  static const _oldLayoutKey = 'topBooksLayout';
  static const _yearLayoutKey = 'topBooksLayoutYear';
  static const _allTimeLayoutKey = 'topBooksLayoutAllTime';

  /// The all-time list's key; a year's is the year, as text.
  static const allTime = 'all';

  static String yearKey(int year) => '$year';

  /// Every list, by key.
  final ValueNotifier<Map<String, List<int>>> lists = ValueNotifier(const {});

  final ValueNotifier<({TopBooksLayout year, TopBooksLayout allTime})>
  layouts = ValueNotifier((
    year: TopBooksLayout.standardYear,
    allTime: TopBooksLayout.standardAllTime,
  ));

  /// The layout for a list, by its key.
  TopBooksLayout layoutFor(String key) =>
      key == allTime ? layouts.value.allTime : layouts.value.year;

  /// Stored as `key:id,id,id` strings.
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    lists.value = {
      for (final entry in prefs.getStringList(_listsKey) ?? const <String>[])
        if (_parse(entry) case final list?) list.$1: list.$2,
    };
    layouts.value = (
      year: TopBooksLayout.decode(
        prefs.getString(_yearLayoutKey),
        TopBooksLayout.standardYear,
      ),
      allTime: TopBooksLayout.decode(
        prefs.getString(_allTimeLayoutKey),
        TopBooksLayout.standardAllTime,
      ),
    );
    await prefs.remove(_oldLayoutKey);
    await _reconcile();
  }

  /// Makes each year's #1 and Wrapped's pick agree, after a load or a
  /// replace: a pick with no list starts one, and a list's #1 is the pick.
  Future<void> _reconcile() async {
    final recap = RecapStore.instance;
    final next = {...lists.value};
    for (final MapEntry(key: year, value: id) in recap.bookOfYearPicks.entries) {
      next.putIfAbsent(yearKey(year), () => [id]);
    }
    if (next.length != lists.value.length) await _write(next);
    final picks = {
      for (final e in lists.value.entries)
        ?int.tryParse(e.key): e.value.first,
    };
    if (!mapEquals(picks, recap.bookOfYearPicks)) {
      await recap.replaceBookOfYearPicks(picks);
    }
  }

  /// Names [bookId] [year]'s book of the year, from Wrapped: it moves to #1
  /// and the rest move down, the last falling off a full list.
  Future<void> setBookOfYear(int year, int bookId) {
    final key = yearKey(year);
    return setList(key, [
      bookId,
      ...listFor(key).where((id) => id != bookId),
    ].take(TopBooksLayout.maxCount).toList());
  }

  static (String, List<int>)? _parse(String entry) {
    final colon = entry.indexOf(':');
    if (colon <= 0) return null;
    final ids = [
      for (final s in entry.substring(colon + 1).split(','))
        ?int.tryParse(s),
    ];
    return ids.isEmpty ? null : (entry.substring(0, colon), ids);
  }

  List<int> listFor(String key) => lists.value[key] ?? const [];

  /// Sets one list, best first. An empty one is removed. A year's first book
  /// becomes Wrapped's book of the year; an emptied year's pick is cleared.
  Future<void> setList(String key, List<int> ids) async {
    await _write({...lists.value, key: ids});
    final year = int.tryParse(key);
    if (year == null) return;
    final recap = RecapStore.instance;
    final picks = {...recap.bookOfYearPicks}..remove(year);
    if (ids.isNotEmpty) picks[year] = ids.first;
    if (!mapEquals(picks, recap.bookOfYearPicks)) {
      await recap.replaceBookOfYearPicks(picks);
    }
  }

  /// Replaces every list at once — a restore's or the demo's, or none when
  /// the books they pointed at are gone. Wrapped's picks are brought into
  /// line, as on a load.
  Future<void> replaceAll(Map<String, List<int>> next) async {
    await _write(next);
    await _reconcile();
  }

  Future<void> _write(Map<String, List<int>> next) async {
    final kept = {
      for (final e in next.entries)
        if (e.value.isNotEmpty) e.key: List<int>.unmodifiable(e.value),
    };
    final prefs = await SharedPreferences.getInstance();
    if (kept.isEmpty) {
      await prefs.remove(_listsKey);
    } else {
      await prefs.setStringList(_listsKey, [
        for (final e in kept.entries) '${e.key}:${e.value.join(',')}',
      ]);
    }
    lists.value = kept;
  }

  /// Sets the layout for [key]'s kind of list — every year's, or all
  /// time's.
  Future<void> setLayout(String key, TopBooksLayout next) async {
    final isAllTime = key == allTime;
    layouts.value = isAllTime
        ? (year: layouts.value.year, allTime: next)
        : (year: next, allTime: layouts.value.allTime);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      isAllTime ? _allTimeLayoutKey : _yearLayoutKey,
      next.encode(),
    );
  }
}
