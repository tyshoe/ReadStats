import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';

/// One color for each kind of change, wherever it shows, so a long update can
/// be scanned by color alone. Fixed ones, not the accent: they mean the same
/// to everyone, and stay apart from each other whatever accent is chosen.
extension NoteLabelColor on NoteLabel {
  /// For its word and icon.
  Color color(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (this) {
      NoteLabel.added =>
        dark ? const Color(0xFF81C784) : const Color(0xFF17652C),
      NoteLabel.changed =>
        dark ? const Color(0xFFFFB74D) : const Color(0xFF8A4B00),
      NoteLabel.fixed =>
        dark ? const Color(0xFFB9A3E3) : const Color(0xFF5E35B1),
    };
  }

  /// Behind them. Brighter than [color], which over white has to be so dark
  /// that a tint of it looks gray.
  Color get tint => switch (this) {
    NoteLabel.added => const Color(0xFF4CAF50),
    NoteLabel.changed => const Color(0xFFFF9800),
    NoteLabel.fixed => const Color(0xFF7E57C2),
  }.withValues(alpha: 0.22);
}

/// New, Changed or Fixed, beside what it describes.
class NoteLabelChip extends StatelessWidget {
  final NoteLabel label;

  const NoteLabelChip(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = label.color(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: label.tint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label.word,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
