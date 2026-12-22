import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/ui/pages/news/note_icons.dart';
import 'package:read_stats/ui/pages/news/widgets/note_label_chip.dart';

/// Its icon, title, label and line, in its row, in the note's sheet and under
/// its picture at full size.
class NoteItemSummary extends StatelessWidget {
  final NoteItem item;

  const NoteItemSummary({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final color = item.label?.color(context) ?? cs.primary;
    return Row(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor:
              item.label?.tint ?? cs.primary.withValues(alpha: 0.15),
          child: Icon(
            noteIcons[item.icon] ?? Icons.star,
            size: 20,
            color: color,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (item.label case final label?) NoteLabelChip(label),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                item.text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
