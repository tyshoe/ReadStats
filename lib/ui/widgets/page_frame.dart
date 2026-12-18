import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Material 3's window widths, in logical pixels: below [medium] is a phone,
/// [medium] up to [expanded] a tablet held upright or an open foldable,
/// [expanded] and over a tablet on its side.
abstract final class WindowWidth {
  static const medium = 600.0;
  static const expanded = 840.0;

  /// Wide enough for the tabs to move from the bottom to a rail at the side.
  static bool isExpanded(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= expanded;
}

/// Holds a page to a readable width in the middle of a wide screen, so rows
/// and cards don't stretch across a tablet. Fills the screen on a phone.
///
/// Every [MaterialPageRoute] gets one through [PageFrameTransitionsBuilder],
/// unless it is pushed with [FullWidthPage.settings]: those pages, and the
/// tabs, span the screen and keep their content to [gutter]s themselves, so
/// the margins either side still scroll. Sheets and dialogs sit outside it,
/// so what they dim is the whole screen.
class PageFrame extends StatelessWidget {
  /// The width a page's content keeps to: what a bottom sheet widens to on
  /// a tablet, so sheets line up with the page beneath them.
  static const maxPageWidth = 640.0;

  /// The widest a page laid out in two columns grows: two columns of cards
  /// a little wider than a phone, so each card keeps its phone design.
  static const maxTwoColumnWidth = 1040.0;

  /// Wide enough for two columns that are each at least a phone's width.
  static const _twoColumnMinWidth = 760.0;

  /// Whether a page's cards go in two columns: on a tablet either way up,
  /// never on a phone.
  static bool twoColumns(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= _twoColumnMinWidth;

  /// Space either side of a [maxWidth] column centred in the screen (or in
  /// the [PageFrame] or tab body that [context] sits in), and never less
  /// than [min]. None on a phone.
  static double gutter(
    BuildContext context, {
    double maxWidth = maxPageWidth,
    double min = 0,
  }) => max(min, (MediaQuery.sizeOf(context).width - maxWidth) / 2);

  final double maxWidth;

  /// What shows either side; the page background unless given.
  final Color? color;

  final Widget child;

  const PageFrame({
    super.key,
    this.maxWidth = maxPageWidth,
    this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = min(media.size.width, maxWidth);
    final side = (media.size.width - width) / 2;

    // The same widgets at every width, so turning the tablet keeps the page
    // as it was rather than starting it over.
    return ColoredBox(
      color: color ?? Theme.of(context).scaffoldBackgroundColor,
      child: _ReachIntoPage(
        width: width,
        // A blurred cover or a glow stops where the page does.
        child: ClipRect(
          child: MediaQuery(
            data: media.copyWith(
              size: Size(width, media.size.height),
              padding: _inside(media.padding, side),
              viewPadding: _inside(media.viewPadding, side),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  /// The margin either side already clears some or all of a notch there.
  static EdgeInsets _inside(EdgeInsets insets, double side) => insets.copyWith(
    left: max(0, insets.left - side),
    right: max(0, insets.right - side),
  );
}

/// Marks a route whose page spans the screen rather than sitting in a
/// [PageFrame]: one that keeps its content to [PageFrame.gutter]s itself, or
/// that is meant to fill the screen (a camera, the timer).
class FullWidthPage {
  const FullWidthPage._();

  static const settings = RouteSettings(arguments: FullWidthPage._());

  /// Like [settings], for a route that also needs a name.
  static RouteSettings named(String name) =>
      RouteSettings(name: name, arguments: const FullWidthPage._());

  static bool _isFullWidth(Route<dynamic> route) =>
      route.settings.arguments is FullWidthPage ||
      // The tabs, or onboarding before them.
      route.settings.name == Navigator.defaultRouteName;
}

/// An app bar whose background spans the screen while its title and actions
/// line up with a page's content, kept to [PageFrame.gutter]s.
class GutteredAppBar extends StatelessWidget implements PreferredSizeWidget {
  final PreferredSizeWidget child;
  final double maxWidth;

  const GutteredAppBar({
    super.key,
    this.maxWidth = PageFrame.maxPageWidth,
    required this.child,
  });

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) {
    final side = PageFrame.gutter(context, maxWidth: maxWidth);
    if (side == 0) return child;
    // The bar keeps clear of the screen's sides as it would of a notch.
    final media = MediaQuery.of(context);
    EdgeInsets inset(EdgeInsets insets) => insets.copyWith(
      left: max(insets.left, side),
      right: max(insets.right, side),
    );
    return MediaQuery(
      data: media.copyWith(
        padding: inset(media.padding),
        viewPadding: inset(media.viewPadding),
      ),
      child: child,
    );
  }
}

/// The platform's own page transition, with the page in a [PageFrame].
class PageFrameTransitionsBuilder extends PageTransitionsBuilder {
  final PageTransitionsBuilder platform;

  const PageFrameTransitionsBuilder(this.platform);

  static const theme = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: PageFrameTransitionsBuilder(
        PredictiveBackPageTransitionsBuilder(),
      ),
      TargetPlatform.iOS: PageFrameTransitionsBuilder(
        CupertinoPageTransitionsBuilder(),
      ),
    },
  );

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      platform.delegatedTransition;

  @override
  Duration get transitionDuration => platform.transitionDuration;

  @override
  Duration get reverseTransitionDuration => platform.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => platform.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    FullWidthPage._isFullWidth(route) ? child : PageFrame(child: child),
  );
}

/// Centres a page [width] wide, and passes a touch on the margins either
/// side to the page's nearest edge: a thumb resting at a tablet's side still
/// scrolls the page.
class _ReachIntoPage extends SingleChildRenderObjectWidget {
  final double width;

  const _ReachIntoPage({required this.width, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReachIntoPage(width);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderReachIntoPage renderObject,
  ) => renderObject.pageWidth = width;
}

class _RenderReachIntoPage extends RenderShiftedBox {
  _RenderReachIntoPage(this._pageWidth) : super(null);

  double _pageWidth;
  set pageWidth(double value) {
    if (value == _pageWidth) return;
    _pageWidth = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) return;
    final width = min(_pageWidth, size.width);
    child.layout(BoxConstraints.tightFor(width: width, height: size.height));
    (child.parentData! as BoxParentData).offset = Offset(
      (size.width - width) / 2,
      0,
    );
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null || !size.contains(position)) return false;
    final offset = (child.parentData! as BoxParentData).offset;
    // Just inside the page's edge, where its scroll view usually reaches
    // past the cards and rows laid on it.
    final inside = Offset(
      position.dx.clamp(offset.dx + 1, offset.dx + child.size.width - 1),
      position.dy,
    );
    final hit = result.addWithPaintOffset(
      offset: offset,
      position: inside,
      hitTest: (result, transformed) =>
          child.hitTest(result, position: transformed),
    );
    result.add(BoxHitTestEntry(this, position));
    return hit;
  }
}
