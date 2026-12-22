import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/news_service.dart';
import 'package:read_stats/ui/pages/news/note_page.dart';
import 'package:read_stats/ui/pages/news/widgets/note_body.dart';
import 'package:read_stats/ui/pages/news/widgets/unread_dot.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// The latest update, whole, then a line for each note before it. A greeting
/// or a survey the reader hasn't seen goes on top. Ends with the switch for
/// showing new ones as the app opens.
class WhatsNewPage extends StatefulWidget {
  const WhatsNewPage({super.key});

  static Route<void> route() => MaterialPageRoute<void>(
    settings: FullWidthPage.settings,
    builder: (_) => const WhatsNewPage(),
  );

  @override
  State<WhatsNewPage> createState() => _WhatsNewPageState();
}

class _WhatsNewPageState extends State<WhatsNewPage> {
  final _news = NewsService.instance;

  /// Unread as the page opened. Being listed here is being seen, so the dots
  /// that led here go; the ones on the rows last until opened or left.
  late final Set<String> _unread;

  /// Those that were unread and aren't about an update: they keep their place
  /// on top while the page is open.
  late final Set<String> _onTop;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('whats_new');
    final notes = _news.notes;
    final unread = notes.where(_news.isUnread).toList();
    _unread = {for (final note in unread) note.id};
    _onTop = {
      for (final note in unread)
        if (note.version == null) note.id,
    };
    _news.markRead(notes);
    _news.refresh();
  }

  Future<void> _open(AppNote note) async {
    await openNote(context, note);
    if (mounted) setState(() => _unread.remove(note.id));
  }

  /// One that arrived while the page was open is unread too.
  bool _isUnread(AppNote note) =>
      _unread.contains(note.id) || _news.isUnread(note);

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
        child: ListenableBuilder(
          listenable: _news,
          builder: (context, _) {
            final notes = _news.notes;
            final latest = _news.latestUpdate;
            final onTop = notes.where((n) => _onTop.contains(n.id));
            final earlier = notes.where(
              (n) => n != latest && !_onTop.contains(n.id),
            );
            return ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                if (onTop.isNotEmpty) ...[
                  _rows(onTop),
                  const SizedBox(height: 24),
                ],
                if (latest != null)
                  NoteBody(key: ValueKey(latest.id), note: latest),
                if (earlier.isNotEmpty) ...[
                  const SizedBox(height: 28),
                  Semantics(
                    header: true,
                    child: Text(
                      'Earlier updates',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _rows(earlier),
                ],
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: SwitchListTile(
                    title: const Text('Pop up when the app opens'),
                    subtitle: const Text('Only for big updates and messages'),
                    value: _news.announces,
                    onChanged: _news.setAnnounces,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _rows(Iterable<AppNote> notes) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, note) in notes.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          _NoteRow(
            note: note,
            unread: _isUnread(note),
            onTap: () => _open(note),
          ),
        ],
      ],
    ),
  );
}

/// A note in short: its version and date, which line up down the list and so
/// are quick to run an eye over, then what it says.
class _NoteRow extends StatelessWidget {
  final AppNote note;
  final bool unread;
  final VoidCallback onTap;

  const _NoteRow({
    required this.note,
    required this.unread,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Text.rich(
        TextSpan(
          text: note.version ?? note.title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          children: [
            TextSpan(
              text: '   ${DateFormat.yMMMd().format(note.date)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
      subtitle: Text(
        note.summary,
        style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (unread) ...[const UnreadDot(), const SizedBox(width: 8)],
          Icon(Icons.chevron_right, size: 20, color: cs.onSurfaceVariant),
        ],
      ),
    );
  }
}
