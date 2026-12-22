import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:read_stats/app_config.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The notes to readers ([AppNote]): where they come from, and which have
/// been read.
///
/// Each release carries a copy of `news/`, so its own update note shows as
/// soon as the app has updated, offline too. Notes posted between releases
/// come from the repo's `news` branch, which `tool/publish_news.dart` writes:
/// a plain download like the community totals, sending nothing about the
/// reader. Whichever copy changed last is used.
///
/// Debug builds only read the copy in the repo, drafts included, so a note
/// can be seen before it is published.
class NewsService extends ChangeNotifier {
  NewsService._();
  static final NewsService instance = NewsService._();

  static const _url =
      'https://raw.githubusercontent.com/tyshoe/ReadStats/news/';
  static const _assets = 'news/';

  static const _etagKey = 'newsEtag';
  static const _sinceKey = 'newsSince';
  static const _sinceVersionKey = 'newsSinceVersion';
  static const _readKey = 'newsRead';
  static const _announcedKey = 'newsAnnounced';
  static const _announceKey = 'newsAnnounce';

  static const _minInterval = Duration(hours: 1);

  late SharedPreferences _prefs;
  Directory? _folder;
  Set<String> _bundled = const {};
  Set<String> _downloaded = {};
  NewsFeed? _feed;
  Set<String> _read = {};
  Set<String> _announced = {};

  /// Notes older than this were here before the reader was, so they are
  /// never new to them. Updates go by [_sinceVersion] instead: a store can
  /// take days to deliver one, so a reader may join after its date and still
  /// be on the release before.
  DateTime _since = DateTime(0);
  String _sinceVersion = '0';

  bool _refreshing = false;
  DateTime? _checkedAt;

  /// Whether a new note is shown as the app opens. It is in the list and
  /// marked unread either way.
  bool get announces => _prefs.getBool(_announceKey) ?? true;

  Future<void> setAnnounces(bool value) async {
    await _prefs.setBool(_announceKey, value);
    notifyListeners();
  }

  /// Every note meant for this reader, newest first.
  List<AppNote> get notes {
    final now = DateTime.now();
    return [
      for (final note in _feed?.notes ?? const <AppNote>[])
        if ((!note.draft || kDebugMode) &&
            note.isFor(
              version: AppConfig.version,
              platform: Platform.isIOS ? 'ios' : 'android',
              now: now,
            ))
          note,
    ];
  }

  /// The update What's New shows whole.
  AppNote? get latestUpdate =>
      notes.where((n) => n.version != null).firstOrNull;

  bool isUnread(AppNote note) =>
      !_read.contains(note.id) &&
      switch (note.version) {
        final version? => AppNote.compareVersions(version, _sinceVersion) > 0,
        null => !note.date.isBefore(_since),
      } &&
      !note.isOver(DateTime.now());

  bool get hasUnread => notes.any(isUnread);

  /// The note to show as the app opens, once each: the newest not yet shown
  /// that asks to be. Of the updates only the latest such one, however many
  /// versions were skipped.
  AppNote? get toAnnounce {
    if (!announces) return null;
    final all = notes.where((n) => n.announce);
    final latest = all.where((n) => n.kind == NoteKind.update).firstOrNull;
    return all
        .where(
          (n) =>
              isUnread(n) &&
              !_announced.contains(n.id) &&
              (n.kind != NoteKind.update || n == latest),
        )
        .firstOrNull;
  }

