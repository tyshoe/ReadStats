import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/services/book_search_service.dart';

/// The search screen before a search: a row to run it as soon as something is
/// typed, then the reader's recent searches (those matching what's typed so
/// far), or what can be searched by when there are none. The other ways to add
/// a book are in [SearchAddBar] at the bottom.
class SearchStartView extends StatelessWidget {
  const SearchStartView({
    super.key,
    required this.recent,
    required this.typed,
    required this.onSearch,
    required this.onRemoveRecent,
    required this.onClearRecent,
  });

  final List<String> recent;

  /// What's in the search box: searched for from the first row, and what
  /// [recent] is narrowed to.
  final String typed;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onRemoveRecent;
  final VoidCallback onClearRecent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = typed.trim();
    final filter = text.toLowerCase();
    final shown = [
      for (final q in recent)
        if (filter.isEmpty || q.toLowerCase().contains(filter)) q,
    ];
    // For the rows to show a tap on: the page is painted over the scaffold's.
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          // The keyboard's own search key is easy to miss, and goes with the
          // keyboard.
          if (text.isNotEmpty)
            ListTile(
              leading: Icon(Icons.search, color: theme.colorScheme.primary),
              title: Text(
                BookSearchService.asIsbn(text) == null
                    ? 'Search for “$text”'
                    : 'Find ISBN $text',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => onSearch(text),
            ),
          if (shown.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent Searches',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (filter.isEmpty)
                    TextButton(
                      onPressed: onClearRecent,
                      child: const Text('Clear'),
                    ),
                ],
              ),
            ),
            for (final q in shown)
              ListTile(
                leading: Icon(
                  Icons.history,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'Remove',
                  color: theme.colorScheme.onSurfaceVariant,
                  onPressed: () => onRemoveRecent(q),
                ),
                onTap: () => onSearch(q),
              ),
          ] else if (text.isEmpty)
            const _SearchBy(),
        ],
      ),
    );
  }
}

/// The other two ways to add a book, along the bottom where a thumb
/// reaches them — just above the keyboard while it's up. Scanning is the
/// main one (quicker, and it finds the exact edition), on the right; typing
/// it all in is the fallback.
class SearchAddBar extends StatelessWidget {
  const SearchAddBar({
    super.key,
    required this.accent,
    required this.onScan,
    required this.onAddManually,
  });

  final Color accent;
  final VoidCallback onScan;
  final VoidCallback onAddManually;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onAddManually,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.edit, size: 18),
                  label: const Text('Add Manually'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: onScan,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(
                    FluentIcons.barcode_scanner_24_regular,
                    size: 20,
                  ),
                  label: const Text('Scan Barcode'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the search box takes, before there are recent searches to show.
class _SearchBy extends StatelessWidget {
  const _SearchBy();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Search By',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          const _Way(
            Icons.menu_book,
            'Title or Author',
            'Or both, like “emma austen”',
          ),
          const _Way(
            Icons.numbers,
            'ISBN',
            'The number by the barcode, for your exact edition',
          ),
        ],
      ),
    );
  }
}

class _Way extends StatelessWidget {
  const _Way(this.icon, this.title, this.text);

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: muted),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyLarge),
                Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
