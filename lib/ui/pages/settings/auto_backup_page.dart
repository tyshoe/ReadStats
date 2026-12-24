import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/auto_backup_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/ui/pages/settings/widgets/backup_numbers.dart';
import 'package:read_stats/ui/pages/settings/widgets/backup_result.dart';
import 'package:read_stats/ui/pages/settings/widgets/progress_steps.dart';
import 'package:read_stats/ui/pages/settings/widgets/restore_sheet.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/drive_logo.dart';
import 'package:read_stats/ui/widgets/import_progress_dialog.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';
import 'package:read_stats/ui/widgets/top_notice.dart';

/// Backup & Restore: where automatic backups go (Google Drive or a folder),
/// the daily switch, and the backups there to restore from — then a backup
/// as a file, made or restored by hand.
class AutoBackupPage extends StatefulWidget {
  /// Called after a restore lands, so every tab reloads.
  final VoidCallback onRestored;

  /// Exports and restores backup files.
  final ImportExportService io;

  const AutoBackupPage({
    super.key,
    required this.onRestored,
    required this.io,
  });

  /// Whether the page is open. A backup that ends while it is says so on
  /// the page; otherwise in a heads-up card at the top of the app.
  static bool get isOpen => _open > 0;
  static int _open = 0;

  @override
  State<AutoBackupPage> createState() => _AutoBackupPageState();
}

class _AutoBackupPageState extends State<AutoBackupPage> {
  final _service = AutoBackupService.instance;

  /// Null while loading; empty when there are none yet.
  List<BackupFile>? _backups;
  String? _listError;
  bool _choosing = false;

  /// Whether every backup shows, or only the newest [_collapsedCount] — so
  /// a full list doesn't push the backup file section out of sight.
  bool _showAllBackups = false;

  /// History rows opened to show everything their backup holds.
  final _expanded = <String>{};
  static const _collapsedCount = 3;

  /// Whether the Drive account's email shows in full. Hidden by default so
  /// a screen shown to someone or recorded doesn't give it away; a tap
  /// reveals it until the page is left.
  bool _showEmail = false;

  /// Whether a backup was running at the last status change.
  bool _wasRunning = false;

  /// How far an export under way has got; null when none is.
  BackupProgress? _exporting;

