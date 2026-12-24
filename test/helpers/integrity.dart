import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/domain/read_history.dart';

import 'db_dump.dart';

/// Everything wrong between the library's books, reads and sessions.
Future<List<String>> readProblems() async {
  final library = await dumpLibrary();
  return [
    for (final book in library['books']!)
      ...ReadIntegrity.check(
        book,
        await ReadRepository().getReads(book['id']! as int),
        [
          for (final s in library['sessions']!)
            if (s['book_id'] == book['id'])
              (id: s['id']! as int, readId: s['read_id'] as int?),
        ],
      ),
  ];
}
