import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/domain/book_journey.dart';
import 'package:read_stats/domain/chart_descriptions.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_data.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_review_card.dart';
import 'package:read_stats/ui/pages/book/widgets/book_share_stats_cards.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/share_page.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';
import 'package:read_stats/ui/pages/share/widgets/share_stats_parts.dart';
import 'package:read_stats/ui/pages/share/widgets/share_text_sheet.dart';

/// Opens the share page on the book with [id], loading what its cards need —
/// for screens that don't already have it, like the sheet after finishing.
/// [source] is passed on to [openBookShare].
Future<void> openBookShareById(
  BuildContext context,
  int id, {
  String? source,
}) async {
  final fresh = await BookRepository().getBookById(id);
  if (fresh == null) return;
  final book = Map<String, dynamic>.from(fresh);
  final rawCover = book['cover_path'] as String?;
  if (rawCover != null && rawCover.isNotEmpty) {
    book['cover_path'] = await CoverService.resolveFullPath(rawCover);
  }
  final sessionRepo = SessionRepository();
  final stats = await BookRepository().getBookStats(id);
  final sessions = await sessionRepo.getSessionRowsByBookId(id);
  final reads = await ReadRepository().getReads(id);
  final latest = ReadHistory.latest(reads);
  final last = await sessionRepo.getLastPage(
    id,
    DateTime.now().add(const Duration(days: 1)),
  );
  if (!context.mounted) return;
  await openBookShare(
    context,
    book: book,
    sessions: [
      for (final s in sessions)
        if (latest == null || s['read_id'] == latest.id) s,
    ],
    stats: stats,
    reads: reads,
    currentPage: last?.page ?? 0,
    source: source,
  );
}

/// Opens the share page on one book.
///
/// [sessions] and [stats] are those of its latest read and [reads] all of
/// them; [book]'s cover path is already resolved. Only cards with something on them are
/// offered: no rating or review, no card for them. [source], for analytics:
/// see `AnalyticsService.shared`.
Future<void> openBookShare(
  BuildContext context, {
  required Map<String, dynamic> book,
  required List<Map<String, dynamic>> sessions,
  required Map<String, dynamic> stats,
  required List<Read> reads,
  required int currentPage,
  String? source,
}) {
  final data = BookShare(
    row: book,
    journey: BookJourney.from(sessions),
    reads: reads,
    currentPage: currentPage,
    stats: stats,
  );
  final review = (book['user_review'] as String? ?? '').trim();
  final passage = ValueNotifier(_passageOf(review));

  final cards = [
    if (data.state == BookShareState.reading && data.progress != null)
      ShareCard(
        id: 'reading_now',
        label: 'Reading now',
        details: [
          if (data.book.hasCover) ShareDetail.title,
          ShareDetail.numbers,
        ],
        builder: (_, env) => _ReadingNowCard(data: data, env: env),
      ),
    // First the one a friend gets at a glance, then the one only this app
    // can make, which shows at its side.
    ShareCard(
      id: 'cover',
      label: 'Cover',
      details: [
        // With no art, the title is on the jacket.
        if (data.book.hasCover) ShareDetail.title,
        if (data.book.rating > 0) ShareDetail.rating,
        if (data.status(dates: true) != data.status(dates: false))
          ShareDetail.dates,
      ],
      builder: (_, env) => _CoverCard(data: data, env: env),
    ),
    if (data.headline != null)
      ShareCard(
        id: 'stats',
        label: 'Stats',
        details: [
          if (data.book.rating > 0) ShareDetail.rating,
          if (data.info.isNotEmpty) ShareDetail.info,
          if (data.pace.isNotEmpty) ShareDetail.pace,
          if (data.dateRange != null) ShareDetail.dates,
        ],
        builder: (_, env) => BookStatsCard(data: data, env: env),
      ),
    if (data.book.rating > 0 || review.isNotEmpty)
      ShareCard(
        id: 'review',
        label: review.isEmpty ? 'Rating' : 'Review',
        details: [
          // Without a review there is nothing else on it.
          if (data.book.rating > 0 && review.isNotEmpty) ShareDetail.rating,
          if (data.dateRange != null) ShareDetail.dates,
        ],
        action: review.isEmpty
            ? null
            : ShareCardAction(
                label: 'Edit text',
                icon: Icons.edit,
                run: (context) async {
                  final text = await showShareTextSheet(
                    context: context,
                    title: 'Text on the image',
                    note: 'Your review stays as it is.',
                    text: passage.value,
                    original: review,
                  );
                  if (text != null) passage.value = text;
                },
              ),
        builder: (_, env) =>
            BookReviewCard(data: data, env: env, passage: passage.value),
      ),
    if (data.book.hasCover)
      ShareCard(
        id: 'poster',
        label: 'Poster',
        ownFrame: true,
        details: [
          ShareDetail.posterTitle,
          if (data.book.rating > 0) ShareDetail.rating,
          if (data.figures.isNotEmpty) ShareDetail.numbers,
          if (data.dateRange != null) ShareDetail.dates,
        ],
        builder: (_, env) => BookPosterCard(data: data, env: env),
      ),
    // Three days is the least that looks like a stretch of reading.
    if (data.journey.days.length >= 3)
      ShareCard(
        id: 'journey',
        label: 'Journey',
        details: [
          if (data.book.rating > 0) ShareDetail.rating,
          ShareDetail.dates,
          ShareDetail.numbers,
        ],
        builder: (_, env) => _JourneyCard(data: data, env: env),
      ),
  ];

  return openSharePage(
    context,
    ShareRequest(
      content: 'book',
      fileName: 'book',
      text: data.caption,
      cards: cards,
      coverPath: data.book.hasCover ? data.book.coverPath : null,
      seed: Theme.of(context).colorScheme.primary,
      source: source,
    ),
  );
}

