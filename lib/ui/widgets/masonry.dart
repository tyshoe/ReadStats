import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Cards in [columns] columns, each placed in whichever column is shortest
/// so far, so the columns end close together however tall the cards are.
/// Reads left to right, top to bottom, near enough to the order given.
///
/// A [MasonrySpan] child — a section's heading, say — runs across every
/// column, below the tallest of them, and the cards after it start level.
class Masonry extends MultiChildRenderObjectWidget {
  final int columns;

  /// Between columns.
  final double spacing;

  /// Between one card and the next in a column, and around a span.
  final double runSpacing;

  const Masonry({
    super.key,
    this.columns = 2,
    this.spacing = 12,
    this.runSpacing = 12,
    required super.children,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderMasonry(columns, spacing, runSpacing);

  @override
  void updateRenderObject(BuildContext context, RenderMasonry renderObject) {
    renderObject
      ..columns = columns
      ..spacing = spacing
      ..runSpacing = runSpacing;
  }
}

/// A [Masonry] child that spans every column.
class MasonrySpan extends ParentDataWidget<MasonryParentData> {
  const MasonrySpan({super.key, required super.child});

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as MasonryParentData;
    if (!data.span) {
      data.span = true;
      renderObject.parent?.markNeedsLayout();
    }
  }

  @override
  Type get debugTypicalAncestorWidgetClass => Masonry;
}

class MasonryParentData extends ContainerBoxParentData<RenderBox> {
  bool span = false;
}

class RenderMasonry extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, MasonryParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, MasonryParentData> {
  RenderMasonry(this._columns, this._spacing, this._runSpacing);

  int _columns;
  set columns(int value) {
    if (value == _columns) return;
    _columns = value;
    markNeedsLayout();
  }

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  double _runSpacing;
  set runSpacing(double value) {
    if (value == _runSpacing) return;
    _runSpacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! MasonryParentData) {
      child.parentData = MasonryParentData();
    }
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final columnWidth = (width - _spacing * (_columns - 1)) / _columns;
    // Where the next card in each column would start.
    final tops = List<double>.filled(_columns, 0);
    // Whether anything sits in the column yet since the last span, so the
    // first card of a run doesn't take a gap above it.
    final started = List<bool>.filled(_columns, false);

    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as MasonryParentData;
      if (data.span) {
        final top =
            tops.reduce(max) + (started.contains(true) ? _runSpacing : 0);
        child.layout(
          BoxConstraints.tightFor(width: width),
          parentUsesSize: true,
        );
        data.offset = Offset(0, top);
        final bottom = top + child.size.height + _runSpacing;
        tops.fillRange(0, _columns, bottom);
        started.fillRange(0, _columns, false);
      } else {
        var column = 0;
        for (var i = 1; i < _columns; i++) {
          if (tops[i] < tops[column] - 0.5) column = i;
        }
        child.layout(
          BoxConstraints.tightFor(width: columnWidth),
          parentUsesSize: true,
        );
        final top = tops[column] + (started[column] ? _runSpacing : 0);
        data.offset = Offset(column * (columnWidth + _spacing), top);
        tops[column] = top + child.size.height;
        started[column] = true;
      }
      child = data.nextSibling;
    }

    // A span's own spacing below it only counts once something follows.
    var height = 0.0;
    child = firstChild;
    while (child != null) {
      final data = child.parentData! as MasonryParentData;
      height = max(height, data.offset.dy + child.size.height);
      child = data.nextSibling;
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
