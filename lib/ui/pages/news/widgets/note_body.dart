import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/ui/pages/news/widgets/note_item_tile.dart';
import 'package:read_stats/ui/pages/news/widgets/note_label_chip.dart';
import 'package:read_stats/ui/pages/news/widgets/note_sheet.dart';

/// All a note has to say: what it is about and when, a filter by kind of
/// change, and its blocks. Its items are closed rows, so the whole update can
/// be taken in at a glance; the first with a picture starts open, to show what
/// the others hold.
///
/// Give it a key by note, so another note starts afresh.
class NoteBody extends StatefulWidget {
  final AppNote note;

  const NoteBody({super.key, required this.note});

  @override
  State<NoteBody> createState() => _NoteBodyState();
}

class _NoteBodyState extends State<NoteBody> {
  NoteLabel? _filter;

  late final Set<String> _open = {
    ?widget.note.items.where((i) => i.now != null).firstOrNull?.title,
  };

  bool _shows(NoteBlock block) =>
      _filter == null ||
      switch (block) {
        NoteItem(:final label) || NoteList(:final label) => label == _filter,
        _ => false,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final note = widget.note;
    final blocks = note.blocks.where(_shows).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            note.version ?? note.title,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Text(
          DateFormat.yMMMMd().format(note.date),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
        _filters(theme),
        // Items in a row share a card.
        for (var i = 0; i < blocks.length; i++)
          if (blocks[i] is! NoteItem)
            _block(theme, blocks[i])
          else if (i == 0 || blocks[i - 1] is! NoteItem)
            _card(
              blocks.skip(i).takeWhile((b) => b is NoteItem).cast<NoteItem>(),
            ),
      ],
    );
  }

  /// How many of each kind there are, each a way to see only those, and the
  /// key to their colors. Nothing to choose between in a note with one kind.
  Widget _filters(ThemeData theme) {
    final counts = <NoteLabel, int>{};
    for (final block in widget.note.blocks) {
      final (label, count) = switch (block) {
        NoteItem(:final label) => (label, 1),
        NoteList(:final label, :final items) => (label, items.length),
        _ => (null, 0),
      };
      if (label != null) counts[label] = (counts[label] ?? 0) + count;
    }
    if (counts.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 6,
        children: [
          // Shaped like the Library's shelves, in the labels' own colors.
          for (final label in NoteLabel.values)
            if (counts[label] case final count?)
              FilterChip(
                label: Text('${label.word}  $count'),
                selected: _filter == label,
                onSelected: (on) => setState(() => _filter = on ? label : null),
                showCheckmark: false,
                labelStyle: theme.textTheme.bodySmall?.copyWith(
                  color: _filter == label
                      ? theme.colorScheme.surface
                      : label.color(context),
                  fontWeight: FontWeight.w600,
                ),
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                backgroundColor: label.tint,
                selectedColor: label.color(context),
                elevation: 0,
                pressElevation: 0,
                side: BorderSide.none,
                shape: const StadiumBorder(),
              ),
        ],
      ),
    );
  }

  Widget _card(Iterable<NoteItem> items) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            NoteItemTile(
              key: ValueKey(item.title),
              note: widget.note,
              item: item,
              expanded: _open.contains(item.title),
              onToggle: () => setState(() {
                if (!_open.remove(item.title)) _open.add(item.title);
              }),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _block(ThemeData theme, NoteBlock block) {
    final body = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final (double space, Widget child) = switch (block) {
      NoteHeading(:final text) => (
        28,
        Semantics(
          header: true,
          child: Text(
            text,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      NoteText(:final text) => (12, Text(text, style: body)),
      NoteList(:final items, :final label) => (
        12,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // In words too, not by the bullets' color alone.
            if (label != null) ...[
              NoteLabelChip(label),
              const SizedBox(height: 4),
            ],
            for (final item in items)
              NoteBullet(item, style: body, color: label?.color(context)),
          ],
        ),
      ),
      NoteAction(:final button) => (
        16,
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            minimumSize: const Size.fromHeight(48),
          ),
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text(button.label),
          onPressed: () => pressNoteButton(widget.note, button),
        ),
      ),
      NoteItem() => (0, const SizedBox.shrink()),
    };
    return Padding(
      padding: EdgeInsets.only(top: space),
      child: child,
    );
  }
}