/// The opening of [review], to the end of a sentence where there is one: what
/// the card shows until the reader picks their own.
String _passageOf(String review) {
  const most = 240;
  final text = review.replaceAll(RegExp(r'\s+'), ' ');
  if (text.length <= most) return text;
  var end = -1;
  for (final m in RegExp(r'[.!?…]["”’)]?(?=\s)').allMatches(text)) {
    if (m.end > most) break;
    end = m.end;
  }
  if (end >= 60) return text.substring(0, end);
  final space = text.lastIndexOf(' ', most);
  return '${text.substring(0, space > 0 ? space : most)}…';
}

/// The cover as large as it goes, and what the reader made of it.
class _CoverCard extends StatelessWidget {
  final BookShare data;
  final ShareEnv env;

  const _CoverCard({required this.data, required this.env});

  @override
  Widget build(BuildContext context) {
    final book = data.book;
    final status = data.status(dates: env.shows(ShareDetail.dates));
    // A book with no art already has its title on the jacket.
    final title = env.shows(ShareDetail.title) && book.hasCover;
    final rating = book.rating > 0 && env.shows(ShareDetail.rating);

    final taken =
        (status == null ? 0.0 : 30.0) +
        (title ? 18 + ShareTitleBlock.heightOf(book) : 0) +
        (rating ? 14 + 32 : 0);

    return Column(
      children: [
        if (status != null) ...[
          ShareOverline(status, look: env.look),
          const SizedBox(height: 15),
        ],
        ShareCover(
          book: book,
          semanticLabel: title ? null : book.title,
          maxWidth: env.box.width * 0.86,
          maxHeight: math.min(env.box.height - taken, 372),
        ),
        if (title) ...[
          const SizedBox(height: 18),
          ShareTitleBlock(book: book, look: env.look),
        ],
        if (rating) ...[
          SizedBox(height: title ? 10 : 16),
          ShareScore(rating: book.rating, look: env.look, size: 32),
        ],
      ],
    );
  }
}

/// How far in: the share a reader makes halfway through a book.
class _ReadingNowCard extends StatelessWidget {
  final BookShare data;
  final ShareEnv env;

  const _ReadingNowCard({required this.data, required this.env});

