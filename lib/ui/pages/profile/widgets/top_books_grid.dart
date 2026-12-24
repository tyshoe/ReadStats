import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:read_stats/data/models/top_books_layout.dart';
import 'package:read_stats/domain/badges.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// Ranked covers, each place the same book-cover shape — square audiobook art
/// sits whole on a blur of itself, as in the Library grid — with its rank
/// under it.
///
/// With the top three highlighted, #1 is twice the size and #2 and #3 sit
/// beside it; what sets the three apart is their medals — a ring round the
/// cover and the rank in gold, silver and bronze, the app's medal colours —
/// rather than size. The rest fill the grid around and below, a short last
/// row centred. Otherwise it's a plain grid.
///
/// Places not yet ranked show as empty slots. Given [onMove], a cover can be
/// held and dropped on another place to move it there.
class TopBooksGrid extends StatelessWidget {
  /// Best first.
  final List<Map<String, dynamic>> books;
  final TopBooksLayout layout;
  final Color accent;

  /// How many places to draw. Defaults to the layout's.
  final int? slots;

  /// Covers from this place on are faded: ranked, but past what the card
  /// shows.
  final int? fadeFrom;

  final VoidCallback? onEmptyTap;
  final ValueChanged<int>? onCoverTap;
  final void Function(int from, int to)? onMove;

  static const _gap = 8.0;
  static const _labelGap = 4.0;
  static const _label = 18.0;
  static const _bigLabel = 22.0;

  static final _medals = [
    badgeTierColor(BadgeTier.gold),
    badgeTierColor(BadgeTier.silver),
    badgeTierColor(BadgeTier.bronze),
  ];

  const TopBooksGrid({
    super.key,
    required this.books,
    required this.layout,
    required this.accent,
    this.slots,
    this.fadeFrom,
    this.onEmptyTap,
    this.onCoverTap,
    this.onMove,
  });

  bool _faded(int i) => fadeFrom != null && i >= fadeFrom!;

