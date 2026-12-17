import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// A place a share image can be sent straight to: an app, or one part of it.
/// [name] is the id the native side and analytics use.
///
/// Listed in the order the buttons are shown: Messages, then Instagram's and
/// Facebook's together, the other ways to send it to someone, and last the
/// public feeds.
enum ShareTarget {
  messages('Messages'),
  instagramMessage('IG Message'),
  instagramStories('IG Stories'),
  facebook('Facebook'),
  messenger('Messenger'),
  whatsapp('WhatsApp'),
  snapchat('Snapchat'),
  discord('Discord'),
  threads('Threads'),
  x('X'),
  linkedin('LinkedIn');

  const ShareTarget(this.label);

  final String label;
}

/// Hands a share image to one app, or to the clipboard.
///
/// Android can aim an image at any installed app that accepts one. iOS has no
/// such route without an account with each platform, so only Messages is
/// offered there; the other apps are in the system share sheet.
abstract final class ShareTargetsService {
  static const _channel = MethodChannel('com.tyshoe.readstats/share_targets');

  /// The folder Android's file provider serves (`share_image_paths.xml`).
  static const _folder = 'share_images';

  /// The apps on this device that take an image.
  static Future<List<ShareTarget>> available() async {
    try {
      final ids = await _channel.invokeListMethod<String>('available') ?? [];
      return [
        for (final t in ShareTarget.values)
          if (ids.contains(t.name)) t,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Opens [target] with the image at [path] and [text] beside it, where the
  /// app takes text. False if it couldn't be opened.
  static Future<bool> send(
    ShareTarget target, {
    required String path,
    required String text,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('send', {
            'target': target.name,
            'path': path,
            'text': text,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> copyImage(String path) async {
    try {
      return await _channel.invokeMethod<bool>('copy', {'path': path}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Writes a share image where other apps can read it. Each gets its own
  /// file: Android's clipboard holds a link to the image rather than a copy,
  /// so a later share must not replace it. Files over a day old are cleared.
  static Future<String> writeImage(
    Uint8List bytes, {
    required String name,
  }) async {
    final temp = await getTemporaryDirectory();
    final folder = Directory('${temp.path}/$_folder');
    await folder.create(recursive: true);
    final now = DateTime.now();
    try {
      await for (final f in folder.list()) {
        if (f is! File) continue;
        if (now.difference(await f.lastModified()).inHours >= 24) {
          await f.delete();
        }
      }
    } catch (_) {
      // Clearing up is never worth failing a share over.
    }
    final path = '${folder.path}/${name}_${now.millisecondsSinceEpoch}.png';
    await File(path).writeAsBytes(bytes);
    return path;
  }
}
