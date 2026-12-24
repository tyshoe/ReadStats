import 'package:read_stats/data/database/database_helper.dart';
import 'package:sqflite/sqflite.dart';

/// Every row of every table, by table name and in primary key order, for
/// comparing a whole library before and after something. The app's own
/// library, or [of] another database.
Future<Map<String, List<Map<String, Object?>>>> dumpLibrary({
  Database? of,
}) async {
  final db = of ?? await DatabaseHelper().database;
  final tables = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND name NOT LIKE 'sqlite_%' AND name <> 'android_metadata' "
    'ORDER BY name',
  );
  final dump = <String, List<Map<String, Object?>>>{};
  for (final table in tables) {
    final name = table['name'] as String;
    final keys = [
      for (final c in await db.rawQuery('PRAGMA table_info($name)'))
        if (c['pk'] != 0) c['name'],
    ];
    dump[name] = await db.query(name, orderBy: keys.join(', '));
  }
  return dump;
}
