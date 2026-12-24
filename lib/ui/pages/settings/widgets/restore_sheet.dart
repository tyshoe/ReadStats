import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/services/auto_backup_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/ui/pages/settings/widgets/backup_numbers.dart';
import 'package:read_stats/ui/pages/settings/widgets/progress_steps.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// Restores a backup in one sheet, from asking to the end: what the backup
/// holds beside the library it would replace, number by number — from
/// [known] straight away, while the backup is fetched and read beneath it —
/// then each step as it goes, then what came back.
///
/// [obtain] hands over the backup file's path — fetching it first
/// ([downloads]): from Google Drive or a folder, or a picked file still
/// being copied in — reporting as it goes, under [fetchLabel]. It throws
/// [RestoreSheetClosed] to close the sheet without a word.
/// [known] is what is known of it before then, from the list it was picked
/// in. [discard] lets go of the file once the sheet is closed. [source] is
/// what analytics hears the restore came from.
Future<void> showRestoreSheet(
  BuildContext context, {
  required ImportExportService io,
  required Future<String> Function(ImportProgressCallback report) obtain,
  required VoidCallback onRestored,
  BackupInfo known = const BackupInfo(),
  bool downloads = false,
  String fetchLabel = 'Downloading the backup',
  Future<void> Function(String path)? discard,
  String source = 'backup',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Dragged away mid-restore would hide it, not stop it; back and a tap
    // outside still close it, except while it runs.
    enableDrag: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _RestoreSheet(
      io: io,
      obtain: obtain,
      known: known,
      onRestored: onRestored,
      downloads: downloads,
      fetchLabel: fetchLabel,
      discard: discard,
      source: source,
    ),
  );
}

/// Thrown by a restore sheet's `obtain` when there turns out to be nothing
/// for it to show — the sheet then closes quietly.
class RestoreSheetClosed implements Exception {
  const RestoreSheetClosed();
}

/// "Today, 3:04 PM", "Yesterday, …", else "Sun, Nov 22, 3:04 PM" — the time
/// left off when only the day is known.
String backupTimeLabel(DateTime when, {bool dayOnly = false}) {
  final now = DateTime.now();
  final ago = DateTime(now.year, now.month, now.day)
      .difference(DateTime(when.year, when.month, when.day))
      .inDays;
  final day = switch (ago) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => DateFormat(when.year == now.year ? 'EEE, MMM d' : 'MMM d, y')
        .format(when),
  };
  return dayOnly ? day : '$day, ${DateFormat.jm().format(when)}';
}

/// "8.6 MB".
String backupSizeLabel(int bytes) =>
    '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

enum _Phase { loading, confirm, running, done, failed }

class _RestoreSheet extends StatefulWidget {
  final ImportExportService io;
  final Future<String> Function(ImportProgressCallback report) obtain;
  final BackupInfo known;
  final VoidCallback onRestored;
  final bool downloads;
  final String fetchLabel;
  final Future<void> Function(String path)? discard;
  final String source;

  const _RestoreSheet({
    required this.io,
    required this.obtain,
    required this.known,
    required this.onRestored,
    required this.downloads,
    required this.fetchLabel,
    required this.discard,
    required this.source,
  });

