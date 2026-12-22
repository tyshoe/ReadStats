import 'package:flutter/material.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/ui/pages/book/open_book.dart';
import 'package:read_stats/ui/pages/library/library_health_page.dart';
import 'package:read_stats/ui/pages/planner/planner_page.dart';
import 'package:read_stats/ui/pages/profile/achievements_page.dart';
import 'package:read_stats/ui/pages/profile/top_books_page.dart';
import 'package:read_stats/ui/pages/settings/auto_backup_page.dart';
import 'package:read_stats/ui/pages/settings/notifications_page.dart';
import 'package:read_stats/ui/pages/settings/recently_deleted_page.dart';
import 'package:read_stats/ui/pages/statistics/monthly_recap_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/nav_tabs.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

/// A place in the app a note can lead to: one of the tabs, or a page opened
/// over the note, so back returns to it.
class NoteDestination {
  /// After "Go to": "Open Library" is a website.
  final String name;
  final int? tab;
  final Widget Function(NoteHost host)? page;

  const NoteDestination.tab(this.name, int this.tab) : page = null;
  const NoteDestination.page(this.name, Widget Function(NoteHost) this.page)
    : tab = null;

  void open(BuildContext context) {
    if (tab case final tab?) {
      navTabRequest.value = tab;
      return;
    }
    final host = NoteHost.of(context);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        settings: FullWidthPage.settings,
        builder: (_) => page!(host),
      ),
    );
  }
}

/// The names an item's "open" in `news/news.json` can use.
/// `tool/publish_news.dart` reads them from this file to check a note.
///
/// A name stays for as long as there is somewhere for it to lead, even if the
/// page behind it is another; take one out and notes that used it go without
/// their button.
final Map<String, NoteDestination> noteDestinations = {
  'library': const NoteDestination.tab('Library', 0),
  'sessions': const NoteDestination.tab('Sessions', 1),
  'statistics': const NoteDestination.tab('Stats', 2),
  'profile': const NoteDestination.tab('Profile', 3),
  'achievements': NoteDestination.page(
    'Achievements',
    (host) => AchievementsPage(
      books: host.books,
      sessions: host.sessions,
      accent: host.settingsViewModel.accentColorNotifier.value,
    ),
  ),
  'backup': NoteDestination.page(
    'Backup & Restore',
    (host) => AutoBackupPage(
      onRestored: host.onRestored,
      io: host.importExportService,
    ),
  ),
  'library_health': NoteDestination.page(
    'Library health',
    (host) => LibraryHealthPage(settingsViewModel: host.settingsViewModel),
  ),
  'monthly_recap': NoteDestination.page(
    'Monthly recap',
    (host) => Builder(
      builder: (context) => MonthlyRecapPage(
        books: host.books,
        sessions: host.sessions,
        onBookTap: (id) => openBookById(
          context,
          id,
          settingsViewModel: host.settingsViewModel,
        ),
      ),
    ),
  ),
  'planner': NoteDestination.page('Planner', (_) => const PlannerPage()),
  'recently_deleted': NoteDestination.page(
    'Recently Deleted',
    (_) => const RecentlyDeletedPage(),
  ),
  'reminders': NoteDestination.page(
    'Reminders',
    (_) => const NotificationsPage(),
  ),
  'top_books': NoteDestination.page(
    'Top books',
    (host) => TopBooksPage(
      books: host.books,
      settingsViewModel: host.settingsViewModel,
      initialKey: TopBooksStore.allTime,
    ),
  ),
};

/// What those pages need, held above every route so a note can open them from
/// wherever it was itself opened.
class NoteHost extends InheritedWidget {
  final List<Map<String, dynamic>> books;
  final List<Map<String, dynamic>> sessions;
  final SettingsViewModel settingsViewModel;
  final ImportExportService importExportService;
  final VoidCallback onRestored;

  const NoteHost({
    super.key,
    required this.books,
    required this.sessions,
    required this.settingsViewModel,
    required this.importExportService,
    required this.onRestored,
    required super.child,
  });

  static NoteHost of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<NoteHost>()!;

  /// Only read as a page is opened, never listened to.
  @override
  bool updateShouldNotify(NoteHost oldWidget) => false;
}
