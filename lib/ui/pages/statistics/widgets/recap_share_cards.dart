import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/domain/chart_descriptions.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/share_page.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';
import 'package:read_stats/ui/pages/share/widgets/share_stats_parts.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_cover.dart';

/// Opens the share page on a month. [overline] and [headline] are the recap
/// page's own, worded as the reader's to say.
Future<void> openRecapShare(
  BuildContext context, {
  required MonthlyRecap recap,
  required String overline,
  required String headline,
}) {
  final cards = [
    ShareCard(
      id: 'cover',
      label: 'Cover',
      details: const [ShareDetail.headline, ShareDetail.numbers],
      builder: (_, env) => _IssueCard(
        recap: recap,
        env: env,
        overline: overline,
        headline: headline,
      ),
    ),
    if (recap.calendar.isNotEmpty)
      ShareCard(
        id: 'calendar',
        label: 'Calendar',
        details: const [ShareDetail.numbers],
        builder: (_, env) => _CalendarCard(recap: recap, env: env),
      ),
    if (recap.minutes > 0 || recap.pages > 0)
      ShareCard(
        id: 'stats',
        label: 'Stats',
        details: const [ShareDetail.numbers],
        builder: (_, env) => _StatsCard(recap: recap, env: env),
      ),
    if (_figuresOf(recap).length > 1)
      ShareCard(
        id: 'numbers',
        label: 'Numbers',
        builder: (_, env) => _NumbersCard(recap: recap, env: env),
      ),
    // The best of one is no pick.
    if (recap.bookOfTheMonth case final best?
        when recap.booksFinished.length > 1)
      ShareCard(
        id: 'top_book',
        label: 'Top book',
        details: const [ShareDetail.title, ShareDetail.rating],
        builder: (_, env) => _TopBookCard(recap: recap, book: best, env: env),
      ),
    // One book is on the first card already.
    if (recap.booksFinished.length > 1)
      ShareCard(
        id: 'shelf',
        label: 'Books',
        details: [
          if (recap.booksFinished.any((b) => b.rating > 0)) ShareDetail.rating,
          ShareDetail.numbers,
        ],
        builder: (_, env) => _ShelfCard(recap: recap, env: env),
      ),
  ];

  return openSharePage(
    context,
    ShareRequest(
      content: 'recap',
      fileName: 'recap_${recap.year}_${recap.month}',
      text: 'My ${recap.monthLabel} in books.',
      cards: cards,
      coverPath: recap.leadCover,
      seed: Theme.of(context).colorScheme.primary,
    ),
  );
}

String _number(int n) => NumberFormat.decimalPattern().format(n);

/// How many of the month's days there have been.
int _daysSoFar(MonthlyRecap r) =>
    r.isInProgress ? DateTime.now().day : r.daysInMonth;

String _daysRead(MonthlyRecap r) =>
    'on ${r.activeDays} of ${_daysSoFar(r)} days';

String _booksFinished(MonthlyRecap r) {
  final n = r.booksFinishedCount;
  return '$n ${n == 1 ? 'book' : 'books'} finished';
}

/// Books, time, pages: the page's three, in its order, the empty ones left
/// out.
List<ShareFigure> _figuresOf(MonthlyRecap r) => [
  if (r.booksFinishedCount > 0)
    (
      value: '${r.booksFinishedCount}',
      label: r.booksFinishedCount == 1 ? 'book' : 'books',
    ),
  if (r.minutes > 0)
    (value: MonthlyRecap.formatMinutes(r.minutes), label: 'reading'),
  if (r.pages > 0) (value: _number(r.pages), label: 'pages'),
  if (r.activeDays > 0)
    (
      value: '${r.activeDays}',
      label: r.activeDays == 1 ? 'day read' : 'days read',
    ),
];

/// The month as the recap opens: its books in a fan over its name.
class _IssueCard extends StatelessWidget {
  final MonthlyRecap recap;
  final ShareEnv env;
  final String overline;
  final String headline;

  const _IssueCard({
    required this.recap,
    required this.env,
    required this.overline,
    required this.headline,
  });

