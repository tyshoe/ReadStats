import 'package:flutter/material.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/ui/pages/library/widgets/link_states.dart';
import 'package:read_stats/ui/widgets/edition_completeness.dart';

/// The colour of a library-wide share, on the books' own amber-to-green
/// scale: counted in tenths, so 70% sits where 7/10 details would, and
/// only 100% is the "done" colour.
Color shareColor(ColorScheme cs, double share) =>
    EditionCompletenessBadge.colorFor(cs, (share * 10).floor(), 10);

/// The library at a glance, led by what fills it in for the reader: how
/// much of it is linked to Open Library, since a linked book's details come
/// from there with a tap rather than being typed. One ring, green for books
/// fully linked and lime for those linked without their edition, the three
/// counts beside each other in their colours, and the next step — the
/// unlinked books, or those still missing an edition. Below it, smaller,
/// [details]: what that has added up to.
class LibraryOverview extends StatelessWidget {
  final LibraryCompleteness library;

  /// Shows the books not linked, or (with [OpenLibraryLink.work]) those
  /// linked without an edition.
  final ValueChanged<OpenLibraryLink> onShow;

  /// Starts linking every book not fully linked, one at a time.
  final VoidCallback onLinkOneByOne;

  /// What linking adds up to, under the card: the details filled in now
  /// and what they could be.
  final Widget details;

  const LibraryOverview({
    super.key,
    required this.library,
    required this.onShow,
    required this.onLinkOneByOne,
    required this.details,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final total = library.books.length;
    final full = library.count(OpenLibraryLink.edition);
    final workOnly = library.count(OpenLibraryLink.work);
    final notLinked = total - library.linked;
    final viaIsbn = library.count(OpenLibraryLink.isbn);
    final linkedPercent = (library.linkedShare * 100).floor();
    final green = linkStyle(cs, OpenLibraryLink.edition).color;
    final lime = linkStyle(cs, OpenLibraryLink.work).color;
    void explain() => showLinkStatesSheet(context: context, library: library);

    // The next step: link what isn't, then give editions to what has none.
    final String? nudge;
    final String? action;
    final OpenLibraryLink? target;
    if (notLinked > 0) {
      nudge =
          'Link each to its edition and Open Library fills in the cover, '
          "pages, ISBN and more, so there's less to type."
          '${viaIsbn == 0 ? '' : ' ${viaIsbn == notLinked ? 'All' : '$viaIsbn'} '
                    '${viaIsbn == 1 ? 'has an ISBN' : 'have ISBNs'}, which '
                    '${viaIsbn == 1 ? 'finds its edition' : 'find their editions'} '
                    'straight away.'}';
      action = 'Show $notLinked';
      target = OpenLibraryLink.none;
    } else if (workOnly > 0) {
      nudge =
          'Link these to their editions and Open Library can fill in their '
          'covers, pages and ISBNs too.';
      action = 'Show $workOnly';
      target = OpenLibraryLink.work;
    } else {
      nudge = null;
      action = null;
      target = null;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Linked to Open Library ────────────────────────────────────
        Material(
          color: cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                button: true,
                child: InkWell(
                  onTap: explain,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
                    child: Row(
                      children: [
                        _LinkRing(
                          full: total == 0 ? 0 : full / total,
                          linked: library.linkedShare,
                          fullColor: green,
                          workColor: lime,
                          label: '$linkedPercent%',
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Linked to Open Library',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                notLinked == 0 && workOnly == 0
                                    ? 'Every book is fully linked'
                                    : '${library.linked} of $total '
                                          '${total == 1 ? 'book' : 'books'}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.info, size: 18, color: muted),
                      ],
                    ),
                  ),
                ),
              ),

              // The three counts, each in its state's colour.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    _Count(count: full, label: 'Fully linked', color: green),
                    _Count(count: workOnly, label: 'No edition', color: lime),
                    _Count(
                      count: notLinked,
                      label: 'Not linked',
                      color: notLinked == 0 ? muted : cs.onSurface,
                    ),
                  ],
                ),
              ),

              if (nudge != null) ...[
                const SizedBox(height: 12),
                const Divider(height: 1, indent: 16, endIndent: 16),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Text(
                    nudge,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
                // Linking them one at a time, each reviewed — or the list,
                // to pick and choose.
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: onLinkOneByOne,
                          icon: const Icon(Icons.link, size: 18),
                          label: Text(
                            'Link ${notLinked + workOnly} one by one',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => onShow(target!),
                        child: Text(action!),
                      ),
                    ],
                  ),
                ),
              ] else
                const SizedBox(height: 16),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // ── Details filled in ─────────────────────────────────────────
        details,
      ],
    );
  }
}

/// Two arcs on one track: green to the share fully linked, lime on to the
/// share linked at all, with the linked percentage inside.
class _LinkRing extends StatelessWidget {
  final double full;
  final double linked;
  final Color fullColor;
  final Color workColor;
  final String label;

  const _LinkRing({
    required this.full,
    required this.linked,
    required this.fullColor,
    required this.workColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox.square(
      dimension: 76,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: CircularProgressIndicator(
              value: linked,
              strokeWidth: 8,
              strokeCap: StrokeCap.butt,
              color: workColor,
              backgroundColor: theme.colorScheme.onSurfaceVariant.withValues(
                alpha: 0.15,
              ),
            ),
          ),
          ExcludeSemantics(
            child: CircularProgressIndicator(
              value: full,
              strokeWidth: 8,
              strokeCap: StrokeCap.butt,
              color: fullColor,
              backgroundColor: Colors.transparent,
            ),
          ),
          Center(
            child: Text(
              label,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A big number in its colour over what it counts, a third of the row.
class _Count extends StatelessWidget {
  final int count;
  final String label;
  final Color color;

  const _Count({required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: theme.textTheme.titleLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
