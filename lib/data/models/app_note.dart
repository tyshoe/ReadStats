/// A note to readers — what an update brought, a holiday greeting, a
/// thank-you, a survey — as written in `news/news.json`.
///
/// One shape covers every kind: a note without [blocks] is told whole in the
/// sheet that announces it, and one with them opens a page of its own. No
/// Flutter imports here, so `tool/publish_news.dart` checks notes with the
/// same code that reads them in the app.
class AppNote {
  /// Never reused or changed once published: it is how the app remembers
  /// what has been read. `update-1.4.0`, `holidays-2026`.
  final String id;
  final NoteKind kind;

  /// The release an update note is about, as "1.4.0"; it is listed by it, and
  /// waits for the reader to have it unless [minVersion] says otherwise.
  final String? version;

  /// "What’s new in 1.4.0" when an update note is written without one.
  final String title;

  /// The line under the title, in the sheet and in the list.
  final String summary;
  final DateTime date;

  /// The top of the sheet: one picture across it, or three phone screenshots
  /// fanned out, the first in front.
  final List<NotePicture> pictures;

  /// What a note without [blocks] offers besides closing it.
  final NoteButton? button;
  final List<NoteBlock> blocks;

  /// Who sees it and when. [from] holds a note back; after [until] it is no
  /// longer announced but stays in the list.
  final DateTime? from;
  final DateTime? until;
  final String? minVersion;
  final String? maxVersion;

  /// `android` or `ios`; both when null.
  final String? platform;

  /// Whether its sheet shows as the app opens; otherwise it is only marked
  /// unread. For an update, the ones worth stopping for: x.y.0 releases, and
  /// any other that says so.
  final bool announce;

  /// Only in debug builds, and left out when the notes are published.
  final bool draft;

  const AppNote({
    required this.id,
    required this.kind,
    this.version,
    required this.title,
    required this.summary,
    required this.date,
    this.pictures = const [],
    this.button,
    this.blocks = const [],
    this.from,
    this.until,
    this.minVersion,
    this.maxVersion,
    this.platform,
    this.announce = true,
    this.draft = false,
  });

  bool get hasPage => blocks.isNotEmpty;

  /// Every picture the note shows, wherever it is.
  Iterable<NotePicture> get allPictures => [
    ...pictures,
    for (final block in blocks)
      ...switch (block) {
        NoteItem(:final before, :final now) => [?before, ?now],
        _ => const <NotePicture>[],
      },
  ];

  Iterable<NoteItem> get items => blocks.whereType<NoteItem>();

  /// Whether a reader on [version] and [platform] is meant to have it yet.
  bool isFor({
    required String version,
    required String platform,
    required DateTime now,
  }) {
    if (this.platform != null && this.platform != platform) return false;
    if (from != null && now.isBefore(from!)) return false;
    if (minVersion != null && compareVersions(version, minVersion!) < 0) {
      return false;
    }
    if (maxVersion != null && compareVersions(version, maxVersion!) > 0) {
      return false;
    }
    return true;
  }

  /// Past the last day it should be announced on.
  bool isOver(DateTime now) =>
      until != null &&
      !now.isBefore(DateTime(until!.year, until!.month, until!.day + 1));

  /// "1.10.0" comes after "1.9.2".
  static int compareVersions(String a, String b) {
    List<int> parts(String v) => [
      for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? 0,
    ];
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
      if (d != 0) return d;
    }
    return 0;
  }

  /// Null when anything a note can't do without is missing or malformed.
  static AppNote? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = _text(json['id']);
    final version = _text(json['version']);
    final title =
        _text(json['title']) ??
        (version == null ? null : 'What’s new in $version');
    final summary = _text(json['summary']);
    final date = _date(json['date']);
    if (id == null || title == null || summary == null || date == null) {
      return null;
    }
    final show = json['show'] is Map ? json['show'] as Map : const {};
    return AppNote(
      id: id,
      kind: NoteKind.values.asNameMap()[json['kind']] ?? NoteKind.note,
      version: version,
      title: title,
      summary: summary,
      date: date,
      pictures: _all(json['pictures'], NotePicture.fromJson),
      button: NoteButton.fromJson(json['button']),
      blocks: _all(json['blocks'], NoteBlock.fromJson),
      from: _date(show['from']),
      until: _date(show['until']),
      minVersion: _text(show['minVersion']) ?? version,
      maxVersion: _text(show['maxVersion']),
      platform: _text(show['platform']),
      announce: show['announce'] is bool
          ? show['announce'] as bool
          : version == null || version.endsWith('.0'),
      draft: json['draft'] == true,
    );
  }
}