  /// The fan's own width, by how many books are in it, so a hand of one or
  /// two comes out as large as a hand of five.
  static double _fanWidth(int books) => switch (books) {
    1 => 120,
    2 => 198,
    3 => 266,
    4 => 348,
    _ => 372,
  };

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    final covers = recap.coverBooks;
    final line = env.shows(ShareDetail.headline);
    final numbers = env.shows(ShareDetail.numbers);
    final figures = _figuresOf(recap).take(3).toList();

    final taken =
        24 +
        20 +
        70 +
        (line ? 30.0 : 0) +
        (numbers && figures.isNotEmpty ? 68 : 0);
    final fan = math.min(250.0, env.box.height - taken);

    return Column(
      children: [
        if (covers.isNotEmpty) ...[
          SizedBox(
            height: fan,
            width: env.box.width,
            child: FittedBox(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: _fanWidth(covers.length),
                height: 172,
                child: RecapCoverFan(books: covers),
              ),
            ),
          ),
          const SizedBox(height: 26),
        ],
        ShareOverline(overline, look: look),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                recap.monthNameOnly,
                style: const TextStyle(
                  fontSize: 56,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -2.2,
                  height: 1.12,
                ),
              ),
              const SizedBox(width: 9),
              Text(
                '${recap.year}',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: look.muted,
                ),
              ),
            ],
          ),
        ),
        if (line)
          Text(
            headline,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        if (numbers && figures.isNotEmpty) ...[
          const SizedBox(height: 22),
          ShareFigures(figures: figures, look: look),
        ],
      ],
    );
  }
}

/// "November 2026" and one line about it, over a card's main thing.
class _MonthHeader extends StatelessWidget {
  final MonthlyRecap recap;
  final ShareLook look;

  /// Null leaves the line out.
  final String? note;

  const _MonthHeader({
    required this.recap,
    required this.look,
    required this.note,
  });

  static double heightFor(String? note) => note == null ? 42 : 64;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    return SizedBox(
      height: heightFor(note),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  recap.monthNameOnly,
                  style: const TextStyle(
                    fontSize: 35,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                    height: 1.15,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  '${recap.year}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: look.muted,
                  ),
                ),
              ],
            ),
          ),
          if (note != null)
            Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: look.muted,
              ),
            ),
        ],
      ),
    );
  }
}

/// Every day of the month as the cover read on it. Always whole: the cells
/// shrink to fit a month of six weeks.
class _CalendarCard extends StatelessWidget {
  final MonthlyRecap recap;
  final ShareEnv env;

  const _CalendarCard({required this.recap, required this.env});

  static const double _gap = 4;
  static const double _weekdays = 20;

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    final note = env.shows(ShareDetail.numbers)
        ? [
            'Read ${_daysRead(recap)}',
            if (recap.booksFinishedCount > 0) _booksFinished(recap),
          ].join(' · ')
        : null;
    const headerGap = 14.0;

    // Sunday first, as everywhere in the app.
    final blanks = DateTime(recap.year, recap.month).weekday % 7;
    final weeks = ((blanks + recap.daysInMonth) / 7).ceil();
    final room =
        env.box.height - _MonthHeader.heightFor(note) - headerGap - _weekdays;
    final width = math.min(
      (env.box.width - _gap * 6) / 7,
      (room - _gap * (weeks - 1)) / weeks * 2 / 3,
    );
    final cell = Size(width, width * 1.5);

