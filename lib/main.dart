import 'package:flutter/material.dart';
import 'package:read_stats/app.dart';
import 'package:read_stats/app_config.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/library_snapshot_service.dart';
import 'package:read_stats/data/services/live_activity_service.dart';
import 'package:read_stats/data/services/news_service.dart';
import 'package:read_stats/data/services/notification_prefs_store.dart';
import 'package:read_stats/data/services/notification_service.dart';
import 'package:read_stats/data/services/rating_service.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/data/services/screen_orientation_service.dart';
import 'package:read_stats/data/services/top_books_store.dart';
import 'package:read_stats/ui/settings_view_model.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ScreenOrientationService.instance.init();
  await AppConfig.init();
  // First, so crashes during the rest of startup are reported too.
  await AnalyticsService.instance.init();
  LibrarySnapshotService.instance.init();
  await RatingService.instance.registerAppStart();

  // Before the database opens: a restore the app closed during is put back
  // as it was, rather than left half done.
  await ImportExportService.recoverInterruptedRestore();
  final dbHelper = DatabaseHelper();
  await dbHelper.database;

  final bookRepository = BookRepository(dbHelper);
  final sessionRepository = SessionRepository(dbHelper);
  final tagRepository = TagRepository(dbHelper);
  final goalRepository = GoalRepository(dbHelper);

  final importExportService = ImportExportService(
    bookRepository: bookRepository,
    sessionRepository: sessionRepository,
    tagRepository: tagRepository,
    goalRepository: goalRepository,
  );

  final themeMode = await SettingsViewModel.loadSavedThemeMode();
  final hasSeenOnboarding = await SettingsViewModel.getHasSeenOnboarding();
  SettingsViewModel.setHasSeenOnboarding();

  // The one session timer; every screen that shows or drives it gets this.
  final timerService = ReadingTimerService.instance;
  await timerService.restore();
  // The session on the Lock Screen and in the Dynamic Island (iOS only).
  LiveActivityService.instance.attach(timerService);

  // Reminders are re-registered on every launch. Alarms don't survive an app
  // update, a force stop, or a timezone change, and none of those tell the app
  // to fix things up — rescheduling at launch covers all of them.
  await NotificationPrefsStore.instance.load();
  // Which monthly recap has already been read, for the mark on Profile.
  await RecapStore.instance.load();
  // The reader's ranked top books, for Profile.
  await TopBooksStore.instance.load();
  // The notes to readers already on the device; new ones are fetched later.
  await NewsService.instance.load(existingReader: hasSeenOnboarding);
  NotificationService.instance.configure(goalRepository: goalRepository);
  await NotificationService.instance.init();
  // Arms the reminders that need no data. The ones that quote live numbers
  // follow once the first books/sessions load reaches updateData below.
  await NotificationService.instance.rescheduleAll();

  runApp(
    ReadStatsApp(
      themeMode: themeMode,
      bookRepository: bookRepository,
      sessionRepository: sessionRepository,
      tagRepository: tagRepository,
      goalRepository: goalRepository,
      importExportService: importExportService,
      hasSeenOnboarding: hasSeenOnboarding,
      timerService: timerService,
    ),
  );
}
