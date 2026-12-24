import 'package:flutter/material.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/ui/pages/series/widgets/series_strip.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// How many of the details the app fills in an edition has, as a small
/// badge in the row's text rather than a column beside it: a ring that
/// fills with the count, then "6/7 · no format" — what's missing, which a
/// row listing what's there can't show — or "All details". Its colour runs
/// with the count (see [colorFor]). Tapping it explains, and [onUse]
/// (where the edition can be chosen) offers to use it.
class EditionCompletenessBadge extends StatelessWidget {
  final BookEdition edition;
  final VoidCallback? onUse;

  const EditionCompletenessBadge({
    super.key,
    required this.edition,
    this.onUse,
  });

  /// The "done" colour for a complete edition — the one that leaves
  /// nothing to type. Any other climbs from amber through yellow to lime
  /// with its count, one scale that stops short of green, so even one
  /// detail short still reads apart from complete. Never red, since a thin
  /// record still saves typing.
  ///
  /// Nearly every edition has a publisher and year, and most an ISBN and
  /// language (99%, 99%, 87%, 87% of 36,000 editions of 186 books), so
  /// [_floor] details is the common minimum and the warm scale spans the
  /// counts above it: 4/7 gold, 5/7 yellow, 6/7 lime, then green. A
  /// little darker than pure yellow, so the count inside stays readable on
  /// a light page.
  static Color colorFor(ColorScheme cs, int has, int of) {
    if (has >= of) return seriesFinishedColor(cs);
    final steps = of - 1 - _floor;
    final t = steps <= 0 ? 1.0 : ((has - _floor) / steps).clamp(0.0, 1.0);
    return HSLColor.fromAHSL(1, 30 + (80 - 30) * t, 0.8, 0.45).toColor();
  }

  static const _floor = 3;

  /// "6/7 · no format", "5/7 · no cover, format", "4/7 · no cover, format
  /// +1" — the first two missing, by name.
  static String labelFor(int of, List<String> missing) {
    if (missing.isEmpty) return 'All details';
    final names = missing.map((m) => m.toLowerCase());
    final named = names.take(2).join(', ');
    final more = missing.length > 2 ? ' +${missing.length - 2}' : '';
    return '${of - missing.length}/$of · no $named$more';
  }

  @override
  Widget build(BuildContext context) {
    final checks = edition.detailChecks;
    return CompletenessPill(
      of: checks.length,
      missing: [
        for (final c in checks)
          if (!c.has) c.label,
      ],
      onTap: () => showEditionCompletenessSheet(
        context: context,
        edition: edition,
        onUse: onUse,
      ),
    );
  }
}

/// The ring-and-count pill itself: a ring that fills with how many of [of]
/// details are there, coloured by [EditionCompletenessBadge.colorFor], and
/// "6/7 · no format" or "All details" beside it. Used for editions and for
/// the reader's own books.
class CompletenessPill extends StatelessWidget {
  final int of;
  final List<String> missing;
  final VoidCallback? onTap;

  const CompletenessPill({
    super.key,
    required this.of,
    required this.missing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final has = of - missing.length;
    final color = EditionCompletenessBadge.colorFor(cs, has, of);
    final radius = BorderRadius.circular(12);
    final pill = Semantics(
      button: onTap != null,
      label: has == of ? 'All $of details' : '$has of $of details',
      hint: onTap == null ? null : 'Shows which ones',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: color.withValues(alpha: 0.14),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 3, 9, 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 13,
                  child: CircularProgressIndicator(
                    value: of == 0 ? 1 : has / of,
                    strokeWidth: 2.5,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.25),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    EditionCompletenessBadge.labelFor(of, missing),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: cs.readable(color),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return onTap == null ? pill : TapArea(child: pill);
  }
}

/// Each detail the count looks at — ticked with what the edition has, or
/// marked missing — and one line on what isn't counted. With [onUse], the
/// header offers to use this edition; without, it just closes.
Future<void> showEditionCompletenessSheet({
  required BuildContext context,
  required BookEdition edition,
  VoidCallback? onUse,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final cs = theme.colorScheme;
      final muted = cs.onSurfaceVariant;
      final checks = edition.detailChecks;
      final has = checks.where((c) => c.has).length;
      final complete = has == checks.length;
      final done = seriesFinishedColor(cs);

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Handle bar ────────────────────────────────────────────────
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: muted.withAlpha(80),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // ── Header ────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (complete) ...[
                            Icon(Icons.check_circle, color: done, size: 22),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Semantics(
                              header: true,
                              child: Text(
                                complete
                                    ? 'All ${checks.length} details'
                                    : '$has of ${checks.length} details',
                                style: theme.textTheme.titleLarge,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        complete
                            ? 'This edition fills in everything for you'
                            : 'What this edition fills in for you',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    onUse?.call();
                  },
                  child: Text(onUse == null ? 'Done' : 'Use this edition'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),

          // ── Checks ────────────────────────────────────────────────────
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.6,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                for (final check in checks)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          check.has ? Icons.check_circle : Icons.cancel,
                          size: 20,
                          color: check.has
                              ? done
                              : muted.withValues(alpha: 0.6),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          check.label,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: check.has ? null : muted,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: !check.has
                                ? Text(
                                    'Missing',
                                    style: theme.textTheme.bodyMedium
                                        ?.copyWith(color: muted),
                                  )
                                : check.value == null
                                // The cover, shown rather than named.
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: Image.network(
                                      edition.thumbnailUrl!,
                                      semanticLabel: 'Included',
                                      width: 24,
                                      height: 36,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  )
                                : Text(
                                    check.value!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium
                                        ?.copyWith(color: muted),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    'Author, series and description come from the book, so '
                    "every edition has them and they aren't counted."
                    '${edition.bookTypeId == BookType.audiobook ? " Open Library rarely has an audiobook's length, so that isn't either." : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      );
    },
  );
}
