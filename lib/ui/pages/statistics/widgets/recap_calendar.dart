import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';

/// The recap's month as a calendar: each day read carries the cover of what was
/// read on it, fanned out when there was more than one book, and the day a book
/// was finished carries its rating.
///
/// The share image draws its own, smaller month: see recap_share_cards.dart.
class RecapCalendar extends StatelessWidget {
  final MonthlyRecap recap;

  /// Day numbers and weekday letters.
  final Color textColor;
  final Color mutedColor;

  /// What the cells sit on. Used to outline the covers in a stack so each one
  /// reads as its own book.
  final Color background;

  /// The book-count badge on days with more than one book.
  final Color accentColor;

  /// Called with the day number when a day with reading on it is tapped.
  final ValueChanged<int>? onDayTap;

  /// The room there is to show a whole month at once. Where a month across
  /// the full width would run taller — a short phone, an unfolded one — the
  /// grid is drawn narrower and centred, covers and all in proportion.
  ///
  /// Measured for six weeks whatever the month has, so the cells are the same
  /// size from one month to the next.
  final double? maxHeight;

  const RecapCalendar({
    super.key,
    required this.recap,
    required this.textColor,
    required this.mutedColor,
    required this.background,
    required this.accentColor,
    this.onDayTap,
    this.maxHeight,
  });

  /// Covers narrower than this are too small to tell apart, so in a window
  /// shorter still (split screen) the month scrolls instead.
  static const double _minCellWidth = 40;

  /// Cell height over width: tall enough for a portrait cover to fill it.
  static const double _cellAspect = 1.86;
  static const double _spacing = 3;
  static const double _weekdayRowHeight = 18;

  /// More than three covers in a cell this size stop being covers.
  static const int _maxStack = 3;

  static const Color _starColor = Color(0xFFFBCB04);

  /// Weeks start on Sunday, as they do on the Sessions calendar.
  int get _leadingBlanks => DateTime(recap.year, recap.month).weekday % 7;

  int get _weeks => ((_leadingBlanks + recap.daysInMonth) / 7).ceil();

  static double _cellWidth(double width) => (width - _spacing * 6) / 7;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fullWidth = _cellWidth(constraints.maxWidth);
        final maxHeight = this.maxHeight;
        final cellWidth = maxHeight == null
            ? fullWidth
            : math.min(
                fullWidth,
                math.max(
                  _minCellWidth,
                  (maxHeight - _weekdayRowHeight - _spacing * 5) /
                      (6 * _cellAspect),
                ),
              );
        final cellHeight = cellWidth * _cellAspect;
        final now = DateTime.now();
        final today = recap.isInProgress ? now.day : null;

        Widget cellFor(int index) {
          final day = index - _leadingBlanks + 1;
          if (day < 1 || day > recap.daysInMonth) return const SizedBox();
          final entry = recap.calendar[day];
          final cell = _DayCell(
            day: day,
            spokenDay: DateFormat(
              'MMMM d',
            ).format(DateTime(recap.year, recap.month, day)),
            entry: entry,
            isFuture: today != null && day > today,
            width: cellWidth,
            height: cellHeight,
            textColor: textColor,
            mutedColor: mutedColor,
            background: background,
            accentColor: accentColor,
          );
          // A bare number for every day not read says nothing.
          if (entry == null || entry.books.isEmpty) {
            return ExcludeSemantics(child: cell);
          }
          if (onDayTap == null) {
            return Semantics(container: true, child: cell);
          }
          return Semantics(
            container: true,
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onDayTap!(day),
              child: cell,
            ),
          );
        }

        final grid = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Each day read says its own date.
            ExcludeSemantics(
              child: SizedBox(
                height: _weekdayRowHeight,
                child: Row(
                  children: [
                    for (var i = 0; i < 7; i++) ...[
                      if (i > 0) const SizedBox(width: _spacing),
                      SizedBox(
                        width: cellWidth,
                        child: Text(
                          const ['S', 'M', 'T', 'W', 'T', 'F', 'S'][i],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                            color: mutedColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            for (var week = 0; week < _weeks; week++) ...[
              if (week > 0) const SizedBox(height: _spacing),
              Row(
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: _spacing),
                    SizedBox(
                      width: cellWidth,
                      height: cellHeight,
                      child: cellFor(week * 7 + i),
                    ),
                  ],
                ],
              ),
            ],
          ],
        );

        return Center(
          heightFactor: 1,
          child: SizedBox(
            width: cellWidth * 7 + _spacing * 6,
            // The numbers sit in strips of a fixed height, so past a point
            // larger text would run into the covers.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: grid,
            ),
          ),
        );
      },
    );
  }
}

class _DayCell extends StatelessWidget {
  final int day;

  /// "March 5", for screen readers.
  final String spokenDay;
  final RecapCalendarDay? entry;
  final bool isFuture;
  final double width;
  final double height;
  final Color textColor;
  final Color mutedColor;
  final Color background;
  final Color accentColor;

  const _DayCell({
    required this.day,
    required this.spokenDay,
    required this.entry,
    required this.isFuture,
    required this.width,
    required this.height,
    required this.textColor,
    required this.mutedColor,
    required this.background,
    required this.accentColor,
  });

  /// The strip above the cover that carries the day number. The number sits
  /// above the art rather than on it, so no cover has a corner hidden and every
  /// day's number lines up across the row, read or not.
  static const double numberHeight = 14;

  /// The strip under the cover for a finish day's rating. Every cell keeps it,
  /// so covers start and end level across a row whether a book was finished
  /// or not.
  static const double ratingHeight = 13;

