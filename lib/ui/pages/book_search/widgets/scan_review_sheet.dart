import 'dart:io';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:read_stats/data/models/tag.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/ui/pages/book/book_form_page.dart';
import 'package:read_stats/ui/pages/book/book_tag_editor_page.dart';
import 'package:read_stats/ui/pages/book_search/widgets/scan_queue.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// Review list shown after tapping "Review". Lets the user pick which scans
/// to keep, tap a book to edit it in the full form (or fill in one Open
/// Library didn't know), and apply shared tags before saving. Follows the
/// queue as it changes, so a lookup that lands while it's open shows up.
class ScanReviewSheet extends StatefulWidget {
  const ScanReviewSheet({
    super.key,
    required this.queue,
    required this.settingsViewModel,
    required this.onRetry,
    required this.onSaveAll,
  });

  final ScanQueue queue;
  final SettingsViewModel settingsViewModel;

  /// Looks an unreachable book up again.
  final void Function(ScanItem) onRetry;
  final Future<void> Function(List<int> tagIds) onSaveAll;

  @override
  State<ScanReviewSheet> createState() => _ScanReviewSheetState();
}

class _ScanReviewSheetState extends State<ScanReviewSheet> {
  final TagRepository _tagRepo = TagRepository();
  final Set<int> _tagIds = {};
  Map<int, String> _tagNames = {};
  bool _saving = false;

  ScanQueue get _queue => widget.queue;

  @override
  void initState() {
    super.initState();
    _loadTagNames();
  }

  Future<void> _loadTagNames() async {
    final tags = await _tagRepo.getAllTags();
    if (!mounted) return;
    setState(() => _tagNames = {for (final Tag t in tags) t.id!: t.name});
  }

