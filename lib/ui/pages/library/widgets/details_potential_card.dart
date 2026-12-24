import 'package:flutter/material.dart';
import 'package:read_stats/domain/library_completeness.dart';
import 'package:read_stats/ui/pages/library/widgets/library_overview.dart';
import 'package:read_stats/ui/pages/library/widgets/link_states.dart';
import 'package:read_stats/ui/themes/app_theme.dart';

/// Where Open Library checking stands on Library health.
typedef OpenLibraryCheckState = ({
  /// What Open Library has for each checked book, by id.
  Map<int, Set<String>> available,

  /// Books missing a detail Open Library could fill, with something to
  /// look them up by, that haven't been checked yet.
  int toCheck,

  /// Books missing such a detail with nothing to look them up by: they
  /// need linking first.
  int needLinking,

  /// While checking: how far it has got.
  ({int done, int of})? progress,

  /// Why the last check stopped short, if it did.
  String? error,
});

/// The details filled in now, and — once Open Library has been checked —
/// what they could be with everything it has: one bar, solid to where the
/// library is and lighter on to where it could be, with "72% → 91%" above
/// it. Before a check, the button to run one; during, its progress (the
/// lighter part grows as answers come in); after, how many details for how
/// many books, and the button to show those books.
class DetailsPotentialCard extends StatelessWidget {
  final LibraryCompleteness library;
  final OpenLibraryCheckState check;
  final VoidCallback onCheck;
  final VoidCallback onCancel;

  /// Shows the books Open Library has more for.
  final VoidCallback onShowAddable;

  /// Opens the review of everything Open Library could add.
  final VoidCallback onReviewAll;

  const DetailsPotentialCard({
    super.key,
    required this.library,
    required this.check,
    required this.onCheck,
    required this.onCancel,
    required this.onShowAddable,
    required this.onReviewAll,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final total = library.books.length;
    final now = library.filledShare;
    final nowColor = shareColor(cs, now);
    final available = check.available;
    final checked = available.isNotEmpty;
    final could = library.potentialShare(available);
    final couldColor = shareColor(cs, could);
    final checking = check.progress != null;
    final addable = library.potentialFilled(available) - library.filled;
    final addableBooks = library.books
        .where((b) => b.addable(available[b.id]) > 0)
        .length;
    final green = linkStyle(cs, OpenLibraryLink.edition).color;

    final big = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
    );

    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Now → could be ──────────────────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    'Details filled in',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${(now * 100).floor()}%',
                  style: big?.copyWith(color: nowColor),
                ),
                if (checked && addable > 0) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.arrow_forward, size: 16, color: muted),
                  ),
                  Text(
                    '${(could * 100).floor()}%',
                    style: big?.copyWith(color: couldColor),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            _PotentialBar(
              now: now,
              could: checked ? could : now,
              nowColor: nowColor,
              couldColor: couldColor,
            ),
            const SizedBox(height: 6),
            Text(
              '${library.filled} of ${library.possible} details · '
              '${library.complete} of $total '
              '${total == 1 ? 'book' : 'books'} complete',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),

            // ── The check ───────────────────────────────────────────────
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            if (checking)
              _checkingRow(theme, check.progress!)
            else ...[
              Text(
                _summary(
                  checked: checked,
                  addable: addable,
                  addableBooks: addableBooks,
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: check.error != null ? cs.error : muted,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (addableBooks > 0) ...[
                    FilledButton.icon(
                      onPressed: onReviewAll,
                      style: FilledButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: Text('Review and add $addable'),
                    ),
                    TextButton(
                      onPressed: onShowAddable,
                      child: Text(
                        'Show $addableBooks '
                        '${addableBooks == 1 ? 'book' : 'books'}',
                      ),
                    ),
                  ],
                  if (check.toCheck > 0 && checked)
                    TextButton.icon(
                      onPressed: onCheck,
                      icon: const Icon(Icons.manage_search, size: 18),
                      label: Text(
                        check.error != null
                            ? 'Try again'
                            : 'Check ${check.toCheck} more',
                      ),
                    )
                  else if (check.toCheck > 0)
                    FilledButton.tonalIcon(
                      style: AppTheme.tonalButton(context),
                      onPressed: onCheck,
                      icon: const Icon(Icons.manage_search, size: 18),
                      label: Text(
                        check.error != null
                            ? 'Try again'
                            : 'Check Open Library',
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _summary({
    required bool checked,
    required int addable,
    required int addableBooks,
  }) {
    final linkFirst = check.needLinking == 0
        ? ''
        : ' ${check.needLinking} more '
              '${check.needLinking == 1 ? 'needs' : 'need'} linking before '
              '${check.needLinking == 1 ? 'it' : 'they'} can be checked.';
    if (check.error != null) {
      return "Couldn't finish checking: ${check.error}";
    }
    if (!checked) {
      return check.toCheck > 0
          ? 'See how much Open Library could fill in for you. This looks up '
                'the ${check.toCheck} '
                '${check.toCheck == 1 ? 'book' : 'books'} missing details '
                "and changes nothing.$linkFirst"
          : check.needLinking > 0
          ? 'Link the ${check.needLinking} '
                '${check.needLinking == 1 ? 'book' : 'books'} missing details '
                'to see what Open Library has for them.'
          : 'Nothing Open Library could fill in is missing.';
    }
    if (addable == 0) {
      return 'Open Library has nothing more for the books checked.$linkFirst';
    }
    return 'Open Library has $addable more '
        '${addable == 1 ? 'detail' : 'details'} for $addableBooks '
        '${addableBooks == 1 ? 'book' : 'books'}. Review them to add all at '
        "once; nothing changes until you do.$linkFirst";
  }

  Widget _checkingRow(ThemeData theme, ({int done, int of}) progress) {
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            value: progress.of == 0 ? null : progress.done / progress.of,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Checking Open Library… ${progress.done} of ${progress.of}',
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ),
        TextButton(onPressed: onCancel, child: const Text('Stop')),
      ],
    );
  }
}

/// Solid to [now]; lighter, in [couldColor], on to [could].
class _PotentialBar extends StatelessWidget {
  final double now;
  final double could;
  final Color nowColor;
  final Color couldColor;

  const _PotentialBar({
    required this.now,
    required this.could,
    required this.nowColor,
    required this.couldColor,
  });

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(
      context,
    ).colorScheme.onSurfaceVariant.withValues(alpha: 0.15);
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 10,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: track),
            FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: could.clamp(0.0, 1.0),
              child: ColoredBox(color: couldColor.withValues(alpha: 0.4)),
            ),
            FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: now.clamp(0.0, 1.0),
              child: ColoredBox(color: nowColor),
            ),
          ],
        ),
      ),
    );
  }
}
