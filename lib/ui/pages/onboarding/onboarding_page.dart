import 'dart:async';
import 'dart:io';

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/auto_backup_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/ui/pages/settings/widgets/import_sheet.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/drive_logo.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:url_launcher/url_launcher.dart';

enum _TileState { idle, loading, success, error }

/// The first run, in two pages: where the reader's books are now, which takes
/// them straight to bringing those in, then automatic backup. What the app
/// does is learned in the app, where each empty tab says what to do.
class OnboardingPage extends StatefulWidget {
  final VoidCallback onDone;
  final ImportExportService importExportService;
  final bool hasBooks;

  /// Shows both pages as a new reader sees them, changing nothing: for
  /// Settings → Developer.
  final bool preview;

  const OnboardingPage({
    super.key,
    required this.onDone,
    required this.importExportService,
    required this.hasBooks,
    this.preview = false,
  });

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    if (widget.preview) return;
    AnalyticsService.instance.screen('onboarding');
    AnalyticsService.instance.onboardingStep('welcome');
  }

  bool _backupLogged = false;

  void _onPageChanged(int page) {
    setState(() => _page = page);
    if (page != 1 || _backupLogged || widget.preview) return;
    _backupLogged = true;
    AnalyticsService.instance.onboardingStep('backup');
  }

  /// On to backup, or into the app when that is already set up: restoring
  /// from Drive or a folder chooses it.
  void _afterWelcome() {
    if (!widget.preview &&
        AutoBackupService.instance.status.value.connected) {
      _finish();
      return;
    }
    _turnTo(1);
  }

  void _turnTo(int page) => _controller.animateToPage(
    page,
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeInOut,
  );

  Future<void> _finish() async {
    if (!widget.preview) {
      await SettingsViewModel.setHasSeenOnboarding();
      AnalyticsService.instance.onboardingFinished();
    }
    widget.onDone();
  }

  /// What a choice does in a preview, where it can't be carried out: says so,
  /// and offers the way out.
  void _showPreviewOnly() => AppSnackbar.show(
    'Not in a preview.',
    actionLabel: 'Close',
    onAction: () {
      if (mounted) _finish();
    },
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return _turnTo(0);
        // Its Close button has nothing left to close.
        if (widget.preview) {
          scaffoldMessengerKey.currentState?.hideCurrentSnackBar();
        }
      },
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        // A tablet keeps the pages to a phone-like column.
        body: PageFrame(
          color: colorScheme.surface,
          child: SafeArea(
            child: PageView(
              controller: _controller,
              // An answer turns the page: a swipe would skip the question.
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: _onPageChanged,
              children: [
                _WelcomeContent(
                  importExportService: widget.importExportService,
                  hasBooks: widget.hasBooks && !widget.preview,
                  onPreviewTap: widget.preview ? _showPreviewOnly : null,
                  onNext: _afterWelcome,
                ),
                Column(
                  children: [
                    Expanded(
                      child: _BackupContent(
                        onPreviewTap: widget.preview ? _showPreviewOnly : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                      child: ValueListenableBuilder(
                        valueListenable: AutoBackupService.instance.status,
                        builder: (context, status, _) => status.connected
                            ? _WideButton(
                                label: 'Go to My Library',
                                onPressed: _finish,
                              )
                            : _WideButton(
                                label: 'Not Now',
                                quiet: true,
                                onPressed: _finish,
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WideButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  /// For passing on what the page offers, rather than going along with it.
  final bool quiet;

  const _WideButton({
    required this.label,
    required this.onPressed,
    this.quiet = false,
  });

  @override
  Widget build(BuildContext context) {
    const size = Size.fromHeight(56);
    const text = TextStyle(fontSize: 16, fontWeight: FontWeight.bold);
    return quiet
        ? TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(minimumSize: size, textStyle: text),
            child: Text(label),
          )
        : FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(minimumSize: size, textStyle: text),
            child: Text(label),
          );
  }
}

// ─── Welcome page ─────────────────────────────────────────────────────────────

/// One place books can be brought in from, in the sheet an answer opens.
class _Source {
  final Widget leading;
  final String title;
  final String hint;
  final VoidCallback onTap;

  /// Changes nothing in the app, so it works in a preview too.
  final bool worksInPreview;

  const _Source({
    required this.leading,
    required this.title,
    required this.hint,
    required this.onTap,
    this.worksInPreview = false,
  });
}

/// Says what the app is for, then asks where the reader's books are now. Each
/// answer goes straight to it: the next page, an import or a restore.
class _WelcomeContent extends StatefulWidget {
  final ImportExportService importExportService;

  /// Nothing to ask someone whose books are already here.
  final bool hasBooks;

  /// Stands in for every import and restore in a preview; null otherwise.
  final VoidCallback? onPreviewTap;
  final VoidCallback onNext;

  const _WelcomeContent({
    required this.importExportService,
    required this.hasBooks,
    required this.onPreviewTap,
    required this.onNext,
  });

  @override
  State<_WelcomeContent> createState() => _WelcomeContentState();
}

class _WelcomeContentState extends State<_WelcomeContent> {
  _TileState _restore = _TileState.idle;
  String? _restoreMessage;
  ImportProgress? _progress;

  bool get _restoring => _restore == _TileState.loading;

  final _loggedAnswers = <String>{};

  void _log(String answer) {
    if (widget.onPreviewTap != null || !_loggedAnswers.add(answer)) return;
    AnalyticsService.instance.onboardingAnswered(answer);
  }

  void _startFresh() {
    _log('fresh');
    widget.onNext();
  }

  void _chooseApp() {
    _log('app');
    _showSources(
      title: 'Import your books',
      subtitle: 'Which app are they in?',
      sources: [
        _Source(
          leading: const _AppLogo('assets/icon/goodreads.png', size: 32),
          title: 'Goodreads',
          hint: 'Use its library export (.csv)',
          onTap: () => _import(ImportSource.goodreads),
        ),
        _Source(
          leading: const _AppLogo('assets/icon/storygraph.png', size: 32),
          title: 'StoryGraph',
          hint: 'Use its library export (.csv)',
          onTap: () => _import(ImportSource.storygraph),
        ),
        _Source(
          leading: const _AppLogo('assets/icon/bookmory.png', size: 32),
          title: 'Bookmory',
          hint: 'Use its Database export (.db) or a backup',
          onTap: () => _import(ImportSource.bookmory),
        ),
        _Source(
          // As wide as the logos above.
          leading: const SizedBox(width: 32, child: Icon(Icons.email)),
          title: 'Request another app',
          hint: 'Email us the one you use',
          onTap: _requestApp,
          worksInPreview: true,
        ),
      ],
    );
  }

  /// Opens an email asking for an app ReadStats can't import from yet, for the
  /// reader to fill in and send.
  Future<void> _requestApp() async {
    const address = 'readstatsdev@gmail.com';
    final subject = Uri.encodeComponent('ReadStats Import Request');
    final body = Uri.encodeComponent(
      'Please add importing from this app:\r\n\r\n'
      'App name: \r\n'
      'Can it export your books, and as what kind of file? ',
    );
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse('mailto:$address?subject=$subject&body=$body'),
      );
    } catch (_) {
      // Said below, like having no email app.
    }
    if (!opened) {
      AppSnackbar.show('Couldn’t open an email app. Write to $address');
    }
  }

  /// Where a ReadStats backup can come from — after a reinstall or on a new
  /// phone, most likely the automatic backups in Drive or a folder.
  void _chooseBackup() {
    _log('backup');
    final service = AutoBackupService.instance;
    _showSources(
      title: 'Restore a backup',
      subtitle: 'Where did ReadStats save it?',
      sources: [
        _Source(
          // Icon-sized, level with the folder and file icons below.
          leading: const DriveLogo(size: 24),
          title: 'Google Drive',
          hint: 'Your automatic backups',
          onTap: () => _runRestore(
            (report) => _restoreFromAutoBackup(
              () => service.useDrive().then((_) => true),
              report,
            ),
          ),
        ),
        _Source(
          leading: const Icon(Icons.folder),
          title: Platform.isIOS ? 'A folder in Files' : 'A folder',
          hint: 'Pick the folder your backups are in',
          onTap: () => _runRestore(
            (report) => _restoreFromAutoBackup(service.useFolder, report),
          ),
        ),
        _Source(
          leading: const Icon(Icons.insert_drive_file),
          title: 'A file',
          hint: 'A backup you exported (.zip)',
          // Also takes a legacy books-only CSV export.
          onTap: () => _runRestore(
            (report) =>
                widget.importExportService.importBackup(onProgress: report),
          ),
        ),
      ],
    );
  }

  void _showSources({
    required String title,
    required String subtitle,
    required List<_Source> sources,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.onSurfaceVariant.withAlpha(80),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleLarge),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 4),
              for (final source in sources)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  leading: IconTheme.merge(
                    data: IconThemeData(color: colors.onSurfaceVariant),
                    child: source.leading,
                  ),
                  title: Text(
                    source.title,
                    style: TextStyle(color: colors.onSurface),
                  ),
                  subtitle: Text(
                    source.hint,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  trailing: Icon(
                    Icons.chevron_right,
                    color: colors.onSurfaceVariant,
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    final onPreviewTap = source.worksInPreview
                        ? null
                        : widget.onPreviewTap;
                    (onPreviewTap ?? source.onTap)();
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  /// Through the import sheet, where the books are chosen and it says how each
  /// one went; with some in, there is nothing left to ask here.
  Future<void> _import(ImportSource source) async {
    final outcome = await showImportSheet(
      context,
      io: widget.importExportService,
      source: source,
    );
    if (mounted && (outcome?.books ?? 0) > 0) widget.onNext();
  }

  /// Runs [restore] with its progress on the answer's own tile, then goes on.
  Future<void> _runRestore(
    Future<ImportExportResult> Function(ImportProgressCallback report) restore,
  ) async {
    setState(() {
      _restore = _TileState.loading;
      _restoreMessage = null;
    });
    final result = await restore((progress) {
      if (mounted) setState(() => _progress = progress);
    });
    if (!mounted) return;
    final empty = result.success && result.message.startsWith('Imported 0');
    // Backing out of a picker or sign-in isn't a failure: the tile is just as
    // it was.
    final canceled = !result.success && result.message == 'Cancelled.';
    final failed = empty || !result.success;
    setState(() {
      _progress = null;
      _restore = failed && !canceled ? _TileState.error : _TileState.idle;
      _restoreMessage = empty
          ? 'No books found. Try a different file.'
          : result.message;
    });
    if (failed) return;
    AppSnackbar.show(result.message);
    widget.onNext();
  }

  /// Points automatic backup at Drive or a folder via [choose], then restores
  /// the newest backup there. The destination stays chosen, so backups carry
  /// on from where the old install left off.
  Future<ImportExportResult> _restoreFromAutoBackup(
    Future<bool> Function() choose,
    ImportProgressCallback report,
  ) async {
    final service = AutoBackupService.instance;
    try {
      if (!await choose()) {
        return const ImportExportResult(success: false, message: 'Cancelled.');
      }
      report(const ImportProgress('Looking for backups…'));
      final backups = await service.listBackups();
      if (backups.isEmpty) {
        return const ImportExportResult(
          success: false,
          message: 'No backups there yet. New ones will be saved there '
              'automatically.',
        );
      }
      // A whole library at once isn't something to celebrate medal by medal.
      MilestoneService.beginBulkChange();
      try {
        return await service.restore(backups.first, onProgress: report);
      } finally {
        MilestoneService.endBulkChange();
      }
    } on GoogleSignInException catch (e) {
      return ImportExportResult(
        success: false,
        message: e.code == GoogleSignInExceptionCode.canceled
            ? 'Cancelled.'
            : 'Couldn’t connect: ${e.description ?? e.code.name}',
      );
    } on BackupException catch (e) {
      return ImportExportResult(success: false, message: e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const _AppLogo('assets/icon/readstats.png', size: 112),
              const SizedBox(height: 24),
              Text(
                'Welcome to ReadStats',
                style: textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Track your books and see your reading add up.',
                style: textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),
              // A restore's books land before it is done.
              if (widget.hasBooks && !_restoring)
                _WideButton(label: 'Continue', onPressed: widget.onNext)
              else ...[
                Text(
                  'Where are your books now?',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                _ChoiceTile(
                  leading: const _Badge(Icons.add),
                  title: 'I’m starting fresh',
                  subtitle: 'Add them as you read',
                  state: _TileState.idle,
                  message: null,
                  onTap: _restoring ? null : _startFresh,
                ),
                const SizedBox(height: 12),
                _ChoiceTile(
                  leading: const _Badge(Icons.move_to_inbox),
                  title: 'In another app',
                  subtitle: 'Import them from there',
                  state: _TileState.idle,
                  message: null,
                  onTap: _restoring ? null : _chooseApp,
                ),
                const SizedBox(height: 12),
                _ChoiceTile(
                  leading: const _Badge(Icons.restore),
                  title: 'In a ReadStats backup',
                  subtitle: 'From Drive, a folder or a file',
                  state: _restore,
                  message: _restoreMessage,
                  progress: _progress,
                  onTap: _chooseBackup,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AppLogo extends StatelessWidget {
  final String asset;
  final double size;

  const _AppLogo(this.asset, {required this.size});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    ),
  );
}

/// An icon the size of the apps' own.
class _Badge extends StatelessWidget {
  final IconData icon;

  const _Badge(this.icon);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 20, color: colorScheme.onPrimaryContainer),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final _TileState state;
  final String? message;

  /// What the running import is doing, shown in place of the subtitle.
  final ImportProgress? progress;

  /// Null while another tile's choice rules this one out — it greys out.
  final VoidCallback? onTap;

  const _ChoiceTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.state,
    required this.message,
    this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isLoading = state == _TileState.loading;

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: leading,
        title: Text(title),
        subtitle: (state == _TileState.success || state == _TileState.error) && message != null
            ? Text(
                message!,
                style: TextStyle(
                  color: state == _TileState.success ? Colors.green : colorScheme.error,
                ),
              )
            : isLoading && progress != null
                ? Text(progress!.label)
                : subtitle != null
                    ? Text(subtitle!)
                    : null,
        trailing: isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  // Fills as the import goes, once there is something to
                  // count; spins until then.
                  value: progress?.fraction,
                  strokeWidth: 2,
                  color: colorScheme.primary,
                ),
              )
            : state == _TileState.success
                ? const Icon(Icons.check_circle, color: Colors.green)
                : state == _TileState.error
                    ? Icon(Icons.error, color: colorScheme.error)
                    : Icon(
                        FluentIcons.chevron_right_24_filled,
                        color: colorScheme.onSurfaceVariant,
                      ),
        enabled: onTap != null || state != _TileState.idle,
        onTap: isLoading || state == _TileState.success ? null : onTap,
      ),
    );
  }
}

// ─── Backup page ──────────────────────────────────────────────────────────────

/// Offers automatic backup, to Google Drive or a folder. Skipping is the
/// page's own button; the hint says where to find it later.
class _BackupContent extends StatefulWidget {
  /// Stands in for choosing a destination in a preview; null otherwise.
  final VoidCallback? onPreviewTap;

  const _BackupContent({required this.onPreviewTap});

  @override
  State<_BackupContent> createState() => _BackupContentState();
}

class _BackupContentState extends State<_BackupContent> {
  final Map<BackupDestinationKind, _TileState> _states = {
    BackupDestinationKind.drive: _TileState.idle,
    BackupDestinationKind.folder: _TileState.idle,
  };
  final Map<BackupDestinationKind, String> _messages = {};

  @override
  void initState() {
    super.initState();
    // Back again after choosing one, or a preview with backup set up.
    final status = AutoBackupService.instance.status.value;
    final kind = status.kind;
    if (kind != null) {
      _states[kind] = _TileState.success;
      _messages[kind] = _doneMessage(kind, status.label ?? '');
    }
  }

  static String _doneMessage(BackupDestinationKind kind, String label) =>
      kind == BackupDestinationKind.drive
          ? 'Backing up automatically to $label'
          : 'Backing up automatically to “$label”';

  /// One destination at a time: once one is chosen, or while one is being
  /// chosen, the other is out.
  bool get _settled => _states.values
      .any((s) => s == _TileState.loading || s == _TileState.success);

  Future<void> _choose(BackupDestinationKind kind) async {
    final onPreviewTap = widget.onPreviewTap;
    if (onPreviewTap != null) return onPreviewTap();
    final service = AutoBackupService.instance;
    setState(() {
      _states[kind] = _TileState.loading;
      _messages.remove(kind);
    });
    try {
      final chosen = switch (kind) {
        BackupDestinationKind.drive =>
          await service.useDrive().then((_) => true),
        BackupDestinationKind.folder => await service.useFolder(),
      };
      if (!mounted) return;
      if (!chosen) {
        setState(() => _states[kind] = _TileState.idle);
        return;
      }
      // In the background: the tour shouldn't wait on packing covers. Skips
      // an empty library, so a new phone never replaces the backups already
      // there with nothing.
      unawaited(service.backUpIfWorthIt().catchError((_) => false));
      setState(() {
        _states[kind] = _TileState.success;
        _messages[kind] =
            _doneMessage(kind, service.status.value.label ?? '');
      });
    } on GoogleSignInException catch (e) {
      if (!mounted) return;
      final canceled = e.code == GoogleSignInExceptionCode.canceled;
      setState(() {
        _states[kind] = canceled ? _TileState.idle : _TileState.error;
        if (!canceled) {
          _messages[kind] =
              'Couldn’t connect: ${e.description ?? e.code.name}';
        }
      });
    } on BackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _states[kind] = _TileState.error;
        _messages[kind] = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final ios = Platform.isIOS;

    VoidCallback? tap(BackupDestinationKind kind) =>
        _settled && _states[kind] == _TileState.idle
            ? null
            : () => _choose(kind);

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Keep Your Library Safe',
                style: textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'ReadStats can back up your library once a day, so it isn’t '
                'lost if you lose or change your phone.',
                style: textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              _ChoiceTile(
                // Drive's own icon, as the import tiles show Goodreads'.
                leading: const DriveLogo(),
                title: 'Back up to Google Drive',
                subtitle: 'Safe even if you lose your phone',
                state: _states[BackupDestinationKind.drive]!,
                message: _messages[BackupDestinationKind.drive],
                onTap: tap(BackupDestinationKind.drive),
              ),
              const SizedBox(height: 16),
              _ChoiceTile(
                leading: const _Badge(Icons.folder),
                title: 'Back up to a folder',
                subtitle: ios
                    ? 'In Files or iCloud Drive, no account needed'
                    : 'On this device, no account needed',
                state: _states[BackupDestinationKind.folder]!,
                message: _messages[BackupDestinationKind.folder],
                onTap: tap(BackupDestinationKind.folder),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    FluentIcons.info_16_regular,
                    size: 14,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'You can set this up any time in Settings → Data',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
