import 'package:flutter/material.dart';

/// What the library's overflow menu can do.
enum LibraryMenuAction { planner, health, shareImage, shareText, findSeries }

/// The library's overflow menu, for what isn't a way of viewing the list:
/// the reading planner, the library's health, sharing the list, and
/// finding series in titles.
/// Layout, sort and filters — series grouping among them — live in the View
/// sheet.
class LibraryMenu extends StatelessWidget {
  final ValueChanged<LibraryMenuAction> onSelected;

  /// Greyed out when false: a library with no books.
  final bool enabled;

  const LibraryMenu({super.key, required this.onSelected, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<LibraryMenuAction>(
      enabled: enabled,
      icon: const Icon(Icons.more_vert),
      onSelected: onSelected,
      itemBuilder: (context) => const [
        PopupMenuItem(
          value: LibraryMenuAction.planner,
          child: Text('Reading planner'),
        ),
        PopupMenuItem(
          value: LibraryMenuAction.health,
          child: Text('Library health'),
        ),
        PopupMenuItem(
          value: LibraryMenuAction.shareImage,
          child: Text('Share as image'),
        ),
        PopupMenuItem(
          value: LibraryMenuAction.shareText,
          child: Text('Share as text'),
        ),
        PopupMenuItem(
          value: LibraryMenuAction.findSeries,
          child: Text('Find series in titles'),
        ),
      ],
    );
  }
}
