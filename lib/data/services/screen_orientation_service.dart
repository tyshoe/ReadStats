import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keeps phones upright and lets tablets turn.
///
/// A tablet held to portrait shows the app as a strip between black bars
/// (Android 15 and earlier) or ignores the request and turns anyway (Android
/// 16, iPads), so there is nothing to gain by asking.
class ScreenOrientationService with WidgetsBindingObserver {
  ScreenOrientationService._();

  static final instance = ScreenOrientationService._();

  /// Android's own line between phones and tablets, in logical pixels.
  static const _tabletShortestSide = 600;

  bool? _tablet;

  Future<void> init() {
    WidgetsBinding.instance.addObserver(this);
    return _apply();
  }

  /// A foldable opening or closing changes which it is.
  @override
  void didChangeMetrics() => unawaited(_apply());

  Future<void> _apply() async {
    final tablet = _isTablet;
    if (tablet == _tablet) return;
    _tablet = tablet;
    await SystemChrome.setPreferredOrientations(
      tablet
          ? DeviceOrientation.values
          : const [
              DeviceOrientation.portraitUp,
              DeviceOrientation.portraitDown,
            ],
    );
  }

  /// Read from the screen as well as the app's window, which on a tablet
  /// starts out as a narrower strip if the app was last held to portrait.
  static bool get _isTablet {
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    final display = dispatcher.displays.firstOrNull;
    final view = dispatcher.implicitView;
    return (display != null &&
            display.size.shortestSide / display.devicePixelRatio >=
                _tabletShortestSide) ||
        (view != null &&
            view.physicalSize.shortestSide / view.devicePixelRatio >=
                _tabletShortestSide);
  }
}