  Color? _medal(int i) =>
      layout.highlightTop3 && i < 3 ? _medals[i] : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = slots ?? layout.places;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final named = min(books.length, n);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (layout.highlightTop3 && n > 1)
              _featured(context, width, n)
            else
              _plain(context, width, n),
            if (layout.showTitles && named > 0) ...[
              const SizedBox(height: 12),
              for (var i = 0; i < named; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '${i + 1}. ${books[i]['title'] ?? ''}'
                    '${(books[i]['author'] as String?)?.isNotEmpty == true ? ' — ${books[i]['author']}' : ''}',
                    maxLines: linesOf(context),
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _faded(i)
                          ? theme.colorScheme.onSurfaceVariant
                          : null,
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  /// #1 over two columns and two rows with the next ones beside it — the
  /// top 5 — then rows of five below, the last centred.
  Widget _featured(BuildContext context, double width, int n) {
    // The top block: four wide, holding five.
    const cols = 4;
    final w = (width - _gap * (cols - 1)) / cols;
    final h = w * 1.5;
    final label = growWithText(context, _label);
    final pitch = h + _labelGap + label + _gap;

    final places = <Widget>[];
    // #1: two cells wide, and tall enough that its label lines up with the
    // second row's.
    places.add(Positioned(
      left: 0,
      top: 0,
      width: 2 * w + _gap,
      child: _place(
        context,
        0,
        2 * w + _gap,
        2 * pitch - _gap - _labelGap - growWithText(context, _bigLabel),
        big: true,
      ),
    ));

    var i = 1;
    for (var r = 0; r < 2; r++) {
      for (var c = 2; c < cols && i < n; c++, i++) {
        places.add(Positioned(
          left: c * (w + _gap),
          top: r * pitch,
          width: w,
          child: _place(context, i, w, h),
        ));
      }
    }
    // Then rows of five, smaller, a short last one centred.
    const per = 5;
    final w5 = (width - _gap * (per - 1)) / per;
    final pitch5 = w5 * 1.5 + _labelGap + label + _gap;
    var top = 2 * pitch;
    while (i < n) {
      final size = min(per, n - i);
      final left = (width - size * w5 - (size - 1) * _gap) / 2;
      for (var k = 0; k < size; k++, i++) {
        places.add(Positioned(
          left: left + k * (w5 + _gap),
          top: top,
          width: w5,
          child: _place(context, i, w5, w5 * 1.5),
        ));
      }
      top += pitch5;
    }

    return SizedBox(
      height: top - _gap,
      child: Stack(children: places),
    );
  }

  /// Rows of the layout's width, a short last row centred.
  Widget _plain(BuildContext context, double width, int n) {
    final cols = layout.columns;
    final w = (width - _gap * (cols - 1)) / cols;
    final rows = layout.rowsFor(n);
    final children = <Widget>[];
    var index = 0;
    for (final (r, size) in rows.indexed) {
      if (r > 0) children.add(const SizedBox(height: _gap));
      children.add(Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var k = 0; k < size; k++) ...[
            if (k > 0) const SizedBox(width: _gap),
            SizedBox(width: w, child: _place(context, index + k, w, w * 1.5)),
          ],
        ],
      ));
      index += size;
    }
    return Column(children: children);
  }

  /// One place: a cover or an empty slot, its rank under it — a drop target
  /// either way when covers can be moved.
  Widget _place(
    BuildContext context,
    int i,
    double w,
    double h, {
    bool big = false,
  }) {
    final filled = i < books.length;

    Widget cover = filled
        ? Semantics(
            // In a card that opens as a whole, its covers are part of the card.
            container: onCoverTap != null,
            button: onCoverTap != null,
            // Dragging, for screen readers.
            customSemanticsActions: {
              if (onMove != null && i > 0)
                const CustomSemanticsAction(label: 'Move up a place'): () =>
                    onMove!(i, i - 1),
              if (onMove != null && i < books.length - 1)
                const CustomSemanticsAction(label: 'Move down a place'): () =>
                    onMove!(i, i + 1),
            },
            child: GestureDetector(
              onTap: onCoverTap == null ? null : () => onCoverTap!(i),
              child: _tile(context, books[i], i, w, h),
            ),
          )
        : Semantics(
            container: onEmptyTap != null,
            button: onEmptyTap != null,
            label: onEmptyTap == null ? null : 'Place ${i + 1}, empty',
            child: GestureDetector(onTap: onEmptyTap, child: _empty(context, w, h)),
          );

    final move = onMove;
    if (move != null) {
      if (filled) {
        cover = LongPressDraggable<int>(
          data: i,
          feedback: Material(
            color: Colors.transparent,
            elevation: 8,
            borderRadius: BorderRadius.circular(6),
            child: _tile(context, books[i], i, w, h),
          ),
          childWhenDragging: Opacity(opacity: 0.25, child: cover),
          child: cover,
        );
      }
      // Captured now: the builder runs later, after `cover` is this target.
      final target = cover;
      cover = DragTarget<int>(
        onWillAcceptWithDetails: (d) => d.data != i,
        onAcceptWithDetails: (d) => move(d.data, min(i, books.length - 1)),
        builder: (context, candidates, _) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: candidates.isEmpty
                ? null
                : Border.all(color: accent, width: 3),
          ),
          child: target,
        ),
      );
    }

    return Opacity(
      opacity: filled && _faded(i) ? 0.45 : 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          cover,
          const SizedBox(height: _labelGap),
          SizedBox(
            height: growWithText(context, big ? _bigLabel : _label),
            // Read with the cover, or with the slot when it can be tapped.
            child: ExcludeSemantics(
              excluding: filled || onEmptyTap != null,
              child: Center(child: _rank(context, i, filled, big: big)),
            ),
          ),
        ],
      ),
    );
  }

  /// The place's number: in its medal's colour beside the medal for the top
  /// three when highlighted, the accent for #1 otherwise, else muted.
  Widget _rank(BuildContext context, int i, bool filled, {required bool big}) {
    final theme = Theme.of(context);
    final medal = filled ? _medal(i) : null;
    final color = medal ??
        (i == 0 && filled ? theme.colorScheme.accentText : theme.colorScheme.onSurfaceVariant);
    final text = Text(
      '${i + 1}',
      style: (big ? theme.textTheme.titleSmall : theme.textTheme.labelMedium)
          ?.copyWith(fontWeight: FontWeight.w700,
              color: theme.colorScheme.readable(color)),
    );
    if (medal == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.workspace_premium, size: big ? 18 : 14, color: medal),
        const SizedBox(width: 2),
        text,
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    Map<String, dynamic> book,
    int i,
    double w,
    double h,
  ) {
    final path = book['cover_path'] as String?;
    final fallback = _noCover(context, book, h);
    final medal = _medal(i);
    return SizedBox(
      width: w,
      height: h,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: medal == null ? null : Border.all(color: medal, width: 2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: CoverSemantics(
            // Its place and title, unless the list underneath has both and
            // the cover does nothing.
            label: layout.showTitles && onCoverTap == null
                ? null
                : '${i + 1}, ${book['title'] ?? ''}',
            child: path != null && path.isNotEmpty
                ? BookCoverFill(
                    path: path,
                    semanticLabel: null,
                    shape: book['cover_shape'] as int?,
                    fallback: fallback,
                  )
                : fallback,
          ),
        ),
      ),
    );
  }

  /// A book without a cover: its title on the card's grey.
  Widget _noCover(BuildContext context, Map<String, dynamic> book, double h) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.all(6),
      alignment: Alignment.bottomLeft,
      child: Text(
        book['title'] as String? ?? '',
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: (h > 140 ? theme.textTheme.titleSmall : theme.textTheme.labelSmall)
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _empty(BuildContext context, double w, double h) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(Icons.add, color: colors.onSurfaceVariant, size: 20),
    );
  }
}