  @override
  State<_RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<_RestoreSheet> {
  var _phase = _Phase.loading;

  /// The backup's file once fetched, and what it holds once read.
  late final Future<String> _file;
  String? _path;
  late BackupInfo _info = widget.known;

  /// The library as it is before the restore, for the comparison. Null
  /// while counting.
  BackupInfo? _library;

  List<RestoreStep> _steps = const [];
  ImportProgress? _progress;
  ImportExportResult? _result;

  @override
  void initState() {
    super.initState();
    _countLibrary();
    _file = widget.obtain(_report);
    _load();
  }

  @override
  void dispose() {
    // Let go of the file once it's no longer needed — after it arrives, if
    // the sheet was closed while it was on its way.
    final discard = widget.discard;
    if (discard != null) {
      _file.then(discard, onError: (_) {});
    }
    super.dispose();
  }

  void _report(ImportProgress value) {
    if (mounted) setState(() => _progress = value);
  }

  /// Fetches the backup and reads what it holds, before anything is asked.
  Future<void> _load() async {
    try {
      final path = await _file;
      if (!mounted) return;
      setState(() => _progress = const ImportProgress.step(
          'Reading the backup…',
          step: RestoreStep.check));
      final info = await widget.io.inspectBackup(path);
      if (!mounted) return;
      setState(() {
        _path = path;
        _info = widget.known.filledFrom(info);
        _phase = _Phase.confirm;
      });
    } on RestoreSheetClosed {
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _result = ImportExportResult(
          success: false,
          message: e is BackupException
              ? '${e.message} Your library wasn’t changed.'
              : ImportExportService.restoreErrorMessage(e),
        );
        _phase = _Phase.failed;
      });
    }
  }

  /// The library's own numbers, in the same terms as a backup's.
  Future<void> _countLibrary() async {
    final io = widget.io;
    final books = await io.bookRepository.getBooks();
    final sessions = await io.sessionRepository.getSessions();
    final tags = await io.tagRepository.getAllTags();
    final (goals, _) = await io.goalRepository.getBackupRows();
    DateTime? lastSession;
    for (final session in sessions) {
      final date = DateTime.tryParse(session.date);
      if (date != null && (lastSession == null || date.isAfter(lastSession))) {
        lastSession = date;
      }
    }
    if (!mounted) return;
    setState(() => _library = BackupInfo(
          books: books.length,
          sessions: sessions.length,
          covers: books.where((b) => b.coverPath != null).length,
          tags: tags.length,
          goals: goals.length,
          lastSession: lastSession,
        ));
  }

  Future<void> _run() async {
    setState(() {
      _phase = _Phase.running;
      _progress = null;
      _steps = const [
        RestoreStep.check,
        RestoreStep.covers,
        RestoreStep.library,
      ];
    });

    // A whole library at once isn't something to celebrate medal by medal.
    MilestoneService.beginBulkChange();
    final ImportExportResult result;
    try {
      result = await widget.io.restoreBackupFile(
        _path!,
        onProgress: _report,
        source: widget.source,
      );
    } finally {
      MilestoneService.endBulkChange();
    }
    if (result.success) widget.onRestored();
    if (!mounted) return;
    setState(() {
      _result = result;
      _phase = result.success ? _Phase.done : _Phase.failed;
    });
  }

  // ─── Layout ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, subtitle, action) = _header();
    return PopScope(
      canPop: _phase != _Phase.running,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Handle bar ──────────────────────────────────────────────────
          // Gone while it restores, which can't be put aside: the library is
          // being replaced. Its space stays, so nothing shifts.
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

          // ── Header ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        container: true,
                        header: true,
                        child: Text(title, style: theme.textTheme.titleLarge),
                      ),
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
          const Divider(height: 1),

          // ── Body ────────────────────────────────────────────────────────
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: AnimatedSize(
                duration: motionDuration(context, const Duration(milliseconds: 200)),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: switch (_phase) {
                  _Phase.loading || _Phase.confirm => _confirmBody(context),
                  _Phase.running => _stepsBody(context),
                  _Phase.done => _doneBody(context),
                  _Phase.failed => _failedBody(context),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  (String, String, Widget?) _header() {
    final theme = Theme.of(context);
    Widget button(String label, VoidCallback? onPressed) => FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.accentFill),
          child: Text(label),
        );
    final made = _madeLabel();
    switch (_phase) {
      case _Phase.loading:
      case _Phase.confirm:
        return (
          'Restore this backup?',
          [
            made,
            if (_info.sizeBytes != null) backupSizeLabel(_info.sizeBytes!),
          ].join(' · '),
          button(
            'Restore',
            _phase == _Phase.confirm && _library != null ? _run : null,
          ),
        );
      case _Phase.running:
        return (
          'Restoring…',
          'Keep ReadStats open until this finishes',
          null,
        );
      case _Phase.done:
        return (
          'Library restored',
          made,
          button('Done', () => Navigator.pop(context)),
        );
      case _Phase.failed:
        return (
          'Couldn’t restore',
          made,
          button('Close', () => Navigator.pop(context)),
        );
    }
  }

  /// "Made Today, 3:04 PM", or what the backup is when it doesn't say.
  String _madeLabel() {
    final created = _info.created;
    if (created == null) {
      return _phase == _Phase.loading ? 'Reading…' : 'Date unknown';
    }
    return 'Made ${backupTimeLabel(created, dayOnly: _info.dayOnly)}';
  }

  Widget _confirmBody(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final library = _library;
    final loading = _phase == _Phase.loading;
    final empty = library != null && (library.books ?? 0) == 0;
    final loses = !loading &&
        library != null &&
        BackupNumbers.losesAny(_info, library);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Fetching and reading it, above the numbers it fills in; Restore
        // waits for it.
        AnimatedSize(
          duration: motionDuration(context, const Duration(milliseconds: 200)),
          alignment: Alignment.topCenter,
          child: loading
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _fetching(context),
                )
              : const SizedBox(width: double.infinity),
        ),
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: BackupNumbers(
            backup: _info,
            now: library ?? const BackupInfo(),
            loading: loading,
          ),
        ),
        const SizedBox(height: 16),
        if (empty)
          SheetNote(
            icon: Icons.info,
            color: colors.onSurfaceVariant,
            text: 'Your library is empty, so nothing will be replaced.',
          )
        else if (library != null)
          SheetNote(
            icon: Icons.warning,
            color: colors.error,
            text: loses
                ? 'Your whole library is replaced with this backup. The '
                    'numbers in red are less than you have now — that '
                    'difference would be lost.'
                : 'Your whole library is replaced with this backup. Changes '
                    'made since it was made won’t be kept.',
          ),
      ],
    );
  }

  /// "Downloading · 3.1 of 8.6 MB" over a bar, then "Reading the backup…".
  Widget _fetching(BuildContext context) {
    final theme = Theme.of(context);
    final reading = !widget.downloads || _progress?.step == RestoreStep.check;
    final detail = _progress?.detail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          reading
              ? 'Reading the backup…'
              : detail == null
                  ? '${widget.fetchLabel}…'
                  : '${widget.fetchLabel} · $detail',
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            minHeight: 4,
            value: reading ? null : _progress?.stepFraction,
          ),
        ),
      ],
    );
  }

  Widget _stepsBody(BuildContext context) {
    final current = _progress?.step;
    return ProgressSteps(
      labels: [for (final step in _steps) _stepLabel(step)],
      current: current == null ? 0 : _steps.indexOf(current),
      fraction: _progress?.stepFraction,
      detail: _progress?.detail,
    );
  }

  static String _stepLabel(RestoreStep step) => switch (step) {
        RestoreStep.download => 'Download the backup',
        RestoreStep.check => 'Check the backup',
        RestoreStep.covers => 'Restore covers',
        RestoreStep.library => 'Restore books and sessions',
      };

  Widget _doneBody(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final summary = _result?.summary;
    if (summary == null) {
      return SheetNote(
        icon: Icons.check_circle,
        color: colors.primary,
        text: _result?.message ?? '',
      );
    }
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
              SheetStat(value: summary.books, label: 'books'),
              SheetStat(value: summary.sessions, label: 'sessions'),
              SheetStat(value: summary.covers, label: 'covers'),
              SheetStat(value: summary.tags, label: 'tags'),
              SheetStat(value: summary.goals, label: 'goals'),
            ],
          ),
        ),
        if (summary.skipped > 0) ...[
          const SizedBox(height: 16),
          SheetNote(
            icon: Icons.info,
            color: colors.onSurfaceVariant,
            text: '${summary.skipped} '
                '${summary.skipped == 1 ? 'entry' : 'entries'} in the backup '
                'couldn’t be read and ${summary.skipped == 1 ? 'was' : 'were'} '
                'left out.',
          ),
        ],
      ],
    );
  }

  Widget _failedBody(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SheetNote(
      icon: Icons.error,
      color: colors.error,
      text: _result?.message ?? '',
    );
  }
}

/// A line of explanation with its icon: a warning, a note, an error.
class SheetNote extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const SheetNote({super.key, required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// One count of what came back: the number above its word.
class SheetStat extends StatelessWidget {
  final int value;
  final String label;

  const SheetStat({super.key, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(
            NumberFormat.decimalPattern().format(value),
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
