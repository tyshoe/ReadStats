import 'package:flutter/material.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:url_launcher/url_launcher.dart';

/// The book's links to Open Library — the work (the book in every edition)
/// and the reader's own edition, each opening its page there — and the way
/// to update the book from them. Links read as rows and the update as a
/// button, so the two never look alike.
class BookOpenLibrarySection extends StatelessWidget {
  final Map<String, dynamic> book;

  /// Opens the "Update from Open Library" page; null hides the button.
  final VoidCallback? onUpdate;

  const BookOpenLibrarySection({
    super.key,
    required this.book,
    required this.onUpdate,
  });

  /// Whether [book] has anything to show here.
  static bool hasLinks(Map<String, dynamic> book) =>
      _workId(book) != null ||
      _editionId(book) != null ||
      BookSearchService.asIsbn(book['isbn'] as String? ?? '') != null;

  static String? _workId(Map<String, dynamic> book) => RegExp(
    r'OL\d+W',
  ).firstMatch(book['open_library_key'] as String? ?? '')?.group(0);

  static String? _editionId(Map<String, dynamic> book) => RegExp(
    r'OL\d+M',
  ).firstMatch(book['open_library_edition_key'] as String? ?? '')?.group(0);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final workId = _workId(book);
    final editionId = _editionId(book);
    final isbn = BookSearchService.asIsbn(book['isbn'] as String? ?? '');

    final rows = <Widget>[
      if (workId != null)
        _LinkRow(
          icon: Icons.auto_stories,
          label: 'Work',
          value: workId,
          hint: 'Every edition of this book',
          path: '/works/$workId',
        ),
      if (editionId != null)
        _LinkRow(
          icon: Icons.book,
          label: 'Edition',
          value: editionId,
          hint: 'Your copy',
          path: '/books/$editionId',
        )
      // Open Library forwards an ISBN to its edition's page.
      else if (isbn != null)
        _LinkRow(
          icon: Icons.book,
          label: 'Edition',
          value: 'ISBN $isbn',
          hint: 'Not linked yet',
          path: '/isbn/$isbn',
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DetailHeading('Open Library'),
        DetailCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...rows,
              if (onUpdate != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: FilledButton.tonalIcon(
                    onPressed: onUpdate,
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Update from Open Library'),
                  ),
                ),
              if (workId == null && editionId == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                  child: Text(
                    'Updating links this book to Open Library.',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A link to one Open Library page: what it is, its id, and an arrow out.
class _LinkRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String hint;
  final String path;

  const _LinkRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.hint,
    required this.path,
  });

  Future<void> _open() async {
    AnalyticsService.instance.openLibraryOpened();
    await launchUrl(
      Uri.https('openlibrary.org', path),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: _open,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 20, color: muted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$label · $hint',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.open_in_new, size: 18, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }
}