    Widget row(Widget Function(int column) child) => Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var c = 0; c < 7; c++) ...[
          if (c > 0) const SizedBox(width: _gap),
          child(c),
        ],
      ],
    );

    return Column(
      children: [
        _MonthHeader(recap: recap, look: look, note: note),
        const SizedBox(height: headerGap),
        SizedBox(
          height: _weekdays,
          child: row(
            (c) => SizedBox(
              width: width,
              child: Text(
                'SMTWTFS'[c],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: look.muted,
                ),
              ),
            ),
          ),
        ),
        for (var w = 0; w < weeks; w++) ...[
          if (w > 0) const SizedBox(height: _gap),
          row((c) {
            final day = w * 7 + c - blanks + 1;
            return SizedBox.fromSize(
              size: cell,
              child: day < 1 || day > recap.daysInMonth
                  ? null
                  : _day(day, cell),
            );
          }),
        ],
      ],
    );
  }

  Widget _day(int day, Size cell) {
    final look = env.look;
    final entry = recap.calendar[day];
    final books = entry?.books ?? const <RecapBook>[];
    if (books.isEmpty) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: look.ink.withValues(alpha: look.transparent ? 0.22 : 0.1),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Center(
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: look.muted,
            ),
          ),
        ),
      );
    }

    final top = ShareBook.fromRecap(books.first);
    final finished = entry!.finished.isNotEmpty;
    final badge = cell.width * 0.44;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        // A second book peeks out behind the first.
        if (books.length > 1) ...[
          Transform.translate(
            offset: Offset(cell.width * 0.1, 0),
            child: Transform.rotate(
              angle: 0.1,
              child: ShareCover(
                book: ShareBook.fromRecap(books[1]),
                semanticLabel: books[1].title,
                maxWidth: cell.width * 0.84,
                maxHeight: cell.height * 0.84,
                shadow: false,
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(-cell.width * 0.06, 0),
            child: ShareCover(
              book: top,
              semanticLabel: top.title,
              maxWidth: cell.width * 0.88,
              maxHeight: cell.height * 0.88,
            ),
          ),
        ] else
          ShareCover(
            book: top,
            semanticLabel: top.title,
            maxWidth: cell.width,
            maxHeight: cell.height,
            shadow: false,
          ),
        if (finished)
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: badge,
              height: badge,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFBCB04),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Icon(
                Icons.check_rounded,
                size: badge * 0.8,
                color: const Color(0xFF14161A),
              ),
            ),
          ),
      ],
    );
  }
}

/// What was finished, standing on shelves.
class _ShelfCard extends StatelessWidget {
  final MonthlyRecap recap;
  final ShareEnv env;

  const _ShelfCard({required this.recap, required this.env});

  @override
  Widget build(BuildContext context) {
    final note = env.shows(ShareDetail.numbers) ? _booksFinished(recap) : null;
    const gap = 18.0;
    return Column(
      children: [
        _MonthHeader(recap: recap, look: env.look, note: note),
        const SizedBox(height: gap),
        ShareShelves(
          books: [for (final b in recap.booksFinished) ShareBook.fromRecap(b)],
          look: env.look,
          ratings: env.shows(ShareDetail.rating),
          box: Size(
            env.box.width,
            env.box.height - _MonthHeader.heightFor(note) - gap,
          ),
        ),
      ],
    );
  }
}

/// How much reading the month had, then every day of it as a bar.
class _StatsCard extends StatelessWidget {
  final MonthlyRecap recap;
  final ShareEnv env;

  const _StatsCard({required this.recap, required this.env});

