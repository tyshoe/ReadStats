// Checks the notes to readers in news/, and publishes them.
//
//   dart run tool/publish_news.dart             check only
//   dart run tool/publish_news.dart --publish   check, then send them out
//
// Publishing replaces the one commit on the repo's `news` branch, which apps
// download (see lib/data/services/news_service.dart); `main` isn't touched.
// Drafts are left out. Readers get a note the next time they open the app
// after it has been downloaded.
import 'dart:convert';
import 'dart:io';

import 'package:read_stats/data/models/app_note.dart';

const _maxPictureBytes = 300 * 1024;

Future<void> main(List<String> args) async {
  final file = File('news/news.json');
  final Object? json;
  try {
    json = jsonDecode(await file.readAsString());
  } catch (e) {
    _fail(['news/news.json: $e']);
  }

  final problems = await _check(json);
  if (problems.isNotEmpty) _fail(problems);

  final feed = json as Map<String, dynamic>;
  final notes = feed['notes'] as List;
  final live = [
    for (final note in notes)
      if ((note as Map)['draft'] != true) note,
  ];
  stdout.writeln(
    '${notes.length} notes are fine'
    '${live.length < notes.length ? ' (${notes.length - live.length} draft)' : ''}.',
  );
  if (!args.contains('--publish')) return;

  // Marks this copy as the latest, here too: the next release carries it.
  final updated = DateTime.now().toUtc().toIso8601String();
  final source = await file.readAsString();
  await file.writeAsString(
    source.replaceFirst(
      RegExp(r'"updated":\s*"[^"]*"'),
      '"updated": "$updated"',
    ),
  );

  final remote = (await _git(['remote', 'get-url', 'origin'])).trim();
  final folder = await Directory.systemTemp.createTemp('readstats_news');
  try {
    await File('${folder.path}/news.json').writeAsString(
      const JsonEncoder.withIndent(
        ' ',
      ).convert({...feed, 'updated': updated, 'notes': live}),
    );
    final images = await Directory('${folder.path}/images').create();
    for (final name in _pictures(live)) {
      await File('news/images/$name').copy('${images.path}/$name');
    }
    await _git(['init', '-q', '-b', 'news'], folder);
    // Pictures and text exactly as they are here.
    await _git(['config', 'core.autocrlf', 'false'], folder);
    await _git(['add', '.'], folder);
    await _git(['commit', '-q', '-m', 'Publish notes'], folder);
    await _git(['push', '-f', remote, 'news'], folder);
  } finally {
    await folder.delete(recursive: true);
  }
  stdout.writeln('Published ${live.length} notes.');
}

