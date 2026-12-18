import 'package:flutter/widgets.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// What the top full page is, as far as the live timer bar cares.
enum LiveTimerSpot {
  /// The tab shell, or Settings, which keeps its bottom navigation: the bar
  /// sits above that.
  shell,

  /// Any other page: the bar docks at the bottom of the screen.
  page,

  /// The fullscreen timer or the session save page: they are the timer, so
  /// no bar.
  timerPage,
}

/// Where a running or paused session is shown while the reader is anywhere
/// else in the app, so they always know a timer is going.
abstract final class LiveTimer {
  /// The route name the timer's own pages are pushed with, so the bar knows
  /// to stay out of their way.
  static const timerRouteName = 'live_timer';

  /// Spans the screen: the timer's light fills a tablet, its clock and
  /// buttons keep to a column of their own.
  static final timerRouteSettings = FullWidthPage.named( timerRouteName);

  /// The route name of a page that shows the shell's bottom navigation, and
  /// the bar with it.
  static const tabbedRouteName = 'tabbed';

  /// Spans the screen, as the tabs do.
  static final tabbedRouteSettings = FullWidthPage.named( tabbedRouteName);

  /// Kept by [LiveTimerRouteObserver].
  static final spot = ValueNotifier<LiveTimerSpot>(LiveTimerSpot.shell);

  /// Whether Sessions's own timer card is on screen, where a bar would only
  /// repeat it. Set by Sessions as it scrolls; the shell sets it back on
  /// every visit, since Sessions always opens at the top.
  static final timerCardInView = ValueNotifier<bool>(true);
}

/// Keeps [LiveTimer.spot] in step with the navigator: which full page is on
/// top. Dialogs and sheets are not pages, so they leave it as it was.
class LiveTimerRouteObserver extends NavigatorObserver {
  final List<Route<dynamic>> _pages = [];

  void _update() {
    final top = _pages.isEmpty ? null : _pages.last;
    LiveTimer.spot.value =
        _pages.length <= 1 || top?.settings.name == LiveTimer.tabbedRouteName
        ? LiveTimerSpot.shell
        : top?.settings.name == LiveTimer.timerRouteName
        ? LiveTimerSpot.timerPage
        : LiveTimerSpot.page;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) {
      _pages.add(route);
      _update();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route)) _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route)) _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : _pages.indexOf(oldRoute);
    if (i >= 0) {
      if (newRoute is PageRoute) {
        _pages[i] = newRoute;
      } else {
        _pages.removeAt(i);
      }
    } else if (newRoute is PageRoute) {
      _pages.add(newRoute);
    }
    _update();
  }
}
