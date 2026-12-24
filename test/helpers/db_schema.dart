import 'package:sqflite/sqflite.dart';

/// [db]'s tables, columns, foreign keys and indexes as text, sorted: two
/// databases with the same text hold the same things, whatever order their
/// columns were added in.
Future<String> describeSchema(Database db) async {
  final out = StringBuffer();
  final tables = await db.rawQuery(
    "SELECT name, sql FROM sqlite_master WHERE type = 'table' "
    "AND name NOT LIKE 'sqlite_%' AND name <> 'android_metadata' "
    'ORDER BY name',
  );
  for (final table in tables) {
    final name = table['name'] as String;
    final counted = (table['sql'] as String).contains('AUTOINCREMENT');
    out.writeln('table $name${counted ? ' (autoincrement)' : ''}');

    final lines = <String>[
      for (final c in await db.rawQuery('PRAGMA table_info($name)'))
        [
          '  column ${c['name']} ${c['type']}',
          if (c['notnull'] == 1) 'not null',
          if (c['dflt_value'] != null) 'default ${c['dflt_value']}',
          if (c['pk'] != 0) 'primary key ${c['pk']}',
        ].join(' '),
      for (final f in await db.rawQuery('PRAGMA foreign_key_list($name)'))
        '  foreign key ${f['from']} -> ${f['table']}(${f['to']}) '
            'on delete ${f['on_delete']} on update ${f['on_update']}',
    ];
    for (final i in await db.rawQuery('PRAGMA index_list($name)')) {
      // A primary key's own index is covered by its columns. A UNIQUE rule's
      // is named by SQLite, so only what it covers counts.
      if (i['origin'] == 'pk') continue;
      final columns = [
        for (final c in await db.rawQuery('PRAGMA index_xinfo(${i['name']})'))
          if (c['key'] == 1)
            c['coll'] == 'BINARY' ? c['name'] : '${c['name']} ${c['coll']}',
      ].join(', ');
      lines.add(i['origin'] == 'u'
          ? '  unique ($columns)'
          : '  index ${i['name']} ($columns)'
              '${i['unique'] == 1 ? ' unique' : ''}');
    }
    (lines..sort()).forEach(out.writeln);
  }
  return out.toString();
}
