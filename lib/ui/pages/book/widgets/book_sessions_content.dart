import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/ui/pages/sessions/session_form_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/read_text.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// List of every reading session logged for a single book. Tapping a session
/// opens it for editing. A book-filtered version of the Sessions page list.
/// A book read more than once lists each read's sessions under it, newest
/// read first.
class BookSessionsContent extends StatefulWidget {
  final Map<String, dynamic> book;
  final String dateFormatString;
  final SettingsViewModel settingsViewModel;

  /// Called after a session is edited, so the parent can refresh.
  final VoidCallback onChanged;

  /// When true, shows an "Expand" action that opens the full list in a tall
  /// sheet. The expanded sheet embeds this widget with [expandable] false.
  final bool expandable;

  const BookSessionsContent({
    super.key,
    required this.book,
    required this.dateFormatString,
    required this.settingsViewModel,
    required this.onChanged,
    this.expandable = true,
  });

  @override
  State<BookSessionsContent> createState() => _BookSessionsContentState();
}

class _BookSessionsContentState extends State<BookSessionsContent> {
  List<Map<String, dynamic>> _sessions = [];
  List<Read> _reads = const [];
  bool _loading = true;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final all = List<Map<String, dynamic>>.from(
        await SessionRepository()
            .getSessionRowsByBookId(widget.book['id'] as int));
    all.sort((a, b) =>
        (b['date'] as String? ?? '').compareTo(a['date'] as String? ?? ''));
    final reads = await ReadRepository().getReads(widget.book['id'] as int);
    if (mounted) {
      setState(() {
        _sessions = all;
        _reads = reads;
        _loading = false;
      });
    }
  }

  Future<void> _editSession(Map<String, dynamic> session) async {
    await Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => SessionFormPage(
          session: session,
          book: widget.book,
          availableBooks: const [],
          onSave: widget.onChanged,
          settingsViewModel: widget.settingsViewModel,
          sessionRepository: SessionRepository(),
          bookRepository: BookRepository(),
        ),
        transitionsBuilder: (context, animation, _, child) {
          if (reduceMotionOf(context)) {
            return FadeTransition(opacity: animation, child: child);
          }
          final offsetAnimation = animation.drive(
            Tween(begin: const Offset(1.0, 0.0), end: Offset.zero)
                .chain(CurveTween(curve: Curves.easeInOut)),
          );
          return SlideTransition(position: offsetAnimation, child: child);
        },
      ),
    );
    await _load();
  }

  Future<void> _openExpanded() async {
    final theme = Theme.of(context);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final t = Theme.of(ctx);
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.85,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: t.colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Semantics(
                      header: true,
                      child: Text('Sessions',
                          style: t.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    Text('${_sessions.length}',
                        style: t.textTheme.titleMedium?.copyWith(
                            color: t.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: BookSessionsContent(
                  book: widget.book,
                  dateFormatString: widget.dateFormatString,
                  settingsViewModel: widget.settingsViewModel,
                  onChanged: widget.onChanged,
                  expandable: false,
                ),
              ),
            ],
          ),
        );
      },
    );
    // Reflect any edits made inside the expanded sheet.
    await _load();
  }

  String _formatDate(String raw) {
    try {
      return DateFormat(widget.dateFormatString).format(DateTime.parse(raw));
    } catch (_) {
      return raw;
    }
  }

  String _durationStr(int minutes) {
    if (minutes <= 0) return '';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  /// The list's rows: on a book read more than once, a heading per read with
  /// its sessions under it, newest read first; else just the sessions.
  /// Sessions without a read of this book (there shouldn't be any) come last,
  /// under no heading.
  List<Object> get _rows {
    if (_reads.length < 2) return _sessions;
    final ordered = ReadHistory.ordered(_reads);
    final known = {for (final r in ordered) r.id};
    return [
      for (final (i, read) in ordered.indexed.toList().reversed) ...[
        (number: i + 1, read: read),
        for (final s in _sessions)
          if (s['read_id'] == read.id) s,
      ],
      for (final s in _sessions)
        if (!known.contains(s['read_id'])) s,
    ];
  }

  Widget _readHeading(BuildContext context, int number, Read read) {
    final theme = Theme.of(context);
    final count = _sessions.where((s) => s['read_id'] == read.id).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Read $number · ${ReadText.status(read)}',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            [
              ReadText.dates(read, DateFormat(widget.dateFormatString)),
              ReadText.sessions(count),
            ].join(' · '),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _sessionCard(BuildContext context, Map<String, dynamic> s) {
    final theme = Theme.of(context);
    final onVariant = theme.colorScheme.onSurfaceVariant;
    final pages = (s['pages_read'] as int?) ?? 0;
    final minutes = (s['duration_minutes'] as int?) ?? 0;
    final notes = (s['notes'] as String?)?.trim() ?? '';
    final duration = _durationStr(minutes);
    final secondary = [
      if (pages > 0) '$pages ${pages == 1 ? 'page' : 'pages'}',
      if (pages > 0 && minutes > 0) '${(pages * 60 / minutes).round()}/hr',
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: () => _editSession(s),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Left: date + note
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formatDate(s['date'] as String? ?? ''),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            notes,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: theme.colorScheme.onSurface),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Right: data cluster (duration headline, pages/pace beneath)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (duration.isNotEmpty)
                        Text(duration,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w700)),
                      if (secondary.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(secondary,
                            style: theme.textTheme.labelSmall?.copyWith(color: onVariant)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_sessions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.menu_book_rounded,
                  size: 48,
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4)),
              const SizedBox(height: 12),
              Text('No sessions yet',
                  style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              Text('Log a session to see it here.',
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.mutedText)),
            ],
          ),
        ),
      );
    }

    final rows = _rows;
    final list = Scrollbar(
      controller: _scrollController,
      child: ListView.builder(
        controller: _scrollController,
        padding: EdgeInsets.fromLTRB(16, widget.expandable ? 4 : 16, 16, 16),
        itemCount: rows.length,
        itemBuilder: (ctx, i) => switch (rows[i]) {
          (number: final int n, read: final Read r) => _readHeading(ctx, n, r),
          final Map<String, dynamic> s => _sessionCard(ctx, s),
          _ => const SizedBox.shrink(),
        },
      ),
    );

    if (!widget.expandable) return list;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
          child: Row(
            children: [
              Text(
                '${_sessions.length} ${_sessions.length == 1 ? 'session' : 'sessions'}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: _openExpanded,
                icon: const Icon(Icons.open_in_full),
                iconSize: 18,
                color: theme.colorScheme.onSurfaceVariant,
                visualDensity: VisualDensity.compact,
                tooltip: 'Expand',
              ),
            ],
          ),
        ),
        Expanded(child: list),
      ],
    );
  }
}
