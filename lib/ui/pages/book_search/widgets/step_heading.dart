import 'package:flutter/material.dart';

/// One numbered step of adding a book from Open Library: 1 the book, 2 its
/// edition. The results show both, with 2 [upcoming]; the edition page picks
/// up at 2, so the second list reads as the next question and not the same
/// one again.
class StepHeading extends StatelessWidget {
  const StepHeading({
    super.key,
    required this.number,
    required this.title,
    this.upcoming = false,
  });

  final int number;
  final String title;
  final bool upcoming;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = MediaQuery.textScalerOf(context).scale(24);
    return Semantics(
      container: true,
      header: true,
      child: Row(
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: upcoming ? null : scheme.primary,
              border: upcoming ? Border.all(color: scheme.outline) : null,
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelMedium?.copyWith(
                height: 1,
                fontWeight: FontWeight.bold,
                color: upcoming ? scheme.onSurfaceVariant : scheme.onPrimary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: upcoming
                  ? theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    )
                  : theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
