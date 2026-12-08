import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The Series page's open "Add a book" panel: number and title, then the
/// three ways in — search online, link a book already owned, or hold the
/// number with a placeholder.
class SeriesAddPanel extends StatelessWidget {
  final TextEditingController numberController;
  final TextEditingController titleController;
  final VoidCallback onClose;
  final VoidCallback onSearch;
  final VoidCallback onLibrary;
  final VoidCallback onPlaceholder;

  const SeriesAddPanel({
    super.key,
    required this.numberController,
    required this.titleController,
    required this.onClose,
    required this.onSearch,
    required this.onLibrary,
    required this.onPlaceholder,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    InputDecoration field(String label, {String? prefix}) => InputDecoration(
          labelText: label,
          prefixText: prefix,
          isDense: true,
          filled: true,
          fillColor: cs.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Add a book', style: theme.textTheme.titleSmall),
              const Spacer(),
              IconButton(
                tooltip: 'Cancel',
                icon: const Icon(Icons.close),
                onPressed: onClose,
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 76,
                child: TextField(
                  controller: numberController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: field('No.', prefix: '#'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: titleController,
                  textCapitalization: TextCapitalization.words,
                  decoration: field('Title (optional)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onSearch,
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Search'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onLibrary,
                  icon: const Icon(Icons.library_books, size: 18),
                  label: const Text('Library'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: onPlaceholder,
            icon: const Icon(Icons.schedule, size: 18),
            label: const Text('Save as placeholder'),
          ),
          const SizedBox(height: 6),
          Text(
            'For a book that isn\'t out yet, or you don\'t have.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
