import 'dart:io';

import 'package:flutter/material.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';

class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String? bookTitle;
  final String? coverPath;

  /// See CoverShape.portrait / coverShapeSquare. Square covers
  /// (audiobooks, usually) are drawn square rather than cropped to portrait.
  final int? coverShape;
  final VoidCallback? onTap;

  const StatCard({
    super.key,
    required this.title,
    required this.value,
    this.bookTitle,
    this.coverPath,
    this.coverShape,
    this.onTap,
  });

  static const double _coverWidth = 50;

  double get _coverHeight =>
      coverShape == CoverShape.square ? _coverWidth : 72;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCover = coverPath != null && coverPath!.isNotEmpty;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        container: true,
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.mutedText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        value,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (bookTitle != null && bookTitle!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          bookTitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withAlpha(179),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasCover) ...[
                  const SizedBox(width: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.file(
                      File(coverPath!),
                      excludeFromSemantics: true,
                      width: _coverWidth,
                      height: _coverHeight,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _coverPlaceholder(theme),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _coverPlaceholder(ThemeData theme) {
    return Container(
      width: _coverWidth,
      height: _coverHeight,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Icon(
        Icons.menu_book,
        size: 20,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
