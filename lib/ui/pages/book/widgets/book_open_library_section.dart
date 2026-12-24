import 'package:flutter/material.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/book_search_service.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

/// The book's links to Open Library — the work (the book in every edition)
/// and the reader's own edition, each opening its page there — and the way
/// to update the book from them. Links read as rows and the update as a
/// button, so the two never look alike. A book not linked yet shows no
/// links, just what linking does and the button to do it.
class BookOpenLibrarySection extends StatelessWidget {
  final Map<String, dynamic> book;

  /// Opens the "Update from Open Library" page; null hides the button.
  final VoidCallback? onUpdate;

  const BookOpenLibrarySection({
    super.key,
    required this.book,
    required this.onUpdate,
  });

  /// Whether [book] has anything to show here: a link, or an ISBN to link
  /// it by.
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
    final workId = _workId(book);
    final editionId = _editionId(book);
    final linked = workId != null || editionId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DetailHeading('Open Library'),
        DetailCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: linked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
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
                      ),
                    if (onUpdate != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                        child: FilledButton.tonalIcon(
                          style: AppTheme.tonalButton(context),
                          onPressed: onUpdate,
                          icon: const Icon(Icons.sync, size: 18),
                          label: const Text('Update from Open Library'),
                        ),
                      ),
                  ],
                )
              : _NotLinked(onLink: onUpdate),
        ),
      ],
    );
  }
}

/// A book with no Open Library record yet: what linking it does, and the
/// button that does it (the update page, which finds it by its ISBN).
class _NotLinked extends StatelessWidget {
  final VoidCallback? onLink;

  const _NotLinked({required this.onLink});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.link_off, size: 20, color: muted),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Not linked yet',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Link it to fill in missing details like the cover, '
                      'series and description from its ISBN.',
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onLink != null) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              style: AppTheme.tonalButton(context),
              onPressed: onLink,
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Link to Open Library'),
            ),
          ],
        ],
      ),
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
    return Semantics(
      link: true,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
      ),
    );
  }
}
