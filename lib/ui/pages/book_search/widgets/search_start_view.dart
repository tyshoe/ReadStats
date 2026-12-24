import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';

/// The search screen before a search: the reader's recent searches (those
/// matching what's typed so far) right under the search box, or tips for
/// searching when there are none. The other ways to add a book are in
/// [SearchAddBar] at the bottom.
class SearchStartView extends StatelessWidget {
  const SearchStartView({
    super.key,
    required this.recent,
    required this.typed,
    required this.onRecent,
    required this.onRemoveRecent,
    required this.onClearRecent,
  });

  final List<String> recent;

  /// What's in the search box, to narrow [recent] to.
  final String typed;
  final ValueChanged<String> onRecent;
  final ValueChanged<String> onRemoveRecent;
  final VoidCallback onClearRecent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filter = typed.trim().toLowerCase();
    final shown = [
      for (final q in recent)
        if (filter.isEmpty || q.toLowerCase().contains(filter)) q,
    ];
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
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
              onTap: () => onRecent(q),
            ),
        ] else if (recent.isEmpty)
          const _Tips(),
      ],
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
                    backgroundColor: theme.colorScheme.accentFill,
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

/// What a first search can't guess: the shortcuts the search box takes.
class _Tips extends StatelessWidget {
  const _Tips();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tip(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Search Tips',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          tip(Icons.search, 'Search by title, author, or both together'),
          tip(
            Icons.numbers,
            'Type an ISBN to go straight to that exact edition',
          ),
          tip(
            Icons.filter_list,
            'Narrow to a title, author or subject with the filters that '
                'appear as you type',
          ),
        ],
      ),
    );
  }
}
