import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens ReadStats' own page in the system Settings, where a permission the
/// reader turned down for good (the camera) can be allowed again.
abstract final class AppSettingsService {
  static const _channel = MethodChannel('com.tyshoe.readstats/app_settings');

  /// False if the page couldn't be opened.
  static Future<bool> open() async {
    try {
      if (Platform.isIOS) {
        return await launchUrl(Uri.parse('app-settings:'));
      }
      return await _channel.invokeMethod<bool>('open') ?? false;
    } catch (_) {
      return false;
    }
  }
}