  Future<void> _openEditor(ScanItem item) async {
    final result = item.result;
    await Navigator.of(context).push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => BookFormPage(
          searchResult: result,
          settingsViewModel: widget.settingsViewModel,
          onSave: (_) {},
          // The cover this book already has, when there is one to hand over:
          // one the edit screen returned before, or the lookup's once it is
          // down. Otherwise the form fetches the lookup's itself.
          initialCover: item.cover.value,
          coverSettled: item.coverEdited || item.cover.value != null,
          initialTagIds: item.tagIds,
          initialData: {
            'title': item.title,
            'author': item.author,
            'isbn': item.isbnValue,
            'page_count': item.pageCount,
            'book_type_id': item.bookTypeId,
            'shelf_id': item.shelfId,
            'rating': item.rating,
            'is_favorite': item.isFavorite ? 1 : 0,
            'series_name': item.seriesName,
            'series_position': item.seriesPosition,
            // Only once the edit screen has set one; until then the form
            // works it out from the format.
            'cover_shape': item.editedData?['cover_shape'],
            // The edition an earlier edit picked, so a second edit keeps it
            // rather than going back to the scanned one.
            'open_library_edition_key':
                item.editedData?['open_library_edition_key'],
            'edition_publisher': item.editedData?['edition_publisher'],
            'edition_year': item.editedData?['edition_year'],
            'first_published': item.editedData?['first_published'],
            'description': item.editedData?['description'] ?? item.description,
            'language': item.editedData?['language'],
          },
          onSubmitData: (data, cover, tagIds) {
            final wasNeeded = item.needsDetails;
            item.editedData = data;
            // Mirror the fields shown on the review row / used for save defaults.
            item.title = (data['title'] as String?) ?? item.title;
            item.author = (data['author'] as String?) ?? item.author;
            item.isbnValue = (data['isbn'] as String?) ?? '';
            item.pageCount = data['page_count'] as int?;
            item.bookTypeId = (data['book_type_id'] as int?) ?? item.bookTypeId;
            item.shelfId = (data['shelf_id'] as int?) ?? item.shelfId;
            item.rating = (data['rating'] as num?)?.toDouble();
            item.isFavorite = data['is_favorite'] == 1;
            item.seriesName = data['series_name'] as String?;
            item.seriesPosition = (data['series_position'] as num?)?.toDouble();
            item.coverEdited = true;
            item.cover.value = cover;
            item.tagIds = tagIds.toSet();
            // A book just filled in is one the reader means to add.
            if (wasNeeded) item.selected = true;
            _queue.changed();
            // The title or author may now match a book already kept.
            BookRepository().doesBookExist(item.title, item.author).then((d) {
              item.isDuplicate = d;
              // Closed, it may have gone with the scanner and its queue.
              if (mounted) _queue.changed();
            });
          },
        ),
      ),
    );
  }

  Future<void> _editTags() async {
    final result = await showTagSelectorSheet(
      context: context,
      initialSelectedTagIds: _tagIds,
      tagRepository: _tagRepo,
      settingsViewModel: widget.settingsViewModel,
    );
    if (result == null || !mounted) return;
    setState(() {
      _tagIds
        ..clear()
        ..addAll(result);
    });
    _loadTagNames(); // pick up any tags created inside the sheet
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await widget.onSaveAll(_tagIds.toList());
    // Still here only if some couldn't be saved and the sheet stayed.
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // A tall, fixed-height sheet so the list can scroll under a pinned footer.
    // Shrink to fit above the keyboard when one is up.
    final maxAvail = media.size.height - media.viewPadding.top - keyboard - 8;
    final sheetHeight = (media.size.height * 0.9).clamp(0.0, maxAvail);
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: sheetHeight,
        child: ListenableBuilder(
          listenable: _queue,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withAlpha(80),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _header(theme),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildTagRow(theme),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  children: [
                    for (final isbn in _queue.pending) _pendingRow(theme, isbn),
                    for (final item in _queue.items) _buildRow(theme, item),
                  ],
                ),
              ),
              _footer(theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) {
    final scanned = _queue.items.length + _queue.pending.length;
    final adding = _queue.toAdd.length;
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  header: true,
                  child: Text('Add to Library', style: theme.textTheme.titleLarge),
                ),
                Text(
                  '$scanned scanned · $adding selected',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            // The scan icon the search screen and ISBN field use.
            icon: const Icon(FluentIcons.barcode_scanner_24_regular, size: 20),
            label: const Text('Scan More'),
          ),
        ],
      ),
    );
  }

  Widget _footer(ThemeData theme) {
    final adding = _queue.toAdd.length;
    final waiting = _queue.pending.length;
    final String label;
    if (waiting > 0) {
      label = waiting == 1 ? 'Looking up 1 book…' : 'Looking up $waiting books…';
    } else if (adding == 0) {
      label = 'Add Books';
    } else {
      label = adding == 1 ? 'Add 1 Book' : 'Add $adding Books';
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: widget.settingsViewModel.accentColorNotifier.value,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: (adding == 0 || waiting > 0 || _saving) ? null : _save,
          child: _saving
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(label),
        ),
      ),
    );
  }

  Widget _buildTagRow(ThemeData theme) {
    final names = _tagIds
        .map((id) => _tagNames[id])
        .whereType<String>()
        .toList();

    Widget tagChip(String label) => Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text(
        label,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );

    final addChip = TapArea(
      child: Semantics(
      button: true,
      child: InkWell(
        onTap: _saving ? null : _editTags,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: theme.colorScheme.outline.withValues(alpha: 0.5),
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add, size: 12, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 3),
              Text(
                names.isEmpty ? 'Tag all' : 'Edit',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, right: 6),
          child: Icon(
            Icons.sell,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final name in names) tagChip(name),
              addChip,
            ],
          ),
        ),
      ],
    );
  }

  Widget _pendingRow(ThemeData theme, String isbn) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const SizedBox(width: 48),
          SizedBox(
            width: 36,
            height: 50,
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Looking up…', style: theme.textTheme.bodyLarge),
                const SizedBox(height: 2),
                Text(
                  'ISBN $isbn',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(ThemeData theme, ScanItem item) {
    final needsDetails = item.needsDetails;
    final offline = needsDetails && item.match == ScanMatch.offline;
    return Dismissible(
      key: ObjectKey(item),
      direction: _saving ? DismissDirection.none : DismissDirection.endToStart,
      onDismissed: (_) => _queue.remove(item),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: theme.colorScheme.errorContainer,
        child: Icon(Icons.delete, color: theme.colorScheme.onErrorContainer),
      ),
      child: Semantics(
        container: true,
        button: true,
        // The swipe, for screen readers.
        customSemanticsActions: {
          if (!_saving)
            const CustomSemanticsAction(label: 'Remove'): () =>
                _queue.remove(item),
        },
        child: InkWell(
          onTap: _saving || item.retrying ? null : () => _openEditor(item),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
            child: Row(
              children: [
                Checkbox(
                  value: item.selected && !needsDetails,
                semanticLabel: needsDetails
                    ? 'ISBN ${item.isbn}'
                    : 'Add ${item.title}',
                  // Nothing to add until it has a title.
                  onChanged: needsDetails || _saving
                      ? null
                      : (v) {
                          item.selected = v ?? false;
                          _queue.changed();
                        },
                ),
                _cover(theme, item),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        needsDetails ? 'ISBN ${item.isbn}' : item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 2),
                      _buildSubtitle(theme, item),
                    ],
                  ),
                ),
                if (item.retrying)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (offline)
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Look up again',
                    onPressed: _saving ? null : () => widget.onRetry(item),
                  )
                else
                  Icon(
                    Icons.chevron_right,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cover(ThemeData theme, ScanItem item) {
    return SizedBox(
      width: 36,
      height: 50,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: ValueListenableBuilder<File?>(
          valueListenable: item.cover,
          builder: (_, file, _) => file != null
              ? Image.file(file, excludeFromSemantics: true, fit: BoxFit.cover)
              : Container(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Icon(
                    item.needsDetails ? Icons.question_mark : Icons.menu_book,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildSubtitle(ThemeData theme, ScanItem item) {
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (item.needsDetails) {
      return Text(
        item.match == ScanMatch.offline
            ? "Couldn't connect · tap to add it yourself"
            : 'Not on Open Library · tap to add it yourself',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: muted,
      );
    }
    Widget badge(String label, Color background, Color foreground) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: foreground),
        ),
      ),
    );
    return Row(
      children: [
        if (item.isDuplicate)
          badge(
            'In library',
            theme.colorScheme.tertiaryContainer,
            theme.colorScheme.onTertiaryContainer,
          ),
        Flexible(
          child: Text(
            item.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted,
          ),
        ),
      ],
    );
  }
}
