import 'package:flutter/material.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/ui/widgets/large_text.dart';

/// Which edition of the book this is, and the way to pick another: a
/// search finds the book, not the reader's copy of it.
class EditionRow extends StatelessWidget {
  final BookEdition? edition;
  final VoidCallback onTap;

  /// Opens the "Update from Open Library" page, shown as a button under
  /// the row — apart from it, since picking another edition is a different
  /// thing. Null hides it.
  final VoidCallback? onUpdate;

  const EditionRow({
    super.key,
    required this.edition,
    required this.onTap,
    this.onUpdate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final edition = this.edition;
    final muted = theme.colorScheme.onSurfaceVariant;
    final String label;
    if (edition == null) {
      label = 'Choose the one you own';
    } else if (edition.summary.isNotEmpty) {
      label = edition.summary;
    } else if (edition.isbn != null) {
      label = 'ISBN ${edition.isbn}';
    } else {
      label = edition.title.isEmpty ? 'Chosen' : edition.title;
    }
    final row = Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        container: true,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                Icon(Icons.auto_stories, size: 20, color: muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Edition',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                      Text(
                        label,
                        maxLines: linesOf(context),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: edition == null ? muted : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
    if (onUpdate == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row,
        TextButton.icon(
          onPressed: onUpdate,
          icon: const Icon(Icons.sync, size: 18),
          label: const Text('Update from Open Library'),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(56, 32),
          ),
        ),
      ],
    );
  }
}