/// Picks the note's icon, and nothing else.
enum NoteKind { update, holiday, thanks, survey, note }

/// The whole of `news.json`: the notes, newest first, and when they were last
/// changed, so the app can tell its built-in copy from a downloaded one.
class NewsFeed {
  final DateTime updated;
  final List<AppNote> notes;

  const NewsFeed({required this.updated, required this.notes});

  /// Null for a file that can't be read. A single note that can't is skipped.
  static NewsFeed? fromJson(Object? json) {
    if (json is! Map || json['notes'] is! List) return null;
    final updated = _date(json['updated']);
    if (updated == null) return null;
    // By date, and as listed within a day.
    final notes = _all(json['notes'], AppNote.fromJson).indexed.toList()
      ..sort((a, b) {
        final byDate = b.$2.date.compareTo(a.$2.date);
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });
    return NewsFeed(
      updated: updated,
      notes: [for (final (_, note) in notes) note],
    );
  }
}

/// A picture in `news/images/`. Its file is never changed once published; a
/// new version takes a new name, since apps keep what they have downloaded.
class NotePicture {
  final String src;

  /// Shown instead of [src] in the dark theme.
  final String? srcDark;

  /// What it shows, for a screen reader.
  final String alt;

  /// Its shape (width over height), so nothing moves as it loads.
  final double aspect;
  final String? caption;

  /// Numbered marks over it, each explained underneath: for a redesign, where
  /// so much moved that the eye needs telling where to look.
  final List<NoteDot> dots;

  const NotePicture({
    required this.src,
    this.srcDark,
    required this.alt,
    required this.aspect,
    this.caption,
    this.dots = const [],
  });

  Iterable<String> get files => [src, ?srcDark];

  /// A whole phone screen, by its shape, and so shown in a phone; anything
  /// wider is one part of a screen, shown on its own.
  bool get isScreen => aspect < 0.6;

  static final _name = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

  static NotePicture? fromJson(Object? json) {
    if (json is! Map) return null;
    final src = _text(json['src']);
    final dark = _text(json['srcDark']);
    final alt = _text(json['alt']);
    final w = json['w'], h = json['h'];
    // A plain file name only: it is joined to a folder and a web address.
    if (src == null || !_name.hasMatch(src)) return null;
    if (dark != null && !_name.hasMatch(dark)) return null;
    if (alt == null || w is! num || h is! num || w <= 0 || h <= 0) return null;
    return NotePicture(
      src: src,
      srcDark: dark,
      alt: alt,
      aspect: w / h,
      caption: _text(json['caption']),
      dots: _all(json['dots'], NoteDot.fromJson),
    );
  }
}

/// A mark at [x] and [y] percent across and down a picture.
class NoteDot {
  final double x;
  final double y;
  final String text;

  const NoteDot({required this.x, required this.y, required this.text});

  static NoteDot? fromJson(Object? json) {
    if (json is! Map) return null;
    final x = json['x'], y = json['y'];
    final text = _text(json['text']);
    if (x is! num || y is! num || text == null) return null;
    if (x < 0 || x > 100 || y < 0 || y > 100) return null;
    return NoteDot(x: x.toDouble(), y: y.toDouble(), text: text);
  }
}

/// One piece of a note's page.
sealed class NoteBlock {
  const NoteBlock();

