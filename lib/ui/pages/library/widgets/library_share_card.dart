import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/share_page.dart';
import 'package:read_stats/ui/pages/share/widgets/share_parts.dart';

/// Opens the share page on the Library's list as it is filtered now: its
/// covers on shelves under [title]. What doesn't fit becomes a "+12".
Future<void> openLibraryShare(
  BuildContext context, {
  required String title,
  required List<Map<String, dynamic>> books,
}) {
  final shown = [for (final row in books) ShareBook.fromRow(row)];
  // A long list needs the room for more books.
  final rated = shown.length <= 20 && shown.any((b) => b.rating > 0);
  return openSharePage(
    context,
    ShareRequest(
      content: 'library',
      fileName: 'library',
      text: '$title.',
      seed: Theme.of(context).colorScheme.primary,
      coverPath: shown.where((b) => b.hasCover).firstOrNull?.coverPath,
      cards: [
        ShareCard(
          id: 'shelves',
          label: 'Shelves',
          details: [
            ShareDetail.title,
            ShareDetail.numbers,
            if (rated) ShareDetail.rating,
          ],
          builder: (_, env) {
            final named = env.shows(ShareDetail.title);
            final counted = env.shows(ShareDetail.numbers);
            final header =
                (named ? 40.0 : 0.0) +
                (counted ? 21 : 0) +
                (named || counted ? 18 : 0);
            return Column(
              children: [
                if (named)
                  SizedBox(
                    height: 40,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 31,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                if (counted)
                  SizedBox(
                    height: 21,
                    child: Text(
                      shown.length == 1 ? '1 book' : '${shown.length} books',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: env.look.muted,
                      ),
                    ),
                  ),
                if (named || counted) const SizedBox(height: 18),
                ShareShelves(
                  books: shown,
                  look: env.look,
                  ratings: rated && env.shows(ShareDetail.rating),
                  box: Size(env.box.width, env.box.height - header),
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
