import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/news_service.dart';
import 'package:read_stats/ui/pages/news/widgets/note_body.dart';
import 'package:read_stats/ui/pages/news/widgets/note_sheet.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Opens [note] the way it is told: on its page, or in its sheet when that
/// holds all of it.
Future<void> openNote(BuildContext context, AppNote note) async {
  if (note.hasPage) {
    await Navigator.push(context, NotePage.route(note));
  } else {
    await showNoteSheet(context, note);
  }
}

/// One note on its own: from its sheet, or an earlier one from What's New.
class NotePage extends StatefulWidget {
  final AppNote note;

  const NotePage({super.key, required this.note});

  static Route<void> route(AppNote note) => MaterialPageRoute<void>(
    settings: FullWidthPage.settings,
    builder: (_) => NotePage(note: note),
  );

  @override
  State<NotePage> createState() => _NotePageState();
}

class _NotePageState extends State<NotePage> {
  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('note');
    NewsService.instance.markRead([widget.note]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
          title: const Text('What’s New'),
          backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),
      ),
      body: PageFrame(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [NoteBody(note: widget.note)],
        ),
      ),
    );
  }
}
