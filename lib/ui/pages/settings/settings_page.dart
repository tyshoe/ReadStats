import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/app_config.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/auto_backup_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/data/services/news_service.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/news/whats_new_page.dart';
import 'package:read_stats/ui/pages/news/widgets/unread_dot.dart';
import 'package:read_stats/ui/pages/onboarding/onboarding_page.dart';
import 'package:read_stats/ui/pages/settings/auto_backup_page.dart';
import 'package:read_stats/ui/pages/settings/font_page.dart';
import 'package:read_stats/ui/pages/settings/import_export_page.dart';
import 'package:read_stats/ui/pages/settings/notifications_page.dart';
import 'package:read_stats/ui/pages/settings/recently_deleted_page.dart';
import 'package:read_stats/ui/pages/settings/widgets/accent_color_picker.dart';
import 'package:read_stats/ui/pages/settings/widgets/book_type_picker.dart';
import 'package:read_stats/ui/pages/settings/widgets/celebration_tester.dart';
import 'package:read_stats/ui/pages/settings/widgets/currency_picker.dart';
import 'package:read_stats/ui/pages/settings/widgets/date_format_picker.dart';
import 'package:read_stats/ui/pages/settings/widgets/deleted_count_builder.dart';
import 'package:read_stats/ui/pages/settings/widgets/nav_preview.dart';
import 'package:read_stats/ui/pages/settings/widgets/note_tester.dart';
import 'package:read_stats/ui/pages/settings/widgets/rating_style_picker.dart';
import 'package:read_stats/ui/pages/settings/widgets/support_card.dart';
import 'package:read_stats/ui/pages/settings/widgets/theme_mode_picker.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/import_progress_dialog.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/masonry.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsPage extends StatelessWidget {
  final Function(ThemeMode) toggleTheme;
  final ThemeMode themeMode;
  final ImportExportService importExportService;
  final Function() refreshBooks;
  final Function() refreshSessions;
  final SettingsViewModel settingsViewModel;
  final ReadingTimerService timerService;

  const SettingsPage({
    super.key,
    required this.toggleTheme,
    required this.themeMode,
    required this.importExportService,
    required this.refreshBooks,
    required this.refreshSessions,
    required this.settingsViewModel,
    required this.timerService,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    // On a tablet wide enough, the sections sit in two columns, each about
    // a phone's width, under the support card.
    final twoColumns = PageFrame.twoColumns(context);
    final contentWidth = twoColumns
        ? PageFrame.maxTwoColumnWidth
        : PageFrame.maxPageWidth;
    final gutter = PageFrame.gutter(
      context,
      maxWidth: contentWidth,
      min: twoColumns ? 8 : 0,
    );

    // Shown with the app's own tabs around it, so any tab is one tap away.
    return Scaffold(
      appBar: GutteredAppBar(
        maxWidth: contentWidth,
        child: AppBar(
        title: const Text('Settings'),
        backgroundColor: theme.colorScheme.surfaceContainer,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
        children: _arrange(twoColumns, [
          // One child, so both run across the top on a tablet.
          Column(
            children: [
              // What's New first: the dot on Profile's gear leads here, so
              // its other end has to be in sight.
              _buildWhatsNew(context),
              // Then support, so the one place the app asks for anything is
              // easy to find without being a pop-up.
              ValueListenableBuilder<Color>(
                valueListenable: settingsViewModel.accentColorNotifier,
                builder: (context, accent, _) => SupportCard(accent: accent),
              ),
            ],
          ),

          // Appearance Section — global app chrome: theme, accent, typeface.
          _buildSettingsSection(
            context,
            header: 'Appearance',
            children: [
              _buildValueTile(
                context,
                icon: Icons.brightness_6,
                title: 'Theme',
                value: ValueListenableBuilder<ThemeMode>(
                  valueListenable: settingsViewModel.themeModeNotifier,
                  builder: (context, mode, _) =>
                      _valueLabel(context, _getThemeModeString(mode)),
                ),
                onTap: () => showThemeModePicker(context, settingsViewModel, toggleTheme),
              ),
              _buildValueTile(
                context,
                icon: Icons.palette,
                title: 'Accent Color',
                value: ValueListenableBuilder<Color>(
                  valueListenable: settingsViewModel.accentColorNotifier,
                  builder: (context, color, _) => Container(
                    width: 48,
                    height: 28,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                onTap: () => showAccentColorPickerModal(
                  context,
                  settingsViewModel.accentColorNotifier.value,
                      (newColor) => settingsViewModel.setAccentColor(newColor),
                ),
              ),
              _buildValueTile(
                context,
                icon: Icons.text_fields_outlined,
                title: 'Font',
                value: ValueListenableBuilder<String>(
                  valueListenable: settingsViewModel.selectedFontNotifier,
                  builder: (context, selectedFont, _) =>
                      _valueLabel(context, selectedFont),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: FullWidthPage.settings,
                    builder: (context) =>
                        FontSelectionPage(settingsViewModel: settingsViewModel),
                  ),
                ),
              ),
            ],
          ),

          // Navigation Section — an interactive preview of the bottom tab bar.
          // The segmented control sets the bar's style; tapping a tab sets the
          // startup tab. Both settings are configured live, in place.
          _buildSettingsSection(
            context,
            header: 'Navigation',
            children: [
              NavPreview(settingsViewModel: settingsViewModel),
            ],
          ),

          // Defaults Section — how new entries are pre-filled and how stored
          // values (ratings, dates) are formatted throughout the app.
          _buildSettingsSection(
            context,
            header: 'Defaults',
            children: [
              _buildValueTile(
                context,
                icon: Icons.menu_book,
                title: 'Book Format',
                value: ValueListenableBuilder<int>(
                  valueListenable: settingsViewModel.defaultBookTypeNotifier,
                  builder: (context, type, _) =>
                      _valueLabel(context, bookTypeNames[type] ?? "Unknown"),
                ),
                onTap: () => showBookTypePicker(context, settingsViewModel),
              ),
              _buildValueTile(
                context,
                icon: Icons.star,
                title: 'Rating Style',
                value: ValueListenableBuilder<int>(
                  valueListenable: settingsViewModel.defaultRatingStyleNotifier,
                  builder: (context, style, _) =>
                      _valueLabel(context, ratingStyleNames[style] ?? "Unknown"),
                ),
                onTap: () => showRatingStylePicker(context, settingsViewModel),
              ),
              _buildValueTile(
                context,
                icon: Icons.event,
                title: 'Date Format',
                value: ValueListenableBuilder<String>(
                  valueListenable: settingsViewModel.defaultDateFormatNotifier,
                  builder: (context, format, _) => _valueLabel(
                      context, _getFormattedDate(DateTime.now(), format)),
                ),
                onTap: () => showDateFormatPicker(context, settingsViewModel),
              ),
            ],
          ),

          // Notifications Section — local reminders, each configured on its own
          // schedule. A drill-in rather than inline rows: every type carries a
          // time and a set of days, which is more than a settings row can hold.
          // Above Spending: reminders are for everyone, spending is opt-in.
          _buildSettingsSection(
            context,
            header: 'Notifications',
            children: [
              _buildValueTile(
                context,
                icon: Icons.notifications,
                title: 'Reminders',
                value: Icon(Icons.chevron_right,
                    size: 20, color: colors.onSurfaceVariant),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: FullWidthPage.settings,
                    builder: (_) => const NotificationsPage()),
                ),
              ),
            ],
          ),

          // Spending Section — an extra for readers who want to know what their
          // books cost. Off by default; while it is, no screen mentions money.
          ValueListenableBuilder<bool>(
            valueListenable: settingsViewModel.spendingEnabledNotifier,
            builder: (context, enabled, _) => _buildSettingsSection(
              context,
              header: 'Spending',
              children: [
                SwitchListTile(
                  secondary: _leadingSlot(
                      context, const Icon(Icons.payments, size: 22)),
                  title: Text('Track Spending',
                      style: TextStyle(color: colors.onSurface)),
                  subtitle: Text(
                    'Record what each book cost',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  value: enabled,
                  activeThumbColor:
                      settingsViewModel.accentColorNotifier.value,
                  onChanged: settingsViewModel.setSpendingEnabled,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                if (enabled)
                  _buildValueTile(
                    context,
                    icon: Icons.currency_exchange,
                    title: 'Currency',
                    value: ValueListenableBuilder<String>(
                      valueListenable: settingsViewModel.currencyNotifier,
                      builder: (context, code, _) => _valueLabel(
                          context, currencyLabel(code)),
                    ),
                    onTap: () =>
                        showCurrencyPicker(context, settingsViewModel),
                  ),
              ],
            ),
          ),

          // Data Section — one row per purpose: backups (automatic and by
          // file) on their page, other apps on theirs, deleted books to
          // recover (with how many), then the two that replace the library.
          _buildSettingsSection(
            context,
            header: 'Data',
            children: [
              _buildValueTile(
                context,
                icon: Icons.backup,
                title: 'Backup & Restore',
                value: ValueListenableBuilder<AutoBackupStatus>(
                  valueListenable: AutoBackupService.instance.status,
                  builder: (context, status, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _valueLabel(
                        context,
                        switch (status) {
                          AutoBackupStatus(connected: false) => 'Off',
                          AutoBackupStatus(error: String()) =>
                            'Needs attention',
                          AutoBackupStatus(auto: false) => 'Manual only',
                          AutoBackupStatus(kind: BackupDestinationKind.drive) =>
                            'Google Drive',
                          _ => 'Folder',
                        },
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right,
                          size: 20, color: colors.onSurfaceVariant),
                    ],
                  ),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: FullWidthPage.settings,
                    builder: (_) => AutoBackupPage(
                      onRestored: () {
                        refreshBooks();
                        refreshSessions();
                      },
                      io: importExportService,
                    ),
                  ),
                ),
              ),
              // One row for every other app, either way: each is used once,
              // and a new one joins its page rather than lengthening the list.
              _buildValueTile(
                context,
                icon: Icons.swap_horiz,
                title: 'Import & Export',
                value: Icon(Icons.chevron_right,
                    size: 20, color: colors.onSurfaceVariant),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: FullWidthPage.settings,
                    builder: (_) => ImportExportPage(
                      service: importExportService,
                      onExportGoodreads: _handleGoodreadsExport,
                    ),
                  ),
                ),
              ),
              _buildValueTile(
                context,
                icon: Icons.auto_delete,
                title: 'Recently Deleted',
                value: DeletedCountBuilder(
                  builder: (context, count) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (count > 0) ...[
                        _valueLabel(context, '$count'),
                        const SizedBox(width: 4),
                      ],
                      Icon(Icons.chevron_right,
                          size: 20, color: colors.onSurfaceVariant),
                    ],
                  ),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    settings: FullWidthPage.settings,
                    builder: (_) => const RecentlyDeletedPage(),
                  ),
                ),
              ),
              _buildActionTile(
                context,
                icon: Icons.science,
                title: 'Load Demo Data',
                subtitle: 'Replace your library with a sample one',
                onTap: () => _confirmLoadDemo(context),
              ),
              _buildActionTile(
                context,
                icon: Icons.delete,
                title: 'Delete All Data',
                color: colors.error,
                onTap: () => _confirmDeleteData(context),
              ),
            ],
          ),

          // Privacy Section — the one thing that ever leaves the device on its
          // own: anonymous usage counts and crash reports.
          ValueListenableBuilder<bool>(
            valueListenable: AnalyticsService.instance.enabledNotifier,
            builder: (context, enabled, _) => _buildSettingsSection(
              context,
              header: 'Privacy',
              children: [
                SwitchListTile(
                  secondary: _leadingSlot(
                      context, const Icon(Icons.insights, size: 22)),
                  title: Text('Share Usage Statistics',
                      style: TextStyle(color: colors.onSurface)),
                  // The promise only; what exactly is sent is the Privacy
                  // Policy's job (About, below).
                  subtitle: Text(
                    'Anonymous — never titles or anything you type',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  value: enabled,
                  activeThumbColor:
                      settingsViewModel.accentColorNotifier.value,
                  onChanged: AnalyticsService.instance.setEnabled,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
              ],
            ),
          ),

          // Help & Feedback Section — how a user gets help or reaches us.
          // Email is the primary, no-account-needed channel for bugs and
          // feature requests; Discord is the community option.
          _buildSettingsSection(
            context,
            header: 'Help & Feedback',
            children: [
              _buildLinkTile(
                context,
                icon: const Icon(Icons.email, size: 22),
                title: 'Send Feedback',
                onTap: () => _launchUrl(
                    'mailto:readstatsdev@gmail.com?subject=ReadStats%20Feedback'),
              ),
              _buildLinkTile(
                context,
                icon: const FaIcon(FontAwesomeIcons.discord, size: 20),
                title: 'Join our Discord',
                onTap: () => _launchUrl('https://discord.gg/cA6CDkUY4x'),
              ),
              _buildActionTile(
                context,
                icon: Icons.play_circle,
                title: 'Replay Tutorial',
                onTap: () => _replayOnboarding(context),
              ),
            ],
          ),

          // About Section — project and legal references (support lives in
          // the card at the top; contact is Help & Feedback's).
          _buildSettingsSection(
            context,
            header: 'About',
            children: [
              _buildLinkTile(
                context,
                icon: const FaIcon(FontAwesomeIcons.github, size: 20),
                title: 'Source Code',
                onTap: () => _launchUrl('https://github.com/tyshoe/ReadStats'),
              ),
              _buildLinkTile(
                context,
                icon: const Icon(Icons.privacy_tip, size: 22),
                title: 'Privacy Policy',
                onTap: () => _launchUrl(
                    'https://github.com/tyshoe/ReadStats/blob/main/PRIVACY.md'),
              ),
            ],
          ),

          // Tools for working on the app. Debug builds only: a release build
          // never shows this section.
          if (kDebugMode)
            _buildSettingsSection(
              context,
              header: 'Developer',
              children: [
                _buildActionTile(
                  context,
                  icon: Icons.celebration,
                  title: 'Preview Celebration',
                  subtitle: 'Medals and goals, without earning them',
                  onTap: () => showCelebrationTester(context),
                ),
                _buildActionTile(
                  context,
                  icon: Icons.campaign,
                  title: 'Preview Note',
                  subtitle: 'The sheet any note opens with',
                  onTap: () => showNoteTester(context),
                ),
              ],
            ),

          // Quiet version footer, like most apps. The copy button is for bug
          // reports, so the exact build travels with them.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Where many look for what changed.
                TapArea(
                  child: Semantics(
                  button: true,
                  hint: "Opens What's New",
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => Navigator.push(context, WhatsNewPage.route()),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        'ReadStats · v${AppConfig.version} '
                        '(${AppConfig.buildNumber})',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 16),
                  color: colors.onSurfaceVariant,
                  tooltip: 'Copy version',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(
                      text: 'ReadStats ${AppConfig.version} '
                          '(${AppConfig.buildNumber})',
                    ));
                    AppSnackbar.show('Version copied');
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }

  /// The sections one under another, as on a phone; or in two columns
  /// between the support card and the version, which run across both.
  static List<Widget> _arrange(bool twoColumns, List<Widget> children) {
    if (!twoColumns) return children;
    return [
      children.first,
      Masonry(
        spacing: 0,
        runSpacing: 0,
        children: children.sublist(1, children.length - 1),
      ),
      children.last,
    ];
  }

  Future<void> _handleImportExport(
      BuildContext context,
      Future<ImportExportResult> Function() action, {
      // Report the result even after Settings has been left, for an import
      // the reader was free to walk away from.
      bool evenIfLeft = false,
      }) async {
    // Backup restores, CSV imports and the full wipe all move the numbers by
    // an amount the reader didn't just read — adopt the result rather than
    // celebrating it. Bracketed because a restore wipes before it inserts, and
    // a check landing in that gap would see an empty library.
    MilestoneService.beginBulkChange();
    final ImportExportResult result;
    try {
      result = await action();
    } finally {
      MilestoneService.endBulkChange();
    }
    if (evenIfLeft || context.mounted) {
      AppSnackbar.show(result.message, isError: !result.success);
      if (result.success) {
        refreshBooks();
        refreshSessions();
      }
    }
  }

  /// Exports a backup with its packing shown in the pinned pill. The pill
  /// comes down as the share sheet goes up: from there the file is the
  /// receiving app's to deal with.
  Future<void> _handleExport(BuildContext context) async {
    if (importBanner.value != null) {
      AppSnackbar.show('An import is already running.');
      return;
    }
    await _handleImportExport(context, () async {
      try {
        return await importExportService.exportBackup(onProgress: (value) {
          // Down as the share sheet goes up.
          importBanner.value = value.step == BackupStep.save
              ? null
              : ImportProgress(value.label, value.fraction);
        });
      } finally {
        importBanner.value = null;
      }
    }, evenIfLeft: true);
  }

  /// The library as a Goodreads CSV, handed to the share sheet. Quick and
  /// changes nothing, so it needs no progress pill or bulk-change bracket —
  /// but not mid-import, which would write half a library.
  Future<void> _handleGoodreadsExport() async {
    if (importBanner.value != null) {
      AppSnackbar.show('An import is already running.');
      return;
    }
    final result = await importExportService.exportGoodreadsCsv();
    AppSnackbar.show(result.message, isError: !result.success);
  }

  /// [_handleImportExport] for an import, with its progress on screen.
  ///
  /// Nothing shows until the import's first report: an import opens with the
  /// file picker, and there is nothing to wait for until a file is chosen.
  /// From then on its progress is a pill pinned over the app, which stays
  /// usable — Settings included, so it can be left. The snackbar says how it
  /// ended, wherever the reader is by then.
  ///
  /// [holdScreen] shows a dialog instead, for an import that empties the
  /// library before filling it and so leaves nothing to use meanwhile.
  Future<void> _handleImport(
    BuildContext context,
    Future<ImportExportResult> Function(ImportProgressCallback report)
        action, {
    bool holdScreen = false,
  }) async {
    if (importBanner.value != null) {
      AppSnackbar.show('An import is already running.');
      return;
    }
    final progress = ValueNotifier<ImportProgress?>(null);
    final navigator = Navigator.of(context, rootNavigator: true);
    var dialogUp = false;
    DateTime? pinnedAt;
    void report(ImportProgress value) {
      if (!holdScreen) {
        pinnedAt ??= DateTime.now();
        importBanner.value = value;
        return;
      }
      progress.value = value;
      if (dialogUp) return;
      dialogUp = true;
      navigator.push(DialogRoute<void>(
        context: navigator.context,
        barrierDismissible: false,
        builder: (_) => ImportProgressDialog(progress: progress),
      ));
    }

    await _handleImportExport(context, () async {
      try {
        return await action(report);
      } finally {
        if (dialogUp) navigator.pop();
        // A restore from a file already on the device is over in under a
        // second; keep the pill up long enough to be read, not glimpsed.
        final since = pinnedAt;
        if (since != null) {
          final shown = DateTime.now().difference(since);
          const least = Duration(milliseconds: 1200);
          if (shown < least) await Future<void>.delayed(least - shown);
        }
        importBanner.value = null;
      }
    }, evenIfLeft: true);
  }

  /// Same shape as [_confirmDeleteData] — loading the demo wipes first.
  void _confirmLoadDemo(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Load Demo Data?'),
        content: const Text(
          'This replaces every book, session, tag, goal, and planner entry '
          'with a sample library. Export a backup first to keep your own.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _handleExport(context);
            },
            child: const Text('Export Backup'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              timerService.stop();
              await _handleImport(
                  context,
                  (report) =>
                      importExportService.loadDemoData(onProgress: report),
                  holdScreen: true);
            },
            child: const Text('Load'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteData(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete All Data?'),
        content: const Text(
          'This permanently deletes every book, session, tag, and goal. '
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          // Exporting cancels the delete rather than chaining into it. The
          // export can fail or be dismissed at the share sheet, and chaining
          // would wipe data whose backup never actually saved — so the user
          // returns and confirms the delete explicitly.
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _handleExport(context);
            },
            child: const Text('Export Backup'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              // Stop any active reading timer — its state lives in
              // SharedPreferences, so it would otherwise survive the wipe.
              timerService.stop();
              await _handleImportExport(context, importExportService.deleteAllData);
            },
            child: Text(
              'Delete',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWhatsNew(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Card(
      margin: EdgeInsets.zero,
      child: _buildValueTile(
        context,
        icon: Icons.campaign,
        title: 'What’s New',
        value: ListenableBuilder(
          listenable: NewsService.instance,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (NewsService.instance.hasUnread) ...[
                const UnreadDot(),
                const SizedBox(width: 8),
              ],
              _valueLabel(context, AppConfig.version),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
        onTap: () => Navigator.push(context, WhatsNewPage.route()),
      ),
    ),
  );

  Widget _buildSettingsSection(
      BuildContext context, {
        required String header,
        required List<Widget> children,
      }) {
    // Header sits above the card (matching the Profile page's section titles)
    // rather than inside it, so Settings reads the same as the rest of the app.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  // Normalize every leading icon into an identical 24x24 centered slot so icons
  // of different sizes (Material vs brand) share one vertical line.
  Widget _leadingSlot(BuildContext context, Widget icon) {
    return SizedBox(
      width: 24,
      height: 24,
      child: Center(
        child: IconTheme.merge(
          data: IconThemeData(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          child: icon,
        ),
      ),
    );
  }

  // The right-aligned current-value text shared by every picker row.
  Widget _valueLabel(BuildContext context, String text) {
    return Text(text, style: Theme.of(context).textTheme.bodyMedium);
  }

  // Value row: a setting that holds a current value and opens a picker.
  // Reads as "icon · title ............ value ›".
  Widget _buildValueTile(
      BuildContext context, {
        required IconData icon,
        required String title,
        required Widget value,
        VoidCallback? onTap,
      }) {
    final colors = Theme.of(context).colorScheme;
    // With large text the value goes under the title instead of beside it;
    // an arrow alone stays at the end.
    final large = hasLargeText(context) && value is! Icon;
    return ListTile(
      leading: _leadingSlot(context, Icon(icon, size: 22)),
      title: Text(title, style: TextStyle(color: colors.onSurface)),
      subtitle: large
          ? Align(alignment: Alignment.centerLeft, child: value)
          : null,
      trailing: large ? null : value,
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  // Action row: performs something immediately (export, delete, replay). No
  // trailing chevron — it's a button, not a drill-in.
  Widget _buildActionTile(
      BuildContext context, {
        required IconData icon,
        required String title,
        String? subtitle,
        VoidCallback? onTap,
        Color? color,
      }) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: _leadingSlot(
        context,
        Icon(icon, size: 22, color: color ?? colors.onSurfaceVariant),
      ),
      title: Text(title, style: TextStyle(color: color ?? colors.onSurface)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: TextStyle(color: colors.onSurfaceVariant)),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  // External link row: opens a URL off-app, signalled with open_in_new.
  Widget _buildLinkTile(
      BuildContext context, {
        required Widget icon,
        required String title,
        VoidCallback? onTap,
      }) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: _leadingSlot(context, icon),
      title: Text(title, style: TextStyle(color: colors.onSurface)),
      trailing: Icon(Icons.open_in_new, size: 16, color: colors.onSurfaceVariant),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    );
  }

  void _replayOnboarding(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (ctx) => OnboardingPage(
          onDone: () => Navigator.of(ctx).pop(),
          importExportService: importExportService,
          // Skip the first-run CSV import step; this is just a tour replay.
          hasBooks: true,
        ),
      ),
    );
  }

  Future<void> _launchUrl(
    String url, {
    LaunchMode mode = LaunchMode.platformDefault,
  }) async {
    final Uri uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: mode)) {
      throw Exception('Could not launch $url');
    }
  }

  String _getFormattedDate(DateTime date, String format) {
    try {
      return DateFormat(format).format(date);
    } catch (e) {
      return DateFormat('yyyy-MM-dd').format(date);
    }
  }

  String _getThemeModeString(ThemeMode themeMode) {
    switch (themeMode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System';
    }
  }

  static Map<int, String> ratingStyleNames = {
    0: "Stars",
    1: "Numbers",
  };
}