  /// How the last backup and export made while the page is open ended,
  /// shown where their steps were until closed.
  BackupOutcome? _backupResult;
  ImportExportResult? _exportResult;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('auto_backup');
    AutoBackupPage._open++;
    _wasRunning = _service.status.value.running;
    _service.status.addListener(_onStatus);
    _service.outcome.addListener(_onOutcome);
    if (_service.status.value.connected) _loadBackups();
  }

  @override
  void dispose() {
    AutoBackupPage._open--;
    _service.status.removeListener(_onStatus);
    _service.outcome.removeListener(_onOutcome);
    super.dispose();
  }

  void _onOutcome() {
    final outcome = _service.outcome.value;
    if (outcome != null && mounted) setState(() => _backupResult = outcome);
  }

  /// A backup the app started on its own — the daily one, landing while this
  /// page is open — shows up in the list when it finishes.
  void _onStatus() {
    final status = _service.status.value;
    if (_wasRunning && !status.running && status.connected && mounted) {
      _loadBackups();
    }
    // A new backup's steps take the last one's result's place.
    if (status.running && !_wasRunning && mounted) {
      setState(() => _backupResult = null);
    }
    _wasRunning = status.running;
  }

  Future<void> _loadBackups() async {
    setState(() => _listError = null);
    try {
      final backups = await _service.listBackups();
      if (mounted) setState(() => _backups = backups);
    } on BackupException catch (e) {
      if (mounted) setState(() => _listError = e.message);
    }
  }

  /// Runs a destination choice — Drive, a folder, or the same one again —
  /// then makes the first backup there.
  Future<void> _choose(Future<bool> Function() choose) async {
    setState(() => _choosing = true);
    try {
      if (!await choose()) return;
      if (!mounted) return;
      setState(() => _backups = null);
      try {
        await _service.backUpIfWorthIt();
      } on BackupException {
        // Shown in the status card, like every backup's result.
      }
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        AppSnackbar.show(
          'Couldn’t connect: ${e.description ?? e.code.name}',
          isError: true,
        );
      }
    } on BackupException catch (e) {
      AppSnackbar.show(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  Future<void> _useDrive() => _choose(() async {
    await _service.useDrive();
    return true;
  });

  Future<void> _useFolder() => _choose(_service.useFolder);

  Future<void> _reconnect() => _choose(_service.reconnect);

  /// Its result shows in the status card, or at the top of the app if the
  /// page has been left by then.
  Future<void> _backUpNow() async {
    try {
      await _service.backUpNow();
    } on BackupException {
      // Announced as its outcome, like a saved one.
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        AppSnackbar.show(
          'Couldn’t sign in: ${e.description ?? e.code.name}',
          isError: true,
        );
      }
    }
    // The list reloads itself as the backup finishes (see [_onStatus]).
  }

  /// A backup file to the share sheet, its steps shown under its row and
  /// then how it ended. The page stays usable, and can be left: the result
  /// then comes as a heads-up card.
  Future<void> _export() async {
    if (importBanner.value != null) {
      AppSnackbar.show('An import is already running.');
      return;
    }
    setState(() {
      _exporting = const BackupProgress(BackupStep.read);
      _exportResult = null;
    });
    final ImportExportResult result;
    try {
      result = await widget.io.exportBackup(
        onProgress: (value) {
          if (mounted) setState(() => _exporting = value);
        },
      );
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
    if (mounted) {
      setState(() => _exportResult = result);
    } else if (!result.cancelled) {
      showTopNotice(TopNotice(
        icon: result.success ? Icons.check_circle : Icons.error,
        title: result.success ? 'Backup file exported' : 'Export failed',
        body: result.message,
        isError: !result.success,
      ));
    }
  }

  void _confirmChange(AutoBackupStatus status) {
    final drive = status.kind == BackupDestinationKind.drive;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change where backups go?'),
        content: Text(
          drive
              ? 'ReadStats stops backing up to Google Drive and gives up access '
                    'to it. The backups already there stay, and you can come back '
                    'to them any time.'
              : 'ReadStats stops backing up to “${status.label}”. The backups '
                    'already there stay, and you can choose the folder again any '
                    'time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _service.stop();
              if (mounted) setState(() => _backups = null);
            },
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  /// Shows what [backup] holds beside the library, then restores it in the
  /// same sheet.
  Future<void> _restore(BackupFile backup) async {
    if (importBanner.value != null) {
      AppSnackbar.show('An import is already running.');
      return;
    }
    await showRestoreSheet(
      context,
      io: widget.io,
      known: _info(backup),
      downloads: true,
      obtain: (report) async =>
          (await _service.fetchBackup(backup, onProgress: report)).path,
      discard: (path) async {
        final file = File(path);
        if (await file.exists()) await file.delete();
      },
      source: _service.status.value.kind?.name ?? 'backup',
      onRestored: widget.onRestored,
    );
  }

  /// Picks a backup file and offers it in the restore sheet. The sheet
  /// opens as soon as a file is chosen — one from a cloud folder can take a
  /// while to be copied in, and the sheet shows that wait, then what's in it.
  Future<void> _restoreFile() async {
    if (importBanner.value != null) {
      AppSnackbar.show('An import is already running.');
      return;
    }
    final io = widget.io;
    final picked = Completer<String?>();
    Future<void>? sheet;
    void openSheet() => sheet ??= showRestoreSheet(
          context,
          io: io,
          downloads: true,
          fetchLabel: 'Getting the file',
          obtain: (_) async {
            final path = await picked.future;
            // Nothing chosen, or an old books-only CSV, added below instead.
            if (path == null || ImportExportService.isLegacyCsv(path)) {
              throw const RestoreSheetClosed();
            }
            return path;
          },
          onRestored: widget.onRestored,
        );
    try {
      final String? path;
      try {
        path = await io.pickBackupFile(onProgress: (_) {
          if (mounted) openSheet();
        });
      } catch (e) {
        // An open sheet says what went wrong; else it's said here.
        picked.completeError(e);
        if (sheet == null) {
          AppSnackbar.show(ImportExportService.restoreErrorMessage(e),
              isError: true);
        }
        await sheet;
        return;
      }
      picked.complete(path);
      if (path == null) return;
      if (ImportExportService.isLegacyCsv(path)) {
        await sheet;
        await _importLegacyCsv(path);
        return;
      }
      // Copied in without a word from the picker: open it now.
      if (mounted) openSheet();
      await sheet;
    } finally {
      io.clearPickedFiles();
    }
  }

  /// A lone CSV from the old per-type export: added straight in, as before.
  Future<void> _importLegacyCsv(String path) async {
    MilestoneService.beginBulkChange();
    final ImportExportResult result;
    try {
      importBanner.value = const ImportProgress('Importing…');
      result = await widget.io.importLegacyCsvFile(path);
    } finally {
      importBanner.value = null;
      MilestoneService.endBulkChange();
    }
    AppSnackbar.show(result.message, isError: !result.success);
    if (result.success) widget.onRestored();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
        title: const Text('Backup & Restore'),
        backgroundColor: colors.surfaceContainer,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      ),
      body: PageFrame(
        child: ValueListenableBuilder<AutoBackupStatus>(
        valueListenable: _service.status,
        builder: (context, status, _) =>
            status.connected ? _connected(context, status) : _intro(context),
        ),
      ),
    );
  }

  // ─── Not set up ───────────────────────────────────────────────────────────

  Widget _intro(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ios = Platform.isIOS;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 24),
      children: [
        Center(
          child: CircleAvatar(
            radius: 36,
            backgroundColor: colors.primary.withAlpha(40),
            child: Icon(Icons.backup, size: 36, color: colors.primary),
          ),
        ),
        const SizedBox(height: 20),
        Semantics(
          container: true,
          header: true,
          child: Text(
            'Keep your library safe',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Backed up automatically, so it’s there if you lose or change '
          'your phone.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        const Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              _Point(
                icon: Icons.event_repeat,
                title: 'Automatic',
                body: 'Once a day, when your library has changed',
              ),
              _Point(
                icon: Icons.history,
                title: 'The last ${AutoBackupService.keepDaily} kept',
                body: 'Plus your last ${AutoBackupService.keepManual} '
                    'manual ones',
              ),
            ],
          ),
        ),
        _section(
          context,
          'Choose where to keep it',
          padding: const EdgeInsets.only(top: 24),
          [
            _Choice(
              icon: Icons.add_to_drive,
              // Icon-sized, level with the folder icon below.
              logo: const DriveLogo(size: 24),
              title: 'Google Drive',
              body: 'Safe even if you lose your phone',
              onTap: _choosing ? null : _useDrive,
            ),
            _Choice(
              icon: Icons.folder,
              title: ios ? 'A folder in Files' : 'A folder on this device',
              body: ios
                  ? 'No account needed. iCloud Drive keeps it off your phone'
                  : 'No account needed. One that syncs keeps it off your '
                        'phone',
              onTap: _choosing ? null : _useFolder,
            ),
          ],
        ),
        _fileSection(context, padding: const EdgeInsets.only(top: 24)),
      ],
    );
  }

  // ─── Set up ───────────────────────────────────────────────────────────────

  Widget _connected(BuildContext context, AutoBackupStatus status) {
    final colors = Theme.of(context).colorScheme;
    final backups = _backups;

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadBackups,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: _statusCard(context, status),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text(
                    status.lastBackup == null
                        ? 'No backup saved yet'
                        : 'Last backup ${backupTimeLabel(status.lastBackup!)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ),
                // Unreachable until it's chosen again — the card says so.
                if (!status.needsReconnect)
                  _section(context, 'Backups', [
                    if (_listError != null)
                      ListTile(
                        title: Text(
                          _listError!,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                        trailing: TextButton(
                          onPressed: _loadBackups,
                          child: const Text('Retry'),
                        ),
                      )
                    else if (backups == null)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (backups.isEmpty)
                      ListTile(
                        title: Text(
                          'Nothing here yet',
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      )
                    else ...[
                      for (final backup in _showAllBackups
                          ? backups
                          : backups.take(_collapsedCount))
                        _historyRow(context, backup, status),
                      // A small centred control under the list, not another
                      // row that could pass for a backup.
                      if (backups.length > _collapsedCount)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Center(
                            child: TextButton.icon(
                              onPressed: () => setState(
                                () => _showAllBackups = !_showAllBackups,
                              ),
                              icon: Icon(
                                _showAllBackups
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                              ),
                              label: Text(
                                _showAllBackups
                                    ? 'Show fewer'
                                    : 'Show all ${backups.length}',
                              ),
                            ),
                          ),
                        ),
                    ],
                  ]),
                _fileSection(context),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              // The card above shows how one under way is going.
              onPressed: status.running || status.needsReconnect
                  ? null
                  : _backUpNow,
              child: const Text('Back up now'),
            ),
          ),
        ),
      ],
    );
  }

  /// Where backups go and how they stand, in one card: the place, when the
  /// last one landed — or the steps of the one under way, or what went
  /// wrong — and the daily switch.
  Widget _statusCard(BuildContext context, AutoBackupStatus status) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final drive = status.kind == BackupDestinationKind.drive;
    final failed = status.error != null && !status.running;

    final String headline;
    if (status.running) {
      headline = 'Backing up…';
    } else if (failed) {
      headline = 'The last backup didn’t finish';
    } else {
      headline = drive ? 'Google Drive' : 'Folder';
    }
    final place = drive
        ? (_showEmail ? status.label ?? '' : _maskEmail(status.label ?? ''))
        : status.label ?? '';
    // The place is the headline unless something else is to be said.
    final where = headline == 'Google Drive' || headline == 'Folder'
        ? place
        : '${drive ? 'Google Drive' : 'Folder'} · $place';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: AnimatedSize(
        duration: motionDuration(context, const Duration(milliseconds: 200)),
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
              child: Row(
                children: [
                  // Rounded squares, as onboarding shows these places:
                  // Drive's own icon, else a tinted tile.
                  if (drive && !failed)
                    const DriveLogo(size: 44)
                  else
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: failed
                            ? colors.errorContainer
                            : colors.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        failed ? Icons.error : Icons.folder,
                        color: failed
                            ? colors.onErrorContainer
                            : colors.onPrimaryContainer,
                      ),
                    ),
                  const SizedBox(width: 16),
                  Expanded(
                    // The account shows in full on a tap, so a screen shown
                    // to someone doesn't give it away.
                    child: Semantics(
                      container: true,
                      button: drive,
                      hint: !drive
                          ? null
                          : _showEmail
                          ? 'Hides the address'
                          : 'Shows the full address',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: drive
                            ? () => setState(() => _showEmail = !_showEmail)
                            : null,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: kMinInteractiveDimension,
                          ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headline,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          where,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: status.running || _choosing
                        ? null
                        : () => _confirmChange(status),
                    child: const Text('Change'),
                  ),
                ],
              ),
            ),
            if (status.running)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: _backupSteps(
                  status.progress,
                  saveLabel: drive ? 'Upload to Google Drive' : 'Save to the folder',
                  tidy: true,
                ),
              )
            else if (_backupResult case final result?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ResultPanel(
                      tone: result.saved ? ResultTone.success : ResultTone.error,
                      title: backupOutcomeText(result).title,
                      body: backupOutcomeText(result).body,
                      onClose: () => setState(() => _backupResult = null),
                    ),
                    if (status.needsReconnect)
                      TextButton(
                        onPressed: _choosing ? null : _reconnect,
                        child: Text(drive ? 'Reconnect' : 'Choose folder'),
                      ),
                  ],
                ),
              )
            else if (failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        status.error!,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: colors.error),
                      ),
                    ),
                    if (status.needsReconnect)
                      TextButton(
                        onPressed: _choosing ? null : _reconnect,
                        child: Text(drive ? 'Reconnect' : 'Choose folder'),
                      ),
                  ],
                ),
              ),
            const Divider(height: 1),
            SwitchListTile(
              title: const Text('Automatic backups'),
              subtitle: Text(
                status.auto
                    ? 'Once a day, when your library has changed'
                    : 'Off — only when you tap Back up now',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              value: status.auto,
              onChanged: _service.setAuto,
            ),
          ],
        ),
      ),
    );
  }

  /// A backup's steps as they go, the last being [saveLabel] — then, with
  /// [tidy], clearing out the old ones.
  Widget _backupSteps(
    BackupProgress? progress, {
    required String saveLabel,
    bool tidy = false,
  }) {
    final steps = [
      BackupStep.read,
      BackupStep.pack,
      BackupStep.check,
      BackupStep.save,
      if (tidy) BackupStep.tidy,
    ];
    return ProgressSteps(
      labels: [
        for (final step in steps)
          switch (step) {
            BackupStep.read => 'Read your library',
            BackupStep.pack => 'Pack covers',
            BackupStep.check => 'Check the backup',
            BackupStep.save => saveLabel,
            BackupStep.tidy => 'Clear out old ones',
          },
      ],
      current: progress == null ? 0 : steps.indexOf(progress.step),
      fraction: progress?.fraction,
      detail: progress?.detail,
    );
  }

  /// One backup: when, which kind, its main numbers and size — tapped open
  /// for the rest of what it holds.
  Widget _historyRow(
      BuildContext context, BackupFile backup, AutoBackupStatus status) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final open = _expanded.contains(backup.id);
    final info = _info(backup);
    return Column(
      children: [
        ListTile(
          onTap: () => setState(() {
            if (!_expanded.remove(backup.id)) _expanded.add(backup.id);
          }),
          title: Text(backupTimeLabel(backup.modified)),
          subtitle: Text(
            _detail(backup),
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          trailing: AnimatedRotation(
            turns: open ? 0.5 : 0,
            duration: motionDuration(context, const Duration(milliseconds: 200)),
            child: Icon(Icons.expand_more, color: colors.onSurfaceVariant),
          ),
        ),
        AnimatedSize(
          duration: motionDuration(context, const Duration(milliseconds: 200)),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: !open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                        child: BackupNumbers.hasDetails(info)
                            ? BackupNumbers(backup: info)
                            // Saved before the rest was recorded.
                            : Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  'Saved before the rest of its details '
                                  'were kept. Restore shows them all first '
                                  '— nothing changes until you confirm.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 12),
                      // Asks first, beside the library it would replace.
                      FilledButton.tonalIcon(
                        style: AppTheme.tonalButton(context),
                        onPressed:
                            status.running ? null : () => _restore(backup),
                        icon: const Icon(Icons.settings_backup_restore),
                        label: const Text('Restore this backup'),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  /// What the list knows of [backup], in the restore sheet's terms.
  static BackupInfo _info(BackupFile backup) => BackupInfo(
        created: backup.modified,
        books: backup.books,
        sessions: backup.sessions,
        covers: backup.covers,
        tags: backup.tags,
        goals: backup.goals,
        lastSession: backup.lastSession,
        sizeBytes: backup.sizeBytes,
      );

  /// A backup as a file, apart from the automatic ones: one to keep or send
  /// anywhere, or one from anywhere to restore. Exporting shows its steps
  /// under its row, and the page stays usable meanwhile.
  Widget _fileSection(
    BuildContext context, {
    EdgeInsets padding = const EdgeInsets.fromLTRB(16, 16, 16, 0),
  }) {
    final colors = Theme.of(context).colorScheme;
    final exporting = _exporting;
    Widget row(IconData icon, String title, VoidCallback? onTap) => ListTile(
          leading: Icon(icon, color: colors.onSurfaceVariant),
          title: Text(title),
          onTap: onTap,
        );
    return _section(context, 'Files', padding: padding, [
      row(
        Icons.file_upload,
        'Export a backup file',
        exporting == null ? _export : null,
      ),
      if (exporting != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: _backupSteps(exporting, saveLabel: 'Choose where it goes'),
        )
      else if (_exportResult case final result?)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: ResultPanel(
            tone: result.success
                ? ResultTone.success
                : result.cancelled
                    ? ResultTone.neutral
                    : ResultTone.error,
            title: result.success
                ? 'Backup file exported'
                : result.cancelled
                    ? 'Export cancelled'
                    : 'Export failed',
            body: result.cancelled ? 'Nothing was saved or sent.' : result.message,
            onClose: () => setState(() => _exportResult = null),
          ),
        ),
      row(
        Icons.settings_backup_restore,
        'Restore from a file',
        // Not while a backup is reading the library it would replace.
        _service.status.value.running ? null : _restoreFile,
      ),
    ]);
  }

  /// Same header-above-card sections as Settings.
  Widget _section(
    BuildContext context,
    String header,
    List<Widget> children, {
    EdgeInsets padding = const EdgeInsets.fromLTRB(16, 16, 16, 0),
  }) {
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Semantics(
              container: true,
              header: true,
              child: Text(
                header,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            // Grows and shrinks smoothly as the list or steps open and close.
            child: AnimatedSize(
              duration: motionDuration(context, const Duration(milliseconds: 200)),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: Column(children: children),
            ),
          ),
        ],
      ),
    );
  }

  /// "Manual · 137 books · 8.6 MB" (or "Automatic · …") — enough to tell
  /// one from another; the rest is a tap away.
  static String _detail(BackupFile backup) {
    final parts = <String>[
      backup.manual ? 'Manual' : 'Automatic',
      if (backup.books != null) '${backup.books} books',
      if (backup.sizeBytes != null) backupSizeLabel(backup.sizeBytes!),
    ];
    return parts.join(' · ');
  }

  /// "reader@gmail.com" → "re••••••@gmail.com": enough to know your own
  /// account by. The dots are a fixed run, so they don't give away the
  /// name's length either.
  static String _maskEmail(String email) {
    final at = email.lastIndexOf('@');
    if (at < 1) return '••••••';
    final name = email.substring(0, at);
    final shown = name.length > 2 ? 2 : 1;
    return '${name.substring(0, shown)}••••••${email.substring(at)}';
  }
}

/// One line of the intro's what-you-get list.
class _Point extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _Point({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: colors.primary),
      title: Text(title),
      subtitle: Text(body, style: TextStyle(color: colors.onSurfaceVariant)),
    );
  }
}

/// One destination the intro offers.
class _Choice extends StatelessWidget {
  final IconData icon;

  /// Shown in place of [icon]: the service's own logo.
  final Widget? logo;
  final String title;
  final String body;
  final VoidCallback? onTap;

  const _Choice({
    required this.icon,
    this.logo,
    required this.title,
    required this.body,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: logo ?? Icon(icon, color: colors.onSurfaceVariant),
      title: Text(title),
      subtitle: Text(body, style: TextStyle(color: colors.onSurfaceVariant)),
      trailing: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      enabled: onTap != null,
      onTap: onTap,
    );
  }
}
