import 'package:shared_preferences/shared_preferences.dart';

/// How the reader last set up a share image, so the next one opens the same
/// way: the format, the sticker style, and the details turned off. Kept as the
/// share page's own ids; an id it no longer knows falls back to its default.
class ShareDefaults {
  final String? format;
  final String? stickerStyle;
  final Set<String> hidden;

  const ShareDefaults({
    this.format,
    this.stickerStyle,
    this.hidden = const {},
  });
}

abstract final class SharePrefs {
  static const _format = 'shareFormat';
  static const _sticker = 'shareStickerStyle';
  static const _hidden = 'shareHiddenDetails';

  static Future<ShareDefaults> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ShareDefaults(
      format: prefs.getString(_format),
      stickerStyle: prefs.getString(_sticker),
      hidden: {...?prefs.getStringList(_hidden)},
    );
  }

  static Future<void> saveFormat(String id) async =>
      (await SharedPreferences.getInstance()).setString(_format, id);

  static Future<void> saveStickerStyle(String id) async =>
      (await SharedPreferences.getInstance()).setString(_sticker, id);

  static Future<void> saveHidden(Set<String> ids) async =>
      (await SharedPreferences.getInstance()).setStringList(
        _hidden,
        ids.toList(),
      );
}
