import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Two cards side by side, as a list sets them out on a tablet, each half
/// the width less [spacing]. With [equalHeights] the shorter card grows to
/// match the taller, so a pair reads as one line of a table; turn it off
/// beside a card that has opened out (a series in the Library), or its
/// neighbour would stretch the length of it. One child alone keeps to the
/// left half.
class RowPair extends MultiChildRenderObjectWidget {
  final double spacing;
  final bool equalHeights;

  const RowPair({
    super.key,
    this.spacing = 12,
    this.equalHeights = true,
    required super.children,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderRowPair(spacing, equalHeights);

  @override
  void updateRenderObject(BuildContext context, RenderRowPair renderObject) {
    renderObject
      ..spacing = spacing
      ..equalHeights = equalHeights;
  }
}

class _RowPairParentData extends ContainerBoxParentData<RenderBox> {}

class RenderRowPair extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _RowPairParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _RowPairParentData> {
  RenderRowPair(this._spacing, this._equalHeights);

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  bool _equalHeights;
  set equalHeights(bool value) {
    if (value == _equalHeights) return;
    _equalHeights = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _RowPairParentData) {
      child.parentData = _RowPairParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final half = (width - _spacing) / 2;

    var height = 0.0;
    var child = firstChild;
    while (child != null) {
      child.layout(BoxConstraints.tightFor(width: half), parentUsesSize: true);
      height = max(height, child.size.height);
      child = childAfter(child);
    }

    var x = 0.0;
    child = firstChild;
    while (child != null) {
      if (_equalHeights && child.size.height < height) {
        child.layout(
          BoxConstraints.tightFor(width: half, height: height),
          parentUsesSize: true,
        );
      }
      (child.parentData! as _RowPairParentData).offset = Offset(x, 0);
      x += half + _spacing;
      child = childAfter(child);
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
