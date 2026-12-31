import 'package:flutter/material.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/ui/pages/settings/widgets/progress_steps.dart';
import 'package:read_stats/ui/pages/settings/widgets/restore_sheet.dart';
import 'package:read_stats/ui/widgets/book_type.dart';

/// Imports another app's library in one sheet, on top of the one the reader
/// has: the file is read first, writing nothing, and every book in it
/// listed to check or uncheck. Books already in the library are flagged and
/// left unchecked; checking one adds a second copy. Then each book shows
/// how it went, the covers download, what the file didn't have is filled in
/// from Open Library unless that's switched off, and the sheet sums up.
///
/// Returns what was added, or null if the sheet closed before importing.
Future<ImportOutcome?> showImportSheet(
  BuildContext context, {
  required ImportExportService io,
  required ImportSource source,
}) {
  return showModalBottomSheet<ImportOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragged away mid-import would hide it, not stop it.
    enableDrag: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _ImportSheet(io: io, source: source),
  );
}

enum _Phase { loading, review, running, done, failed }

class _ImportSheet extends StatefulWidget {
  final ImportExportService io;
  final ImportSource source;

  const _ImportSheet({required this.io, required this.source});

  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  var _phase = _Phase.loading;
  String? _error;

  List<ImportCandidate> _candidates = const [];

  /// The candidates checked, by index.
  final _chosen = <int>{};

  final _search = TextEditingController();
  String _query = '';

  /// Once importing: the chosen candidates in order, and how each went.
  List<int> _importing = const [];
  final _status = <int, ImportBookStatus>{};
  final _errors = <int, String>{};
  var _through = 0;
  (int, int)? _covers;
  ImportOutcome? _outcome;

  /// Whether to look the books up on Open Library once they're in.
  var _fill = true;
  (int, int)? _filled;
  var _skipped = false;
  ImportFillOutcome? _fillOutcome;