  /// Fewer days than this are no shape to draw.
  static const int _minDays = 3;

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    // A month logged without a timer is told in pages throughout.
    final timed = recap.minutes > 0;
    final byDay = timed ? recap.minutesByDay : recap.pagesByDay;
    final books = recap.booksFinishedCount;
    final daysSoFar = _daysSoFar(recap);
    final day = DateFormat('MMM d');
    final labels = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: look.muted,
    );
    final figures = <ShareFigure>[
      if (timed && recap.pages > 0)
        (
          value: _number(recap.pages),
          label: recap.pages == 1 ? 'page' : 'pages',
        ),
      if (recap.longestDayStreak > 1)
        (value: '${recap.longestDayStreak} days', label: 'longest streak'),
      if (recap.longestSessionMinutes > 0)
        (
          value: MonthlyRecap.formatMinutes(recap.longestSessionMinutes),
          label: 'longest session',
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MonthHeader(recap: recap, look: look, note: null),
        const SizedBox(height: 18),
        SharePanel(
          look: look,
          parts: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ShareHeadline(
                  value: timed
                      ? MonthlyRecap.formatMinutes(recap.minutes)
                      : '${_number(recap.pages)} '
                            '${recap.pages == 1 ? 'page' : 'pages'}',
                  rest: [
                    _daysRead(recap),
                    if (books > 0) '$books ${books == 1 ? 'book' : 'books'}',
                  ].join(' · '),
                  look: look,
                ),
                if (recap.activeDays >= _minDays) ...[
                  const SizedBox(height: 20),
                  ShareDayBars(
                    semanticLabel: describeChart(
                      [
                        for (var d = 1; d <= daysSoFar; d++)
                          ChartPoint(
                            DateFormat(
                              'MMMM d',
                            ).format(DateTime(recap.year, recap.month, d)),
                            byDay[d] ?? 0,
                          ),
                      ],
                      lead: 'By day',
                      unit: 'day',
                      amount: timed
                          ? spokenMinutes
                          : (v) => spokenCount(v, 'page'),
                    ),
                    bars: [
                      for (var d = 1; d <= recap.daysInMonth; d++)
                        d > daysSoFar ? null : byDay[d] ?? 0,
                    ],
                    look: look,
                    height: env.format == ShareFormat.post ? 78 : 104,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final d in [1, recap.daysInMonth])
                        Text(
                          day.format(DateTime(recap.year, recap.month, d)),
                          style: labels,
                        ),
                    ],
                  ),
                ],
              ],
            ),
            if (figures.isNotEmpty && env.shows(ShareDetail.numbers))
              ShareFigureRow(figures: figures, look: look),
          ],
        ),
      ],
    );
  }
}

/// The month in figures and nothing else, as large as the frame takes.
class _NumbersCard extends StatelessWidget {
  final MonthlyRecap recap;
  final ShareEnv env;

  const _NumbersCard({required this.recap, required this.env});

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    final figures = _figuresOf(recap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShareOverline(recap.monthLabel, look: look, align: TextAlign.left),
        const SizedBox(height: 12),
        for (final f in figures)
          Container(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: look.faint, width: 1.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    f.value,
                    style: const TextStyle(
                      fontSize: 56,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -2.2,
                      height: 1.05,
                    ),
                  ),
                ),
                Text(
                  f.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: look.muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The book rated above the rest of the month's.
class _TopBookCard extends StatelessWidget {
  final MonthlyRecap recap;
  final RecapBook book;
  final ShareEnv env;

  const _TopBookCard({
    required this.recap,
    required this.book,
    required this.env,
  });

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    final book = ShareBook.fromRecap(this.book);
    // A book with no art already has its title on the jacket.
    final title = env.shows(ShareDetail.title) && book.hasCover;
    final rating = env.shows(ShareDetail.rating);
    final minutes = recap.timeByBook
        .where((t) => t.book.id == this.book.id)
        .fold(0, (sum, t) => sum + t.minutes);

    final taken =
        58.0 +
        (title ? 18 + ShareTitleBlock.heightOf(book) : 0) +
        (rating ? 10 + 32 : 0) +
        (minutes > 0 ? 28 : 0);

    return Column(
      children: [
        ShareOverline(recap.monthLabel, look: look),
        const SizedBox(height: 2),
        const Text(
          'Book of the month',
          maxLines: 1,
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.7,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 14),
        ShareCover(
          book: book,
          semanticLabel: title ? null : book.title,
          maxWidth: env.box.width * 0.86,
          maxHeight: env.box.height - taken,
        ),
        if (title) ...[
          const SizedBox(height: 18),
          ShareTitleBlock(book: book, look: look),
        ],
        if (rating) ...[
          const SizedBox(height: 10),
          ShareScore(rating: book.rating, look: look, size: 29),
        ],
        if (minutes > 0) ...[
          const SizedBox(height: 8),
          Text(
            '${MonthlyRecap.formatMinutes(minutes)} this month',
            style: TextStyle(
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: look.muted,
            ),
          ),
        ],
      ],
    );
  }
}
