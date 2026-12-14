import 'package:shared_preferences/shared_preferences.dart';

/// The reader's last few Open Library searches, newest first, kept on the
/// device only so the search screen can offer them again.
abstract final class RecentSearchesService {
  static const _key = 'recent_book_searches';
  static const _max = 8;

  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? const [];
  }

  /// Puts [query] first, dropping an earlier copy of it (any case) and
  /// the oldest past [_max]. Returns the new list.
  static Future<List<String>> add(String query) async {
    final text = query.trim();
    if (text.isEmpty) return load();
    final lower = text.toLowerCase();
    final list = [
      text,
      for (final q in await load())
        if (q.toLowerCase() != lower) q,
    ].take(_max).toList();
    await _save(list);
    return list;
  }

  static Future<List<String>> remove(String query) async {
    final list = [
      for (final q in await load())
        if (q != query) q,
    ];
    await _save(list);
    return list;
  }

  static Future<void> clear() => _save(const []);

  static Future<void> _save(List<String> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, list);
  }
}
