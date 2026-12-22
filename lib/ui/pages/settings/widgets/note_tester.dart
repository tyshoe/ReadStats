import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/services/news_service.dart';
import 'package:read_stats/ui/pages/news/note_icons.dart';
import 'package:read_stats/ui/pages/news/note_page.dart';
import 'package:read_stats/ui/pages/news/widgets/note_sheet.dart';

/// Debug builds only: shows any note's sheet as readers meet it when the app
/// opens, however often. Hot restart after editing `news/news.json`.
Future<void> showNoteTester(BuildContext context) async {
  final note = await showModalBottomSheet<AppNote>(
    context: context,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheet) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final note in NewsService.instance.notes)
            ListTile(
              leading: Icon(note.kind.icon),
              title: Text(note.title),
              subtitle: note.draft ? const Text('Draft') : null,
              onTap: () => Navigator.pop(sheet, note),
            ),
        ],
      ),
    ),
  );
  if (note == null || !context.mounted) return;
  if (await showNoteSheet(context, note) && context.mounted) {
    await Navigator.push(context, NotePage.route(note));
  }
}
