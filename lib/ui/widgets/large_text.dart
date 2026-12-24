import 'dart:math';

import 'package:flutter/material.dart';

/// Whether the reader's text is set so large that things meant to sit side
/// by side on a phone no longer fit. Pages stack them instead, so nothing is
/// cut short; below this everything keeps its usual place. A narrow phone
/// runs out of room a step earlier.
bool hasLargeText(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
  return scale >= 1.4 ||
      scale >= 1.2 && MediaQuery.sizeOf(context).width / scale < 305;
}

/// [size] grown with the reader's text, never smaller: for a box of a set
/// size around words. By as much as small text grows, since Android grows
/// large text less.
double growWithText(BuildContext context, double size) =>
    size * max(1, MediaQuery.textScalerOf(context).scale(10) / 10);

/// [lines] of text to show before cutting it short, doubled with large text,
/// when a line holds half as much.
int linesOf(BuildContext context, [int lines = 1]) =>
    hasLargeText(context) ? lines * 2 : lines;

/// The height of a scrolling strip of chips: room to tap them, or to hold
/// their words once those are taller.
double chipStripHeight(BuildContext context) =>
    max(kMinInteractiveDimension, 16 + growWithText(context, 16));

/// [children] in equal shares of one row, or [largeColumns] to a row with
/// large text.
class ShareRow extends StatelessWidget {
  final List<Widget> children;
  final double spacing;

  /// Between the rows, once there is more than one.
  final double runSpacing;
  final int largeColumns;

  /// Children on a row grow to the tallest, for cards.
  final bool equalHeights;
  final CrossAxisAlignment alignment;

  /// Drawn between children while they are in one row.
  final Widget? divider;

  const ShareRow({
    super.key,
    required this.children,
    this.spacing = 8,
    double? runSpacing,
    this.largeColumns = 1,
    this.equalHeights = false,
    this.alignment = CrossAxisAlignment.center,
    this.divider,
  }) : runSpacing = runSpacing ?? spacing;

  Widget _row(List<Widget> row, {int blanks = 0, Widget? divider}) {
    final content = Row(
      crossAxisAlignment: equalHeights ? CrossAxisAlignment.stretch : alignment,
      children: [
        for (final (i, child) in row.indexed) ...[
          if (i > 0) divider ?? SizedBox(width: spacing),
          Expanded(child: child),
        ],
        // A short last row keeps the columns' width.
        for (var i = 0; i < blanks; i++) ...[
          SizedBox(width: spacing),
          const Expanded(child: SizedBox()),
        ],
      ],
    );
    return equalHeights || divider != null
        ? IntrinsicHeight(child: content)
        : content;
  }

  @override
  Widget build(BuildContext context) {
    if (!hasLargeText(context)) return _row(children, divider: divider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i += largeColumns) ...[
          if (i > 0) SizedBox(height: runSpacing),
          if (largeColumns == 1)
            children[i]
          else
            _row(
              children.sublist(i, min(i + largeColumns, children.length)),
              blanks: max(0, i + largeColumns - children.length),
            ),
        ],
      ],
    );
  }
}

/// [start] and [end] at the two ends of a line, [end] going under [start]
/// when they don't fit on one.
class EndsRow extends StatelessWidget {
  final Widget start;
  final Widget end;
  final double spacing;

  const EndsRow({
    super.key,
    required this.start,
    required this.end,
    this.spacing = 8,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing,
      children: [start, end],
    ),
  );
}

/// The four tabs' names grow only a little, as in Android's own tab bars:
/// they share the phone's width and each stands under its icon, so any larger
/// they would be cut short.
class TabLabelSize extends StatelessWidget {
  final Widget child;

  const TabLabelSize({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child);
}
