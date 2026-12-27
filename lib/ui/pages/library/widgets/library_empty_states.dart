import 'package:flutter/material.dart';

/// The library with no books at all: sends the reader to the page's own +
/// button, shown in the words and set off by a [PulseRings], so adding the
/// first book is learned where every later one is added. Under it, quieter,
/// the ways to start with a whole library.
class EmptyLibrary extends StatelessWidget {
  /// Brings books in from another app.
  final VoidCallback onImport;

  /// Fills the library with the demo one.
  final VoidCallback onDemo;

  const EmptyLibrary({
    super.key,
    required this.onImport,
    required this.onDemo,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              'Add your first book',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Tap '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.add,
                        size: 18,
                        color: theme.colorScheme.onPrimary,
                      ),
                    ),
                  ),
                  const TextSpan(text: ' to get started'),
                ],
              ),
              semanticsLabel: 'Tap Add book to get started',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            TextButton(
              onPressed: onImport,
              child: const Text('Import from Another App'),
            ),
            TextButton(
              onPressed: onDemo,
              child: const Text('Explore with Demo Data'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Books exist, but none are showing: why, by what's narrowing the list.
class NoMatchingBooks extends StatelessWidget {
  final bool searching;

  /// Only a shelf is selected — no search, no other filter — so the shelf
  /// itself is empty.
  final bool shelfEmpty;

  const NoMatchingBooks({
    super.key,
    required this.searching,
    required this.shelfEmpty,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final IconData icon = searching
        ? Icons.search_off_rounded
        : shelfEmpty
        ? Icons.library_books_outlined
        : Icons.filter_list_off_rounded;
    final String message = searching
        ? 'No books match your search.'
        : shelfEmpty
        ? 'No books on this shelf yet.'
        : 'No books match the active filters.';
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            message,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