  /// Reads the notes already on the device. [existingReader] is false the
  /// first time the app is ever opened, when nothing in it is news.
  Future<void> load({required bool existingReader}) async {
    _prefs = await SharedPreferences.getInstance();
    _read = {...?_prefs.getStringList(_readKey)};
    _announced = {...?_prefs.getStringList(_announcedKey)};
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _bundled = {
        for (final asset in manifest.listAssets())
          if (asset.startsWith('${_assets}images/')) p.posix.basename(asset),
      };
      // Not through the cache, so a hot restart shows an edited note.
      _feed = _parse(
        await rootBundle.loadString('${_assets}news.json', cache: false),
      );
      if (!kDebugMode) await _loadDownloaded();
    } catch (e) {
      debugPrint('Notes unavailable: $e');
    }
    final since = DateTime.tryParse(_prefs.getString(_sinceKey) ?? '');
    final sinceVersion = _prefs.getString(_sinceVersionKey);
    if (since == null || sinceVersion == null) {
      await _startFrom(existingReader);
    } else {
      _since = since;
      _sinceVersion = sinceVersion;
    }
    notifyListeners();
  }

  /// A new reader hears of notes from tomorrow on, and of updates after the
  /// one they start with. Someone who had the app before it had notes starts
  /// with their latest update's.
  Future<void> _startFrom(bool existingReader) async {
    final today = DateTime.now();
    if (existingReader) {
      final updates = notes.where((n) => n.version != null).toList();
      _since = updates.firstOrNull?.date ?? today;
      _sinceVersion = updates.elementAtOrNull(1)?.version ?? '0';
    } else {
      _since = DateTime(today.year, today.month, today.day + 1);
      _sinceVersion = AppConfig.version;
    }
    await _prefs.setString(_sinceKey, DateFormat('yyyy-MM-dd').format(_since));
    await _prefs.setString(_sinceVersionKey, _sinceVersion);
  }

  Future<void> _loadDownloaded() async {
    final folder = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'news'),
    );
    _folder = await folder.create(recursive: true);
    _downloaded = {
      await for (final file in folder.list())
        if (!file.path.endsWith('.json') && !file.path.endsWith('.part'))
          p.basename(file.path),
    };
    final file = File(p.join(folder.path, 'news.json'));
    if (!await file.exists()) return;
    final feed = _parse(await file.readAsString());
    final current = _feed;
    if (feed != null &&
        (current == null || feed.updated.isAfter(current.updated))) {
      _feed = feed;
    }
  }

  NewsFeed? _parse(String body) {
    try {
      return NewsFeed.fromJson(jsonDecode(body));
    } catch (_) {
      return null;
    }
  }

  /// Looks for notes posted since, pictures first, so one never shows up
  /// without them. Nothing pops up when they land: they are there for the
  /// next look at [toAnnounce], as the app opens.
  Future<void> refresh() async {
    final folder = _folder;
    if (kDebugMode || _refreshing || folder == null) return;
    final checkedAt = _checkedAt;
    if (checkedAt != null &&
        DateTime.now().difference(checkedAt) < _minInterval) {
      return;
    }
    _refreshing = true;
    final client = http.Client();
    try {
      final file = File(p.join(folder.path, 'news.json'));
      final etag = await file.exists() ? _prefs.getString(_etagKey) : null;
      final response = await client
          .get(Uri.parse('${_url}news.json'), headers: {'If-None-Match': ?etag})
          .timeout(const Duration(seconds: 10));
      _checkedAt = DateTime.now();
      if (response.statusCode != 200) return; // 304: still current.
      final body = utf8.decode(response.bodyBytes);
      final feed = _parse(body);
      if (feed == null) return;

      final wanted = {
        for (final note in feed.notes)
          for (final picture in note.allPictures) ...picture.files,
      };
      for (final name in wanted) {
        if (_bundled.contains(name) || _downloaded.contains(name)) continue;
        await _download(client, folder, name);
      }

      await _replace(file, utf8.encode(body));
      final newEtag = response.headers['etag'];
      newEtag == null
          ? await _prefs.remove(_etagKey)
          : await _prefs.setString(_etagKey, newEtag);

      final current = _feed;
      if (current == null || feed.updated.isAfter(current.updated)) {
        _feed = feed;
        notifyListeners();
      }
      for (final name in _downloaded.difference(wanted)) {
        await File(p.join(folder.path, name)).delete();
        _downloaded.remove(name);
      }
    } catch (e) {
      // Offline or blocked: keep what there is and try again next time.
      debugPrint('Notes not refreshed: $e');
    } finally {
      client.close();
      _refreshing = false;
    }
  }

  Future<void> _download(
    http.Client client,
    Directory folder,
    String name,
  ) async {
    final response = await client
        .get(Uri.parse('${_url}images/$name'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw HttpException('$name: ${response.statusCode}');
    }
    await _replace(File(p.join(folder.path, name)), response.bodyBytes);
    _downloaded.add(name);
  }

  /// Written beside [file] and moved over it, so closing the app halfway
  /// can't leave half a file.
  Future<void> _replace(File file, List<int> bytes) async {
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
  }

  /// The downloaded copy of a picture, or null for one built into the app.
  File? pictureFile(String name) {
    final folder = _folder;
    if (folder == null || !_downloaded.contains(name)) return null;
    return File(p.join(folder.path, name));
  }

  static String pictureAsset(String name) => '${_assets}images/$name';

  Future<void> markRead(Iterable<AppNote> notes) async {
    final before = _read.length;
    _read.addAll([for (final note in notes) note.id]);
    if (_read.length == before) return;
    await _prefs.setStringList(_readKey, _read.toList());
    notifyListeners();
  }

  Future<void> markAnnounced(AppNote note) async {
    if (!_announced.add(note.id)) return;
    await _prefs.setStringList(_announcedKey, _announced.toList());
  }
}
