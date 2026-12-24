import 'package:flutter/material.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/ui/pages/settings/widgets/import_sheet.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// Moving books between ReadStats and other reading apps: the apps a
/// library can come in from, and the files it can go out as. A new app is
/// one more [_App] in a list, not another row in Settings.
///
/// Every app keeps different details; the note at the top says not
/// everything comes across, and points to Backup & Restore for a complete
/// copy.
class ImportExportPage extends StatefulWidget {
  final ImportExportService service;

  /// Settings' Goodreads export: the CSV to the share sheet.
  final VoidCallback onExportGoodreads;

  const ImportExportPage({
    super.key,
    required this.service,
    required this.onExportGoodreads,
  });

  @override
  State<ImportExportPage> createState() => _ImportExportPageState();
}

/// One app, one way: its logo and the file it uses.
class _App {
  final String logo;
  final String name;
  final String file;
  final VoidCallback onTap;

  const _App({
    required this.logo,
    required this.name,
    required this.file,
    required this.onTap,
  });
}

class _ImportExportPageState extends State<ImportExportPage> {
  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('import_export');
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final service = widget.service;

    final imports = [
      _App(
        logo: 'assets/icon/goodreads.png',
        name: 'Goodreads',
        file: 'Use its library export (.csv)',
        onTap: () => showImportSheet(
          context,
          io: service,
          source: ImportSource.goodreads,
        ),
      ),
      _App(
        logo: 'assets/icon/bookmory.png',
        name: 'Bookmory',
        file: 'Use its Database export (.db) or a backup',
        onTap: () => showImportSheet(
          context,
          io: service,
          source: ImportSource.bookmory,
        ),
      ),
    ];
    final exports = [
      _App(
        logo: 'assets/icon/goodreads.png',
        // Open Library's only import is Goodreads' CSV, so this one file
        // is for both; Goodreads is the name people look for.
        name: 'Goodreads',
        file: 'A library export (.csv). Open Library can import it too',
        onTap: widget.onExportGoodreads,
      ),
    ];

    return Scaffold(
      appBar: GutteredAppBar(
        child: AppBar(
        title: const Text('Import & Export'),
        backgroundColor: colors.surfaceContainer,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      ),
      body: PageFrame(
        child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _note(context),
          _section(context, 'Import', imports),
          _section(context, 'Export', exports),
        ],
        ),
      ),
    );
  }

  /// What moving between apps can and can't do, before any is picked.
  Widget _note(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info, color: colors.onSurfaceVariant),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Every app keeps different details',
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'ReadStats moves everything it can, but some things, '
                      'like reading sessions, stay behind. For a complete '
                      'copy of your library, use Backup & Restore.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A header above a card of apps, like Settings' sections.
  Widget _section(BuildContext context, String header, List<_App> apps) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final app in apps)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    // The apps' own icons, as onboarding shows them.
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        app.logo,
                        excludeFromSemantics: true,
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                      ),
                    ),
                    title: Text(app.name),
                    subtitle: Text(
                      app.file,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    trailing: Icon(
                      Icons.chevron_right,
                      color: colors.onSurfaceVariant,
                    ),
                    onTap: app.onTap,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
