import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// How the app writes the pictures it keeps — covers and the avatar: as
/// JPEG, never PNG.
///
/// A cover is a photo or painting, which PNG (lossless) barely compresses: a
/// 1000×1500 crop came out at 3–5 MB, where a JPEG at [quality] looks the
/// same at about 300 KB. Every stored picture is named `.jpg`, so this also
/// keeps the name honest.
abstract final class ImageFiles {
  /// High enough that a cover looks the same as its source at any size the
  /// app draws it; 95 cost 40% more for no visible difference.
  static const quality = 90;

  /// [image] as JPEG bytes. Encoded off the UI thread: a full cover takes a
  /// moment, which would otherwise freeze the screen.
  static Future<Uint8List> encodeJpeg(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) throw StateError('Could not read the image');
    final width = image.width, height = image.height;
    final rgba = data.buffer.asUint8List();
    return Isolate.run(() => img.encodeJpg(
          img.Image.fromBytes(
            width: width,
            height: height,
            bytes: rgba.buffer,
            numChannels: 4,
          ),
          quality: quality,
        ));
  }

  /// Rewrites every PNG in [dir] as a JPEG under the same name, and drops a
  /// `<id>_original.jpg` that is a byte-for-byte copy of its `<id>.jpg` (an
  /// earlier re-crop could leave one; it adds nothing a re-crop can't get
  /// from the cover itself). Returns how many files changed.
  ///
  /// Cheap when there is nothing to do — only each file's first bytes are
  /// read — so it runs at every launch and after a restore, which can bring
  /// back covers saved before this. Errors leave a file as it was.
  static Future<int> compact(Directory dir) async {
    if (!await dir.exists()) return 0;
    try {
      final changed = await Isolate.run(() => _compactSync(dir.path));
      if (kDebugMode && changed > 0) {
        debugPrint('ImageFiles: compacted $changed in ${dir.path}');
      }
      return changed;
    } catch (e) {
      if (kDebugMode) debugPrint('ImageFiles: compact failed: $e');
      return 0;
    }
  }

  static int _compactSync(String dirPath) {
    var changed = 0;
    final files = Directory(dirPath).listSync().whereType<File>().toList();

    for (final original in files.where(
        (f) => p.basename(f.path).endsWith('_original.jpg'))) {
      final cover = File(p.join(
          dirPath, p.basename(original.path).replaceAll('_original', '')));
      try {
        if (!cover.existsSync() ||
            cover.lengthSync() != original.lengthSync()) {
          continue;
        }
        if (listEquals(cover.readAsBytesSync(), original.readAsBytesSync())) {
          original.deleteSync();
          changed++;
        }
      } catch (_) {
        // Unreadable: leave it.
      }
    }

    for (final file in files) {
      if (!file.existsSync() || !_isPng(file)) continue;
      try {
        final before = file.lastModifiedSync();
        final decoded = img.decodePng(file.readAsBytesSync());
        if (decoded == null) continue;
        final jpeg = img.encodeJpg(decoded, quality: quality);
        final temp = File('${file.path}.tmp')..writeAsBytesSync(jpeg, flush: true);
        // Something wrote the file meanwhile (a restore): keep theirs.
        if (file.lastModifiedSync() != before) {
          temp.deleteSync();
          continue;
        }
        temp.renameSync(file.path);
        changed++;
      } catch (_) {
        // Not a PNG after all, or unreadable: leave it.
      }
    }
    return changed;
  }

  static bool _isPng(File file) {
    RandomAccessFile? raf;
    try {
      raf = file.openSync();
      final head = raf.readSync(8);
      return head.length == 8 &&
          head[0] == 0x89 &&
          head[1] == 0x50 &&
          head[2] == 0x4E &&
          head[3] == 0x47;
    } catch (_) {
      return false;
    } finally {
      raf?.closeSync();
    }
  }
}
