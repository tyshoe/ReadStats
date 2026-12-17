import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The reader's font with its real bold weights, for an image that leaves
/// the app.
///
/// The app's theme has only the regular weight of a font, and draws anything
/// bolder by thickening it, which looks smeared at the size of a share image.
/// google_fonts keeps each weight as a family of its own, so no style can
/// move between them by `fontWeight` alone: this gathers the weights the
/// cards use into one family that can.
abstract final class ShareFont {
  /// A weight in between takes the nearest of these.
  static const _weights = [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w700,
    FontWeight.w800,
  ];

  static final Map<String, Future<String?>> _families = {};

  /// The family for [font], one of the app's Google Fonts, fetched the first
  /// time and kept on the phone after. Null when its bolds can't be had —
  /// offline, the first time — and the theme's font has to do.
  static Future<String?> load(String font) async {
    final family = await (_families[font] ??= _load(font));
    // Worth another try the next time the page opens.
    if (family == null) _families.remove(font);
    return family;
  }

  static Future<String?> _load(String font) async {
    try {
      final styles = [
        for (final w in _weights) GoogleFonts.getFont(font, fontWeight: w),
        // For a review.
        GoogleFonts.getFont(
          font,
          fontWeight: FontWeight.w500,
          fontStyle: FontStyle.italic,
        ),
      ];
      await GoogleFonts.pendingFonts();

      final loader = FontLoader('Share $font');
      // A font without a weight gives the same family for two of them.
      for (final name in {for (final s in styles) s.fontFamily!}) {
        final bytes = await _read(name);
        if (bytes == null) return null;
        loader.addFont(Future.value(bytes));
      }
      await loader.load();
      return 'Share $font';
    } catch (_) {
      return null;
    }
  }

  /// The file google_fonts keeps for the family [name]: `Roboto_700_<hash>.ttf`.
  static Future<ByteData?> _read(String name) async {
    final dir = await getApplicationSupportDirectory();
    // It writes a font it has just fetched without waiting for it.
    for (var i = 0; i < 10; i++) {
      for (final file in dir.listSync().whereType<File>()) {
        final base = p.basename(file.path);
        if (!base.startsWith('${name}_') || !base.endsWith('.ttf')) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) return ByteData.sublistView(bytes);
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return null;
  }
}
