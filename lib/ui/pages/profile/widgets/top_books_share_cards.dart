import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/data/models/top_books_layout.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/ui/pages/profile/widgets/top_books_grid.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/share_page.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';

/// Opens the share page on a ranked list: the year [listKey] names, or all
/// time. [books] are best first.
Future<void> openTopBooksShare(
  BuildContext context, {
  required String listKey,
  required List<Map<String, dynamic>> books,
  required TopBooksLayout layout,
  required Color accent,
}) {
  final allTime = listKey == TopBooksStore.allTime;
  final title = allTime ? 'All time' : listKey;
  // Only what's ranked, up to what the Profile card shows: no empty slots.
  final rows = books.take(layout.places).toList();
  final ranked = [for (final row in rows) ShareBook.fromRow(row)];
  final lead = ranked.where((b) => b.hasCover).firstOrNull;

  return openSharePage(
    context,
    ShareRequest(
      content: 'top_books',
      fileName: 'top_books_${allTime ? 'all_time' : listKey}',
      text: allTime ? 'My top books of all time.' : 'My top books of $listKey.',
      seed: accent,
      coverPath: lead?.coverPath,
      cards: [
        if (ranked.length >= 3)
          ShareCard(
            id: 'podium',
            label: 'Podium',
            details: const [ShareDetail.title],
            builder: (_, env) =>
                _PodiumCard(books: ranked, title: title, env: env),
          ),
        ShareCard(
          id: 'list',
          label: 'List',
          builder: (_, env) => _ListCard(books: ranked, title: title, env: env),
        ),
        ShareCard(
          id: 'covers',
          label: 'Covers',
          builder: (_, env) => Column(
            children: [
              _Header(title: title, look: env.look),
              const SizedBox(height: 18),
              TopBooksGrid(
                books: rows,
                // The list has the titles, at a size that can be read.
                layout: layout.copyWith(showTitles: false),
                accent: env.look.accent,
                slots: rows.length,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  final String title;
  final ShareLook look;

  const _Header({required this.title, required this.look});

  static const double height = 60;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Column(
      children: [
        ShareOverline('Top books', look: look),
        Text(
          title,
          style: const TextStyle(
            fontSize: 37,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.4,
            height: 1.15,
          ),
        ),
      ],
    ),
  );
}

/// The first three on a podium, the winner half as large again.
class _PodiumCard extends StatelessWidget {
  final List<ShareBook> books;
  final String title;
  final ShareEnv env;

  const _PodiumCard({
    required this.books,
    required this.title,
    required this.env,
  });

  @override
  Widget build(BuildContext context) {
    final names = env.shows(ShareDetail.title);
    // Winner's cover 1.5× its width, its step, the header and the names.
    final room = env.box.height - _Header.height - 20 - (names ? 94 : 0);
    final scale = math.min(1.0, room / (174 + 66));

    Widget place(int i, double width, double step) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ShareCover(
          book: books[i],
          semanticLabel: names ? null : books[i].title,
          maxWidth: width * scale,
          maxHeight: width * 1.5 * scale,
        ),
        Container(
          width: (width + 8) * scale,
          height: step * scale,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: env.look.ink.withValues(alpha: i == 0 ? 0.28 : 0.17),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
          child: Text(
            '${i + 1}',
            style: TextStyle(
              fontSize: (i == 0 ? 36 : 24) * scale,
              height: 1,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );

    return Column(
      children: [
        _Header(title: title, look: env.look),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            place(1, 80, 46),
            const SizedBox(width: 3),
            place(0, 116, 66),
            const SizedBox(width: 3),
            place(2, 80, 34),
          ],
        ),
        if (names) ...[
          const SizedBox(height: 18),
          for (var i = 0; i < 3; i++)
            SizedBox(
              height: 25,
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: env.look.muted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      books[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// The ranking to read: number, cover, title, author.
class _ListCard extends StatelessWidget {
  final List<ShareBook> books;
  final String title;
  final ShareEnv env;

  const _ListCard({
    required this.books,
    required this.title,
    required this.env,
  });

  /// Below this a title is too small to read in a feed.
  static const double _minRow = 39;

  @override
  Widget build(BuildContext context) {
    final look = env.look;
    const gap = 14.0;
    final room = env.box.height - _Header.height - gap;
    final shown = math.min(books.length, (room / _minRow).floor());
    final row = math.min(82.0, room / shown);
    final size = (row * 0.3).clamp(13.5, 18.0);

    return Column(
      children: [
        _Header(title: title, look: look),
        const SizedBox(height: gap),
        for (var i = 0; i < shown; i++)
          SizedBox(
            height: row,
            child: Row(
              children: [
                SizedBox(
                  width: shown > 9 ? 32 : 27,
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: size * 1.35,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                      color: i < 3 ? look.ink : look.muted,
                    ),
                  ),
                ),
                SizedBox(
                  width: (row - 7) * 2 / 3,
                  child: Center(
                    child: ShareCover(
                      book: books[i],
                      semanticLabel: null,
                      maxWidth: (row - 7) * 2 / 3,
                      maxHeight: row - 7,
                      shadow: false,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        books[i].title,
                        maxLines: row > 70 ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: size,
                          fontWeight: FontWeight.w800,
                          height: 1.18,
                          letterSpacing: -0.2,
                        ),
                      ),
                      if (books[i].author.isNotEmpty)
                        Text(
                          books[i].author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: math.max(11, size * 0.76),
                            fontWeight: FontWeight.w500,
                            height: 1.25,
                            color: look.muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
