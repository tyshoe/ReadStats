import 'package:flutter/material.dart';

/// What Profile will hold once there's a book, named in one card
/// instead of shown as sections full of zeros. Nothing here is tappable: each
/// becomes its own section when it has something in it.
class ComingCard extends StatelessWidget {
  const ComingCard({super.key});

  static const _coming = [
    (
      Icons.local_fire_department,
      'Totals and streaks',
      'Your books, hours, pages and weeks in a row',
    ),
    (
      Icons.workspace_premium,
      'Achievements',
      'Medals to earn, with a fresh set each season',
    ),
    (Icons.calendar_month, 'Recaps', 'A look back at your months and years'),
    (Icons.star, 'Top books', 'Your favorites, ranked'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Coming as you read',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (final (icon, title, text) in _coming)
                    MergeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Icon(icon, size: 22, color: muted),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    text,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