  @override
  Widget build(BuildContext context) {
    final books = entry?.books ?? const <RecapBook>[];
    final read = books.isNotEmpty;
    final areaHeight = height - numberHeight - ratingHeight;
    final finished = entry?.finished ?? const <RecapBook>[];

    final Widget area;
    if (!read) {
      // An empty slot the exact size, shape and place of a portrait cover, so
      // a day not read looks like a cover missing rather than a different cell.
      final ratio = CoverShape.aspectRatio(CoverShape.portrait);
      final w = math.min(width, areaHeight * ratio);
      area = Align(
        alignment: Alignment.topCenter,
        child: Container(
          width: w,
          height: w / ratio,
          decoration: BoxDecoration(
            color: mutedColor.withValues(alpha: isFuture ? 0.05 : 0.10),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      );
    } else {
      // Every book of the day, the ones past the three drawn too — so the
      // count on the corner needn't be read.
      area = CoverSemantics(
        label: [
          for (final book in books)
            entry!.isFinished(book) ? '${book.title}, finished' : book.title,
        ].join(', '),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: _buildStack(books, areaHeight)),
            if (books.length > 1)
              Positioned(top: -3, right: -2, child: _countBadge(books.length)),
          ],
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: numberHeight,
          child: Center(
            child: Text(
              '$day',
              semanticsLabel: spokenDay,
              style: TextStyle(
                fontSize: 10,
                // A day read is set in full colour and weight, so the numbers
                // alone already pick out the days that count.
                fontWeight: read ? FontWeight.w800 : FontWeight.w500,
                color: read
                    ? textColor
                    : isFuture
                    ? mutedColor.withValues(alpha: 0.4)
                    : mutedColor,
                height: 1.1,
              ),
            ),
          ),
        ),
        SizedBox(width: width, height: areaHeight, child: area),
        SizedBox(
          height: ratingHeight,
          child: finished.isEmpty
              ? null
              : Align(
                  alignment: Alignment.bottomCenter,
                  child: _rating(finished.first),
                ),
        ),
      ],
    );
  }

  /// One book fills the cell. Two or three are fanned like cards in a hand:
  /// the top one upright, the others tilted out to either side behind it, so
  /// enough of each cover shows to tell the books apart.
  Widget _buildStack(List<RecapBook> books, double height) {
    final count = math.min(books.length, RecapCalendar._maxStack);

    if (count == 1) {
      final book = books.first;
      final ratio = CoverShape.aspectRatio(book.coverShape);
      final w = math.min(width, height * ratio);
      return Align(
        alignment: Alignment.topCenter,
        child: _cover(book, w, w / ratio),
      );
    }

    // (horizontal shift as a share of the cell, tilt in radians), top first.
    const two = [(0.12, 0.0), (-0.14, -0.15)];
    const three = [(0.0, 0.0), (-0.19, -0.15), (0.19, 0.15)];
    final placements = count == 2 ? two : three;
    final baseWidth = width * (count == 2 ? 0.64 : 0.56);

    final layers = <Widget>[];
    for (var i = count - 1; i >= 0; i--) {
      final book = books[i];
      final (shift, tilt) = placements[i];
      final ratio = CoverShape.aspectRatio(book.coverShape);
      final w = math.min(baseWidth, (height - 6) * ratio);
      final h = w / ratio;
      final isTop = i == 0;
      layers.add(
        Positioned(
          left: width / 2 + shift * width - w / 2,
          // The ones behind sit a little higher, so they peek over the top.
          bottom: isTop ? 3 : 6,
          child: Transform.rotate(
            angle: tilt,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                // An edge in the background colour cuts each cover out from
                // the one under it; the top one also casts a shadow.
                border: Border.all(color: background, width: 1),
                color: background,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isTop ? 0.45 : 0.2),
                    blurRadius: isTop ? 4 : 2,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: _cover(book, w, h),
            ),
          ),
        ),
      );
    }
    return Stack(clipBehavior: Clip.none, children: layers);
  }

  /// How many books the day had, including any past the three drawn.
  Widget _countBadge(int count) {
    final fg =
        ThemeData.estimateBrightnessForColor(accentColor) == Brightness.light
        ? Colors.black
        : Colors.white;
    return Container(
      constraints: const BoxConstraints(minWidth: 14),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: accentColor,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: background, width: 1),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: fg,
          height: 1.2,
        ),
      ),
    );
  }

  Widget _cover(RecapBook book, double w, double h) {
    final placeholder = Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: Color.alphaBlend(mutedColor.withValues(alpha: 0.22), background),
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: Text(
        book.title.isEmpty ? '?' : book.title.substring(0, 1).toUpperCase(),
        style: TextStyle(
          fontSize: w * 0.42,
          fontWeight: FontWeight.w700,
          color: textColor.withValues(alpha: 0.6),
        ),
      ),
    );
    final path = book.coverPath;
    if (path == null || path.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.file(
        File(path),
        width: w,
        height: h,
        fit: BoxFit.cover,
        // Small cells, so decode small: a month of full-size covers adds up.
        cacheWidth: (w * 3).round(),
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }

  /// The finished book's rating, or a tick when it wasn't rated — the day
  /// still marks a finish either way.
  Widget _rating(RecapBook book) {
    final rated = book.rating > 0;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            rated ? Icons.star_rounded : Icons.check_rounded,
            size: 10,
            color: rated ? RecapCalendar._starColor : textColor,
          ),
          if (rated) ...[
            const SizedBox(width: 1),
            Text(
              book.rating.toStringAsFixed(1),
              semanticsLabel: '${book.rating.toStringAsFixed(1)} stars',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: textColor,
                height: 1.1,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