  /// Null for a type this version of the app doesn't know, which the page
  /// then goes without.
  static NoteBlock? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = _text(json['text']);
    switch (json['type']) {
      case 'heading':
        return text == null ? null : NoteHeading(text);
      case 'text':
        return text == null ? null : NoteText(text);
      case 'list':
        final items = _all(json['items'], _text);
        return items.isEmpty
            ? null
            : NoteList(items, label: NoteLabel.of(json['label']));
      case 'item':
        final title = _text(json['title']);
        if (title == null || text == null) return null;
        final now = NotePicture.fromJson(json['now']);
        return NoteItem(
          icon: _text(json['icon']) ?? '',
          title: title,
          text: text,
          label: NoteLabel.of(json['label']),
          before: now == null ? null : NotePicture.fromJson(json['before']),
          now: now,
          showBottom: json['show'] == 'bottom',
          points: _all(json['points'], _text),
          open: _text(json['open']),
        );
      case 'button':
        final button = NoteButton.fromJson(json);
        return button?.url == null ? null : NoteAction(button!);
      default:
        return null;
    }
  }
}

class NoteHeading extends NoteBlock {
  final String text;
  const NoteHeading(this.text);
}

class NoteText extends NoteBlock {
  final String text;
  const NoteText(this.text);
}

/// What kind of change something is, and what a note can be filtered by.
enum NoteLabel {
  /// Wasn't in the app before.
  added('new', 'New'),

  /// Works or looks different, or is somewhere else.
  changed('changed', 'Changed'),
  fixed('fixed', 'Fixed');

  /// As written in the JSON.
  final String key;
  final String word;

  const NoteLabel(this.key, this.word);

  static NoteLabel? of(Object? key) =>
      values.where((label) => label.key == key).firstOrNull;
}

/// Short lines with a bullet each: the fixes and small things.
class NoteList extends NoteBlock {
  final List<String> items;

  /// What all of them are.
  final NoteLabel? label;
  const NoteList(this.items, {this.label});
}

/// One thing an update brought: a row saying what it is, which opens to show
/// it. Items in a row share a card. A reader who opens none still knows what
/// the update was about.
class NoteItem extends NoteBlock {
  /// A name from `noteIcons`; a star for one it doesn't have.
  final String icon;
  final String title;

  /// One line, enough to decide whether to open it.
  final String text;
  final NoteLabel? label;

  /// How it was, where seeing that helps; never without [now].
  final NotePicture? before;

  /// How it is. Its dots tie numbers on it to the lines underneath.
  final NotePicture? now;

  /// The row cuts whole screens short at the top instead of the bottom, for a
  /// change low on them.
  final bool showBottom;

  /// What the picture doesn't say, a few words each.
  final List<String> points;

  /// Where in the app it is: a name from `noteDestinations`. Notes outlive
  /// screens, so one this version doesn't have gets no button.
  final String? open;

  /// Whether there is anything to open the row for.
  bool get hasMore => now != null || points.isNotEmpty || open != null;

  const NoteItem({
    required this.icon,
    required this.title,
    required this.text,
    this.label,
    this.before,
    this.now,
    this.showBottom = false,
    this.points = const [],
    this.open,
  });
}

class NoteAction extends NoteBlock {
  final NoteButton button;
  const NoteAction(this.button);
}

/// Goes to a web page, opened in the browser. Without one it only closes the
/// sheet it is on. For one of the app's own screens, see [NoteItem.open].
class NoteButton {
  final String label;
  final Uri? url;

  const NoteButton({required this.label, this.url});

  static NoteButton? fromJson(Object? json) {
    if (json is! Map) return null;
    final label = _text(json['label']);
    if (label == null) return null;
    final url = _text(json['url']);
    final uri = url == null ? null : Uri.tryParse(url);
    // A link that isn't a web page.
    if (url != null && (uri == null || uri.scheme != 'https')) return null;
    return NoteButton(label: label, url: uri);
  }
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

List<T> _all<T extends Object>(Object? json, T? Function(Object?) parse) => [
  if (json is List)
    for (final item in json) ?parse(item),
];