/// Everything the app would skip or show badly. It reads notes forgivingly,
/// so a mistake there is silent; here it is said.
Future<List<String>> _check(Object? json) async {
  final problems = <String>[];
  if (json is! Map || json['notes'] is! List) return ['No list of notes.'];
  if (NewsFeed.fromJson(json) == null) problems.add('"updated" is not a date.');

  Future<Set<String?>> names(String file, String pattern) async => {
    for (final m in RegExp(
      pattern,
      multiLine: true,
    ).allMatches(await File('lib/ui/pages/news/$file').readAsString()))
      m[1],
  };
  final icons = await names('note_icons.dart', r"^  '(\w+)': \w*Icons\.");
  final destinations = await names(
    'note_destinations.dart',
    r"^  '(\w+)': (?:const )?NoteDestination\.",
  );
  final ids = <String>{};

  for (final raw in json['notes'] as List) {
    final note = AppNote.fromJson(raw);
    final name = raw is Map ? raw['id'] ?? raw['title'] ?? '?' : '?';
    void problem(String text) => problems.add('$name: $text');
    if (raw is! Map || note == null) {
      problem('needs an id, title, summary and date');
      continue;
    }
    if (!ids.add(note.id)) problem('its id is used twice');
    if (!NoteKind.values.asNameMap().containsKey(raw['kind'])) {
      problem('unknown kind "${raw['kind']}"');
    }
    if ((note.kind == NoteKind.update) != (note.version != null)) {
      problem('update notes, and only they, need a "version"');
    }
    if (_count(raw['pictures']) != note.pictures.length) {
      problem('a picture in "pictures" is incomplete');
    }
    if (note.pictures.length > 3) problem('more than three pictures on top');
    if (raw['button'] != null && note.button == null) {
      problem('its button is incomplete');
    }
    if (note.hasPage && note.button != null) {
      problem('has blocks, so its button never shows; use a button block');
    }

    for (final version in {note.version, note.minVersion, note.maxVersion}) {
      if (version != null && !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version)) {
        problem('version "$version" should look like 1.4.0');
      }
    }

    final show = raw['show'];
    if (show is Map) {
      for (final key in show.keys) {
        const known = {
          'from',
          'until',
          'minVersion',
          'maxVersion',
          'platform',
          'announce',
        };
        if (!known.contains(key)) problem('unknown "show" setting "$key"');
      }
      if (show['from'] != null && note.from == null) problem('bad "from"');
      if (show['until'] != null && note.until == null) problem('bad "until"');
      if (!const {null, 'android', 'ios'}.contains(note.platform)) {
        problem('platform should be android or ios');
      }
    }

    if (show is Map && show['announce'] != null && show['announce'] is! bool) {
      problem('"announce" should be true or false');
    }
    if (note.pictures.length > 1 && note.pictures.any((p) => !p.isScreen)) {
      problem('its top pictures are fanned as phones, so use whole screens');
    }

    // The rows that are open are kept by title.
    final titles = <String>{};
    final blocks = raw['blocks'];
    for (final (i, block) in (blocks is List ? blocks : const []).indexed) {
      final parsed = NoteBlock.fromJson(block);
      if (parsed == null) {
        problem('block ${i + 1} can’t be read: ${jsonEncode(block)}');
      }
      if (block is! Map) continue;
      if (parsed is NoteItem) {
        void wrong(String text) => problem('${parsed.title}: $text');
        if (!titles.add(parsed.title)) wrong('is there twice');
        if (!icons.contains(parsed.icon)) {
          wrong('no icon called "${parsed.icon}"');
        }
        if (parsed.open != null && !destinations.contains(parsed.open)) {
          wrong('nowhere called "${parsed.open}" to open');
        }
        for (final key in ['before', 'now']) {
          final picture = NotePicture.fromJson(block[key]);
          if (block[key] == null) continue;
          if (picture == null) {
            wrong('its "$key" is incomplete');
            continue;
          }
          if (picture.caption == null) wrong('its "$key" needs a caption');
          if (_count((block[key] as Map)['dots']) != picture.dots.length) {
            wrong('a dot in "$key" can’t be read');
          }
        }
        if (block['before'] != null && parsed.now == null) {
          wrong('has a "before" without a "now"');
        }
        if (parsed.before case final before?) {
          if (before.dots.isNotEmpty) wrong('dots go on "now" only');
          if (before.isScreen != parsed.now!.isScreen) {
            wrong('compares a screen with a part of one');
          }
        }
        if (!const {null, 'bottom'}.contains(block['show'])) {
          wrong('"show" can only be bottom');
        }
      }
      if (parsed case NoteItem(:final label) || NoteList(:final label)
          when note.version != null && label == null) {
        problem('block ${i + 1} needs a "label": new, changed or fixed');
      }
    }

    for (final picture in note.allPictures.expand((p) => p.files).toSet()) {
      final file = File('news/images/$picture');
      if (!await file.exists()) {
        problem('news/images/$picture is missing');
      } else if (await file.length() > _maxPictureBytes) {
        problem('news/images/$picture is over 300 KB');
      }
    }
  }
  return problems;
}

int _count(Object? list) => list is List ? list.length : 0;

Set<String> _pictures(List<Object?> notes) => {
  for (final note in notes)
    ...?AppNote.fromJson(note)?.allPictures.expand((p) => p.files),
};

Future<String> _git(List<String> args, [Directory? folder]) async {
  final result = await Process.run('git', args, workingDirectory: folder?.path);
  if (result.exitCode != 0) {
    _fail(['git ${args.first} failed: ${result.stderr}']);
  }
  return result.stdout as String;
}

Never _fail(List<String> problems) {
  problems.forEach(stderr.writeln);
  stderr.writeln('Nothing was published.');
  exit(1);
}
