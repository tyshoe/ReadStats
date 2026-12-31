part of 'import_export_service.dart';

/// Reading a StoryGraph library export into ReadStats books.
extension _StoryGraphImport on ImportExportService {
  /// The books of a StoryGraph export, as import candidates (see
  /// [ImportFromApps.readImport]).
  List<ImportCandidate> _storyGraphCandidates(String csvString) {
    final rows = const CsvToListConverter(eol: '\n', shouldParseNumbers: false)
        .convert(
          // A byte order mark or Windows line endings would end up in the first
          // and last column names.
          csvString.replaceFirst('\uFEFF', '').replaceAll('\r\n', '\n'),
        );
    if (rows.isEmpty) return const [];

    final header = [for (final cell in rows.first) cell.toString().trim()];
    if (!StoryGraphRow.requiredColumns.every(header.contains)) {
      throw const ImportFileException(
        'Not a StoryGraph export. In StoryGraph, use Manage Account → '
        'Export StoryGraph Library, and pick the .csv it makes.',
      );
    }

    final today = DateTime.now();
    final candidates = <ImportCandidate>[];
    for (final row in rows.skip(1)) {
      try {
        final parsed = StoryGraphRow.parse({
          for (var i = 0; i < header.length && i < row.length; i++)
            header[i]: row[i].toString(),
        }, today: today);
        if (parsed == null) continue;
        candidates.add(
          ImportCandidate(
            book: parsed.book,
            readCount: parsed.readCount,
            tags: parsed.tags,
          ),
        );
      } catch (e) {
        if (kDebugMode) print('Skipping StoryGraph row: $e');
      }
    }
    return candidates;
  }
}