  /// Whether any chosen book can be looked up.
  bool get _canFill =>
      _chosen.any((i) => ImportFromApps.canFill(_candidates[i]));

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      final q = _search.text.trim().toLowerCase();
      if (q != _query) setState(() => _query = q);
    });
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final candidates = await widget.io.readImport(widget.source);
      if (!mounted) return;
      if (candidates == null) {
        Navigator.pop(context);
        return;
      }
      setState(() {
        _candidates = candidates;
        _chosen.addAll([
          for (final (i, c) in candidates.indexed)
            if (c.match == null) i,
        ]);
        _phase = _Phase.review;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ImportFileException
            ? e.message
            : 'Couldn’t read this file: $e';
        _phase = _Phase.failed;
      });
    }
  }

  Future<void> _run() async {
    FocusScope.of(context).unfocus();
    final order = _chosen.toList()..sort();
    setState(() {
      _importing = order;
      _status
        ..clear()
        ..addAll({for (final i in order) i: ImportBookStatus.waiting});
      _phase = _Phase.running;
    });

    // A whole library at once isn't something to celebrate medal by medal.
    MilestoneService.beginBulkChange();
    final ImportOutcome outcome;
    try {
      outcome = await widget.io.importCandidates(
        [for (final i in order) _candidates[i]],
        widget.source,
        onBook: (n, status, [error]) {
          if (!mounted) return;
          setState(() {
            _status[order[n]] = status;
            if (error != null) _errors[order[n]] = error;
            if (status == ImportBookStatus.added ||
                status == ImportBookStatus.failed) {
              _through++;
            }
          });
        },
        onCovers: (done, total) {
          if (mounted) setState(() => _covers = (done, total));
        },
      );
      if (_fill && _canFill && mounted) {
        setState(() => _filled = (0, 0));
        _fillOutcome = await widget.io.fillFromOpenLibrary(
          [for (final i in order) _candidates[i]],
          onBook: (done, total) {
            if (mounted) setState(() => _filled = (done, total));
          },
          isCancelled: () => _skipped || !mounted,
        );
      }
    } finally {
      MilestoneService.endBulkChange();
    }
    if (!mounted) return;
    setState(() {
      _outcome = outcome;
      _phase = _Phase.done;
    });
  }

  /// The candidates the list shows: all of them while choosing, narrowed by
  /// the search; the chosen ones once importing.
  List<int> get _rows {
    if (_phase == _Phase.running || _phase == _Phase.done) return _importing;
    return [
      for (final (i, c) in _candidates.indexed)
        if (_query.isEmpty ||
            c.book.title.toLowerCase().contains(_query) ||
            c.book.author.toLowerCase().contains(_query))
          i,
    ];
  }

  int get _matches => _candidates.where((c) => c.match != null).length;

  // ─── Layout ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, subtitle, action) = _header();
    final rows = _rows;
    final listed = _phase != _Phase.loading && _phase != _Phase.failed;
    return PopScope(
      // Not while importing; and once done, closed any way it still says
      // what was added.
      canPop: _phase != _Phase.running && _phase != _Phase.done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _phase == _Phase.done) {
          Navigator.pop(context, _outcome);
        }
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Handle bar ────────────────────────────────────────────────
            // Gone while it imports, which can't be put aside. Its space
            // stays, so nothing shifts.
            const SizedBox(height: 12),
            AnimatedOpacity(
              opacity: _phase == _Phase.running ? 0 : 1,
              duration: const Duration(milliseconds: 150),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withAlpha(80),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Header ────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleLarge),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?action,
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_phase == _Phase.review) ...[
              _searchField(theme),
              const SizedBox(height: 4),
              _selectAll(theme, rows),
              if (_candidates.any(ImportFromApps.canFill)) _fillSwitch(theme),
            ],
            const Divider(height: 1),

            // ── Body ──────────────────────────────────────────────────────
            if (_phase case _Phase.running || _Phase.done)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: _phase == _Phase.running
                    ? _stepsBody()
                    : _doneBody(theme),
              ),
            if (!listed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: _phase == _Phase.loading
                    ? _loadingBody(theme)
                    : SheetNote(
                        icon: Icons.error,
                        color: theme.colorScheme.error,
                        text: _error ?? '',
                      ),
              )
            else
              Flexible(
                child: rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No books match your search.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : Scrollbar(
                        child: ListView.builder(
                          padding: const EdgeInsets.only(bottom: 16),
                          itemCount: rows.length,
                          itemBuilder: (_, n) => _row(theme, rows[n]),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  (String, String, Widget?) _header() {
    final theme = Theme.of(context);
    Widget button(String label, VoidCallback? onPressed) => FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(backgroundColor: theme.primaryColor),
      child: Text(label),
    );
    final from = 'Import from ${widget.source.label}';
    switch (_phase) {
      case _Phase.loading:
        return (from, 'Reading the file…', button('Import', null));
      case _Phase.review:
        final n = _candidates.length;
        return (
          from,
          [
            '$n ${n == 1 ? 'book' : 'books'}',
            if (_matches > 0) '$_matches already in your library',
          ].join(' · '),
          button(
            _chosen.isEmpty ? 'Import' : 'Import ${_chosen.length}',
            _chosen.isEmpty ? null : _run,
          ),
        );
      case _Phase.running when _filled != null:
        return (
          'Filling in details…',
          'Your books are in. Keep ReadStats open to finish',
          TextButton(
            onPressed: _skipped ? null : () => setState(() => _skipped = true),
            child: Text(_skipped ? 'Stopping…' : 'Skip'),
          ),
        );
      case _Phase.running:
        return ('Importing…', 'Keep ReadStats open until this finishes', null);
      case _Phase.done:
        final added = _outcome?.books ?? 0;
        return (
          'Import finished',
          '$added ${added == 1 ? 'book' : 'books'} added from '
              '${widget.source.label}',
          button('Done', () => Navigator.pop(context, _outcome)),
        );
      case _Phase.failed:
        return (
          'Couldn’t import',
          widget.source.label,
          button('Close', () => Navigator.pop(context)),
        );
    }
  }

  Widget _searchField(ThemeData theme) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: TextField(
      controller: _search,
      decoration: InputDecoration(
        hintText: 'Search title or author…',
        prefixIcon: const Icon(Icons.search, size: 20),
        filled: true,
        fillColor: theme.colorScheme.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
    ),
  );

  /// Checks or clears every book the search shows.
  Widget _selectAll(ThemeData theme, List<int> rows) {
    final checked = rows.where(_chosen.contains).length;
    final value = checked == 0
        ? false
        : checked == rows.length
        ? true
        : null;
    void toggle() => setState(() {
      if (value == true) {
        _chosen.removeAll(rows);
      } else {
        _chosen.addAll(rows);
      }
    });
    return InkWell(
      onTap: rows.isEmpty ? null : toggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
        child: Row(
          children: [
            Checkbox(
              value: value,
              tristate: true,
              onChanged: rows.isEmpty ? null : (_) => toggle(),
            ),
            Expanded(
              child: Text(
                _query.isEmpty ? 'Select all' : 'Select all shown',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Text(
              '${_chosen.length} of ${_candidates.length} selected',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Looking books up sends their ISBNs to Open Library, so it's the
  /// reader's to turn off.
  Widget _fillSwitch(ThemeData theme) => SwitchListTile(
    value: _fill,
    onChanged: (v) => setState(() => _fill = v),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    title: const Text('Fill in from Open Library'),
    subtitle: const Text('Adds missing covers, pages and more by ISBN'),
  );

  Widget _row(ThemeData theme, int i) {
    final c = _candidates[i];
    final colors = theme.colorScheme;
    final choosing = _phase == _Phase.review;
    final status = _status[i];
    final error = _errors[i];
    final (typeIcon, typeLabel) = bookTypeDetails(c.book.bookTypeId);

    final details = [
      c.book.author,
      _shelfLabel(c.book.shelfId),
      if (c.timesRead > 1) '${c.timesRead} reads',
      if (c.sessions.isNotEmpty)
        '${c.sessions.length} ${c.sessions.length == 1 ? 'session' : 'sessions'}',
    ].join(' · ');

    final flag = switch ((status, c.match)) {
      (ImportBookStatus.failed, _) => (
        error ?? 'Couldn’t be added',
        colors.error,
      ),
      (_, ImportMatch.isbn) => ('In your library · same ISBN', colors.tertiary),
      (_, ImportMatch.titleAndAuthor) => (
        'In your library · same title and author',
        colors.tertiary,
      ),
      _ => null,
    };

    return ListTile(
      onTap: choosing
          ? () => setState(() {
              if (!_chosen.remove(i)) _chosen.add(i);
            })
          : null,
      contentPadding: const EdgeInsets.fromLTRB(4, 0, 16, 0),
      leading: SizedBox(
        width: 48,
        child: Center(
          child: choosing
              ? Checkbox(
                  value: _chosen.contains(i),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _chosen.add(i);
                    } else {
                      _chosen.remove(i);
                    }
                  }),
                )
              : _statusIcon(colors, status),
        ),
      ),
      title: Text(c.book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(details, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (flag != null)
            Text(
              flag.$1,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: flag.$2),
            ),
        ],
      ),
      // The format, as the book pickers show it: one width for all, so the
      // icons share a centre line down the list.
      trailing: SizedBox(
        width: 60,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(typeIcon, size: 16, color: colors.onSurfaceVariant),
            const SizedBox(height: 2),
            Text(
              typeLabel,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusIcon(ColorScheme colors, ImportBookStatus? status) =>
      switch (status) {
        ImportBookStatus.adding => const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        ImportBookStatus.added => Icon(
          Icons.check_circle,
          color: colors.primary,
          size: 22,
        ),
        ImportBookStatus.failed => Icon(
          Icons.error,
          color: colors.error,
          size: 22,
        ),
        _ => Icon(
          Icons.schedule,
          color: colors.onSurfaceVariant.withAlpha(120),
          size: 22,
        ),
      };

  static String _shelfLabel(int shelfId) => switch (shelfId) {
    Shelf.currentlyReading => 'Currently Reading',
    Shelf.finished => 'Finished',
    Shelf.unfinished => 'Unfinished',
    _ => 'Want to Read',
  };

  Widget _loadingBody(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Reading the file…',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: const LinearProgressIndicator(minHeight: 4),
      ),
    ],
  );

  Widget _stepsBody() {
    // Goodreads and StoryGraph give no covers of their own to download.
    final hasCovers = _importing.any((i) => _candidates[i].coverUrl != null);
    final steps = [
      ('Add books', (_through, _importing.length)),
      if (hasCovers) ('Download covers', _covers),
      if (_fill && _canFill) ('Fill in from Open Library', _filled),
    ];
    // The last one started.
    final current = steps.lastIndexWhere((s) => s.$2 != null);
    final (done, total) = steps[current].$2!;
    return ProgressSteps(
      labels: [for (final s in steps) s.$1],
      current: current,
      fraction: total == 0 ? null : done / total,
      detail: total == 0 ? null : '$done of $total',
    );
  }

  Widget _doneBody(ThemeData theme) {
    final o = _outcome;
    if (o == null) return const SizedBox.shrink();
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Row(
            children: [
              SheetStat(value: o.books, label: 'books'),
              SheetStat(value: o.sessions, label: 'sessions'),
              SheetStat(
                value: o.covers + (_fillOutcome?.covers ?? 0),
                label: 'covers',
              ),
              SheetStat(value: o.newTags, label: 'new tags'),
            ],
          ),
        ),
        if (_fillOutcome case final fill?) ...[
          const SizedBox(height: 16),
          SheetNote(
            icon: fill.unreachable ? Icons.cloud_off : Icons.link,
            color: fill.unreachable ? colors.error : colors.primary,
            text: [
              if (fill.unreachable) 'Open Library couldn’t be reached.',
              '${fill.linked} of ${o.books} '
                  '${o.books == 1 ? 'book' : 'books'} linked to Open Library.',
              if (fill.linked < o.books)
                'You can link the rest from Library health, in the Library '
                    'menu.',
            ].join(' '),
          ),
        ],
        if (o.failed > 0) ...[
          const SizedBox(height: 16),
          SheetNote(
            icon: Icons.error,
            color: colors.error,
            text:
                '${o.failed} ${o.failed == 1 ? 'book' : 'books'} couldn’t '
                'be added. ${o.failed == 1 ? 'It is' : 'They are'} marked '
                'below; the rest are in your library.',
          ),
        ],
      ],
    );
  }
}
