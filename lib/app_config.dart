import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static late String version;

  /// The store build (the `+26` in pubspec's `version`). Shown beside
  /// [version] so a bug report pins down the exact upload.
  static late String buildNumber;

  /// The version the reader had before this one, kept until the next update.
  /// Null on a first install, and for anyone coming from a release before
  /// 1.4.0, the first to write its version down.
  static String? previousVersion;

  /// Whether the app may ask for a tip. Not on iPhone and iPad: App Review
  /// takes a link to a donation page as a purchase outside In-App Purchase
  /// (guideline 3.1.1), however optional it is. Nothing on iOS may mention
  /// tips or donations, notes to readers included.
  static bool get asksForTips => !Platform.isIOS;

  /// Donation page, for where [asksForTips]. Must stay a pure donation with
  /// nothing given in return, and open in an external browser, never an
  /// in-app webview.
  static const String supportUrl = 'https://buymeacoffee.com/tyshoe';

  static Future<void> init() async {
    final packageInfo = await PackageInfo.fromPlatform();
    version = packageInfo.version;
    buildNumber = packageInfo.buildNumber;

    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getString('appVersion');
    if (last != version) {
      if (last != null) await prefs.setString('appVersionBefore', last);
      await prefs.setString('appVersion', version);
    }
    previousVersion = prefs.getString('appVersionBefore');
  }
}