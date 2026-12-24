import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Room for a finger around a small control: at least 48 by 48, with [child]
/// drawn at its own size inside. A tap in the spare room lands on the child,
/// and screen readers outline the whole area.
///
/// It takes the room it needs in the layout, so tighten the gaps around it to
/// keep things where they were.
class TapArea extends StatelessWidget {
  /// Where the child sits in the room left over.
  final Alignment alignment;
  final Widget child;

  const TapArea({
    super.key,
    this.alignment = Alignment.center,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: _TapRoom(alignment: alignment, child: child),
  );
}

class _TapRoom extends SingleChildRenderObjectWidget {
  final Alignment alignment;

  const _TapRoom({required this.alignment, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTapRoom(alignment);

  @override
  void updateRenderObject(BuildContext context, _RenderTapRoom renderObject) =>
      renderObject.alignment = alignment;
}

class _RenderTapRoom extends RenderShiftedBox {
  static const _min = kMinInteractiveDimension;

  Alignment _alignment;

  _RenderTapRoom(this._alignment) : super(null);

  set alignment(Alignment value) {
    if (_alignment == value) return;
    _alignment = value;
    markNeedsLayout();
  }

  // As tall as it draws itself, even in a row that sets the height.
  BoxConstraints _inner(BoxConstraints constraints) =>
      constraints.copyWith(minHeight: 0);

  Size _room(Size child) =>
      Size(math.max(child.width, _min), math.max(child.height, _min));

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(super.computeMinIntrinsicWidth(height), _min);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(super.computeMaxIntrinsicWidth(height), _min);

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(super.computeMinIntrinsicHeight(width), _min);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(super.computeMaxIntrinsicHeight(width), _min);

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    _room(child?.getDryLayout(_inner(constraints)) ?? Size.zero),
  );

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.constrain(_room(Size.zero));
      return;
    }
    child.layout(_inner(constraints), parentUsesSize: true);
    size = constraints.constrain(_room(child.size));
    (child.parentData! as BoxParentData).offset = _alignment.alongOffset(
      size - child.size as Offset,
    );
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    final child = this.child;
    if (child == null || !size.contains(position)) return false;
    // Beside the child: as if its middle had been touched.
    final middle = child.size.center(Offset.zero);
    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(middle),
      position: middle,
      hitTest: (result, position) => child.hitTest(result, position: middle),
    );
  }
}