  @override
  Widget build(BuildContext context) {
    final book = data.book;
    final look = env.look;
    final progress = data.progress!;
    final title = env.shows(ShareDetail.title) && book.hasCover;
    final numbers = env.shows(ShareDetail.numbers);
    final taken =
        30.0 +
        (title ? 16 + ShareTitleBlock.heightOf(book) : 0) +
        18 +
        10 +
        (numbers ? 38 : 0);

    return Column(
      children: [
        ShareOverline('Reading now', look: look),
        const SizedBox(height: 15),
        ShareCover(
          book: book,
          semanticLabel: title ? null : book.title,
          maxWidth: env.box.width * 0.86,
          maxHeight: env.box.height - taken,
        ),
        if (title) ...[
          const SizedBox(height: 16),
          ShareTitleBlock(book: book, look: look),
        ],
        const SizedBox(height: 18),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: look.faint),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: progress,
                  child: ColoredBox(color: look.highlight),
                ),
              ],
            ),
          ),
        ),
        if (numbers) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  data.where,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: look.muted,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).round()}%',
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The read itself, a bar for every day from the first page to the last: the
/// one thing about a book only its reader has.
class _JourneyCard extends StatelessWidget {
  final BookShare data;
  final ShareEnv env;

  const _JourneyCard({required this.data, required this.env});

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    final journey = data.journey;
    final days = journey.days.length;
    final first = journey.days.first.day, last = journey.days.last.day;
    final format = DateFormat(
      first.year == last.year && last.year == DateTime.now().year
          ? 'MMM d'
          : 'MMM d, y',
    );
    final labels = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: look.muted,
    );
    final tall = env.format != ShareFormat.post;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BookLine(
          data: data,
          look: look,
          rating: env.shows(ShareDetail.rating),
        ),
        SizedBox(height: tall ? 30 : 22),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$days days',
            style: const TextStyle(
              fontSize: 58,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.8,
              height: 1.02,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${data.isAudio ? 'of listening' : 'of reading'}'
          '${data.state == BookShareState.reading ? ', and counting' : ''}',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: look.muted,
          ),
        ),
        SizedBox(height: tall ? 26 : 18),
        ShareDayBars(
          semanticLabel: describeChart(
            [
              for (final day in journey.days)
                ChartPoint(
                  DateFormat('MMMM d').format(day.day),
                  journey.amountOf(day),
                ),
            ],
            lead: 'By day',
            unit: 'day',
            amount: journey.byTime
                ? spokenMinutes
                : (v) => spokenCount(v, 'page'),
          ),
          bars: journey.bars(42),
          look: look,
          height: tall ? 108 : 84,
        ),
        if (env.shows(ShareDetail.dates)) ...[
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(format.format(first), style: labels),
              Text(format.format(last), style: labels),
            ],
          ),
        ],
        if (env.shows(ShareDetail.numbers)) ...[
          SizedBox(height: tall ? 22 : 14),
          ShareFigures(
            look: look,
            figures: [
              if (journey.byTime)
                (value: DetailFormat.time(journey.minutes), label: 'in all'),
              if (journey.pages > 0)
                (
                  value: DetailFormat.number(journey.pages),
                  label: journey.pages == 1 ? 'page' : 'pages',
                ),
              if (journey.byTime)
                (
                  value: DetailFormat.time((journey.minutes / days).round()),
                  label: 'a day',
                )
              else
                (
                  value: '${(journey.pages / days).round()}',
                  label: 'pages a day',
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Which book this is, for cards about something other than its cover.
class _BookLine extends StatelessWidget {
  final BookShare data;
  final ShareLook look;
  final bool rating;

  const _BookLine({
    required this.data,
    required this.look,
    required this.rating,
  });

  @override
  Widget build(BuildContext context) {
    final book = data.book;
    return Row(
      children: [
        ShareCover(
          book: book,
          semanticLabel: null,
          maxWidth: 62,
          maxHeight: 84,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  height: 1.18,
                ),
              ),
              if (book.author.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: look.muted,
                    ),
                  ),
                ),
              if (rating && book.rating > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: ShareScore(rating: book.rating, look: look, size: 19),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
