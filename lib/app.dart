import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/auto_backup_service.dart';
import 'package:read_stats/data/services/cover_service.dart';
import 'package:read_stats/data/services/goal_achievement_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/library_snapshot_service.dart';
import 'package:read_stats/data/services/live_activity_service.dart';
import 'package:read_stats/data/services/milestone_service.dart';
import 'package:read_stats/data/services/news_service.dart';
import 'package:read_stats/data/services/notification_service.dart';
import 'package:read_stats/data/services/published_year_service.dart';
import 'package:read_stats/data/services/rating_service.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/domain/seasons.dart';
import 'package:read_stats/domain/year_wrapped.dart';
import 'package:read_stats/ui/navigation_menu.dart';
import 'package:read_stats/ui/pages/book/open_book.dart';
import 'package:read_stats/ui/pages/news/note_destinations.dart';
import 'package:read_stats/ui/pages/news/note_page.dart';
import 'package:read_stats/ui/pages/news/whats_new_page.dart';
import 'package:read_stats/ui/pages/news/widgets/note_sheet.dart';
import 'package:read_stats/ui/pages/onboarding/onboarding_page.dart';
import 'package:read_stats/ui/pages/profile/milestone_celebration_page.dart';
import 'package:read_stats/ui/pages/profile/profile_page.dart';
import 'package:read_stats/ui/pages/profile/widgets/recap_ready_sheet.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/post_session_page.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_bar.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_routes.dart';
import 'package:read_stats/ui/pages/settings/auto_backup_page.dart';
import 'package:read_stats/ui/pages/settings/widgets/backup_result.dart';
import 'package:read_stats/ui/pages/statistics/monthly_recap_page.dart';
import 'package:read_stats/ui/pages/statistics/statistics_page.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:read_stats/ui/widgets/app_snackbar.dart';
import 'package:read_stats/ui/widgets/import_progress_dialog.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/top_notice.dart';

/// The root widget: loads the books and sessions every tab shares, keeps them
/// fresh, and hands them to the tab shell (or onboarding on first run).
class ReadStatsApp extends StatefulWidget {
  final ThemeMode themeMode;
  final BookRepository bookRepository;
  final SessionRepository sessionRepository;
  final TagRepository tagRepository;
  final GoalRepository goalRepository;
  final ImportExportService importExportService;
  final bool hasSeenOnboarding;
  final ReadingTimerService timerService;

  const ReadStatsApp({
    super.key,
    required this.themeMode,
    required this.bookRepository,
    required this.sessionRepository,
    required this.tagRepository,
    required this.goalRepository,
    required this.importExportService,
    required this.hasSeenOnboarding,
    required this.timerService,
  });

  @override
  State<ReadStatsApp> createState() => _ReadStatsAppState();
}

/// Tracks how deep the navigation stack is so a queued milestone celebration
/// can wait for the reader to close whatever sits above the tab shell.
///
/// Counts pushes and pops itself rather than asking [NavigatorState.canPop],
/// which is ambiguous while a pop is still animating — the route being
/// dismissed can still be counted, and the celebration would stall until the
/// next unrelated navigation.
class _StackUnwindObserver extends NavigatorObserver {
  _StackUnwindObserver(this.onSettled);

  final VoidCallback onSettled;

  /// Routes on the stack, including the tab shell itself — so one, not zero,
  /// is what "nothing on top" looks like. Dialogs and modal sheets go through
  /// the same navigator and count here too.
  int _depth = 0;

  bool get isSettled => _depth <= 1;

  void _onStackShrank() {
    // After the frame, so the celebration is never pushed from inside another
    // route's own pop handling.
    if (isSettled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onSettled());
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _depth++;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _depth--;
    _onStackShrank();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _depth--;
    _onStackShrank();
  }
}

class _ReadStatsAppState extends State<ReadStatsApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final _StackUnwindObserver _stackObserver = _StackUnwindObserver(() {
    _flushMilestones();
    _askForReminders();
  });
  final _liveTimerObserver = LiveTimerRouteObserver();
  late SettingsViewModel _settingsViewModel;
  bool _isReady = false;
  late bool _hasSeenOnboarding;
  List<Map<String, dynamic>> _books = [];
  List<Map<String, dynamic>> _sessions = [];

  @override
  void initState() {
    super.initState();
    _hasSeenOnboarding = widget.hasSeenOnboarding;
    // Not in the sitting the reader sets the app up in: the first recap waits
    // for their next visit.
    _recapCheckDue = widget.hasSeenOnboarding;
    _lifecycle = AppLifecycleListener(onRestart: _onReturn);
    _initializeSettingsViewModel();
    _loadBooks();
    _loadSessions();
    // The daily automatic backup, when set up.
    AutoBackupService.instance.start(widget.importExportService);
    // A backup that ends away from Backup & Restore — the daily one, or one
    // the reader left running — says so at the top of the app.
    AutoBackupService.instance.outcome.addListener(_onBackupOutcome);
    CelebrationHold.held.addListener(_onCelebrationHold);
    // Covers cropped before the editor saved JPEGs are PNGs of several MB;
    // re-saved in the background, once each.
    unawaited(CoverService.compactStored());
    // Books deleted more than 30 days ago go for good.
    unawaited(widget.bookRepository.purgeDeletedBooks());
    // Notes posted since. One that lands before this visit's look for something
    // to announce is shown in it; any later and it waits for the next.
    unawaited(NewsService.instance.refresh());
    // Safety net: reload whenever anything writes to the books/sessions tables,
    // so a screen that saves without calling refreshBooks/refreshSessions still
    // can't leave the app showing stale data. The explicit refresh callbacks
    // stay — they're awaited where a caller needs the fresh list immediately.
    DatabaseHelper.booksChanged.addListener(_scheduleBooksReload);
    DatabaseHelper.sessionsChanged.addListener(_scheduleSessionsReload);
    // A tapped recap notification should land on the recap itself. The tap may
    // already have happened — a cold start records it before this widget
    // exists — so the pending value is checked as well as listened to.
    NotificationService.instance.tappedPayload.addListener(
      _handleNotificationTap,
    );
    // Finish tapped on the Lock Screen's Live Activity opens the save page;
    // like a notification tap, it may have launched the app.
    LiveActivityService.instance.finishRequested.addListener(
      _handleFinishRequest,
    );
    // Warm the Profile goals and Statistics caches at launch so they are ready
    // before those tabs are ever opened, instead of popping in after
    // navigation.
    ProfilePage.preloadGoals(widget.goalRepository);
    SettingsViewModel.getStatsYearFilter().then((year) {
      StatisticsPage.preload(
        bookRepo: widget.bookRepository,
        sessionRepo: widget.sessionRepository,
        year: year,
      );
    });
  }

  Future<void> _initializeSettingsViewModel() async {
    final accentColor = await SettingsViewModel.getAccentColor();
    final defaultBookType = await SettingsViewModel.getDefaultBookType();
    final defaultRatingStyle = await SettingsViewModel.getDefaultRatingStyle();
    final bookView = await SettingsViewModel.getLibraryBookView();
    final navStyle = await SettingsViewModel.getNavStyle();
    final defaultTab = await SettingsViewModel.getDefaultTab();
    final defaultDateFormat = await SettingsViewModel.getDefaultDateFormat();
    final selectedFont = await SettingsViewModel.getSelectedFont();
    final shelfSorts = await SettingsViewModel.getLibraryShelfSorts();
    final bookTypes = await SettingsViewModel.getLibraryBookTypes();
    final isFavorite = await SettingsViewModel.getLibraryIsFavorite();
    final finishedYears = await SettingsViewModel.getLibraryFinishedYears();
    final tagFilterMode = await SettingsViewModel.getLibraryTagFilterMode();
    final isReviewed = await SettingsViewModel.getLibraryReviewed();
    final groupSeries = await SettingsViewModel.getLibraryGroupSeries();
    final seriesOnly = await SettingsViewModel.getLibrarySeriesOnly();
    final coverFilter = await SettingsViewModel.getLibraryCoverFilter();
    final openLibraryFilter =
        await SettingsViewModel.getLibraryOpenLibraryFilter();
    final (ratingFilter, pagesFilter, listeningFilter) =
        await SettingsViewModel.getLibraryMeasureFilters();
    final pinnedBookIds = await SettingsViewModel.getPinnedBookIds();
    final shelfId = await SettingsViewModel.getLibraryShelfFilter();
    final statsYearFilter = await SettingsViewModel.getStatsYearFilter();
    final statsChartStyle = await SettingsViewModel.getStatsChartStyle();

    if (kDebugMode) {
      final preferencesDebugMessage =
          '''
      ═══════════════════════════════════════════
       LOADING USER PREFERENCES
      ───────────────────────────────────────────
      • Accent Color: ${accentColor.toARGB32().toRadixString(16)}
      • Default Book Type: $defaultBookType
      • Default Rating Style: $defaultRatingStyle
      • Default Tab: $defaultTab
      • Date Format: "$defaultDateFormat"
      • Selected Font: "$selectedFont"
      • Nav Style: "$navStyle"
      • Book View: "$bookView"
      
       LIBRARY FILTER SETTINGS
      ───────────────────────────────────────────
      • Shelf sorts: ${shelfSorts.isEmpty ? 'Defaults' : shelfSorts}
      • Favorite Filter: ${isFavorite ? 'ON' : 'OFF'}
      • Book Types: ${bookTypes.isEmpty ? 'All' : bookTypes.join(', ')}
      • Finished Years: ${finishedYears.isEmpty ? 'All' : finishedYears.join(', ')}
      • Tag filter mode: $tagFilterMode
      • Reviewed Filter: ${isReviewed ? 'ON' : 'OFF'}
      ═══════════════════════════════════════════
      ''';
      debugPrint(preferencesDebugMessage);
    }

    setState(() {
      _settingsViewModel = SettingsViewModel(
        themeMode: widget.themeMode,
        accentColor: accentColor,
        defaultBookType: defaultBookType,
        defaultRatingStyle: defaultRatingStyle,
        bookView: bookView,
        navStyle: navStyle,
        defaultTab: defaultTab,
        defaultDateFormat: defaultDateFormat,
        selectedFont: selectedFont,
        bookTypes: bookTypes,
        isFavorite: isFavorite,
        finishedYears: finishedYears,
        tagFilterMode: tagFilterMode,
        isReviewed: isReviewed,
        pinnedBookIds: pinnedBookIds,
        shelfId: shelfId,
        statsYearFilter: statsYearFilter,
        statsChartStyle: statsChartStyle,
        groupSeries: groupSeries,
        seriesOnly: seriesOnly,
        coverFilter: coverFilter,
        openLibraryFilter: openLibraryFilter,
        shelfSorts: shelfSorts,
        ratingFilter: ratingFilter,
        pagesFilter: pagesFilter,
        listeningFilter: listeningFilter,
      );
      _isReady = true;
    });
    // After the frame that _isReady unblocks, so the system dialog lands over
    // the app rather than over the blank scaffold shown while settings load.
    WidgetsBinding.instance.addPostFrameCallback((_) => _afterMilestones());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    DatabaseHelper.booksChanged.removeListener(_scheduleBooksReload);
    DatabaseHelper.sessionsChanged.removeListener(_scheduleSessionsReload);
    NotificationService.instance.tappedPayload.removeListener(
      _handleNotificationTap,
    );
    LiveActivityService.instance.finishRequested.removeListener(
      _handleFinishRequest,
    );
    AutoBackupService.instance.outcome.removeListener(_onBackupOutcome);
    CelebrationHold.held.removeListener(_onCelebrationHold);
    super.dispose();
  }

  /// On Backup & Restore the result shows on the page itself.
  void _onBackupOutcome() {
    final outcome = AutoBackupService.instance.outcome.value;
    if (outcome == null || AutoBackupPage.isOpen) return;
    showTopNotice(backupOutcomeNotice(outcome));
  }

  /// Open the save page for the session whose Finish was tapped on the Live
  /// Activity, as Finish on the Sessions timer does. Waits, like a
  /// notification tap, until the books are in; every load calls back here.
  Future<void> _handleFinishRequest() async {
    final request = LiveActivityService.instance.finishRequested;
    if (!request.value) return;
    if (!_booksLoaded || !_hasSeenOnboarding) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;

    // Cleared first, so a rebuild or a second load can't push a second copy.
    request.value = false;
    _recapCheckDue = false;
    final timer = widget.timerService;
    final book = _books.where((b) => b['id'] == timer.bookId).firstOrNull;
    if (book == null || timer.state == TimerState.idle) return;

    final result = await navigator.push<Map<String, dynamic>?>(
      MaterialPageRoute(
        settings: LiveTimer.timerRouteSettings,
        builder: (_) => PostSessionPage(
          book: book,
          timerService: timer,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
          settingsViewModel: _settingsViewModel,
          onSaved: () {
            _refreshSessions();
            _refreshBooks();
          },
        ),
      ),
    );
    if (result != null && mounted && navigator.mounted) {
      await afterFinishingBook(
        context: navigator.context,
        book: result,
        bookRepository: widget.bookRepository,
        settingsViewModel: _settingsViewModel,
      );
    }
  }

  /// The docked live timer bar was tapped: open the full timer.
  void _openLiveTimer() {
    final navigator = _navigatorKey.currentState;
    final timer = widget.timerService;
    final book = _books.where((b) => b['id'] == timer.bookId).firstOrNull;
    if (navigator == null || book == null) return;
    openLiveTimer(
      navigator: navigator,
      book: book,
      timerService: timer,
      settingsViewModel: _settingsViewModel,
      bookRepository: widget.bookRepository,
      onSessionSaved: () {
        _refreshSessions();
        _refreshBooks();
      },
    );
  }

  /// Open the month a tapped recap notification was announcing.
  ///
  /// Does nothing until both lists are in: the recap is computed from them, and
  /// opening early would show an empty month and then leave it empty. The tap
  /// is left pending instead, and every load calls back here.
  void _handleNotificationTap() {
    final payload = NotificationService.instance.tappedPayload.value;
    if (payload != NotificationService.monthlyRecapPayload &&
        payload != NotificationService.yearlyWrappedPayload) {
      return;
    }
    if (!_booksLoaded || !_sessionsLoaded || !_hasSeenOnboarding) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;

    // Cleared first, so a rebuild or a second load can't push a second copy.
    NotificationService.instance.tappedPayload.value = null;
    _recapCheckDue = false;
    if (payload == NotificationService.yearlyWrappedPayload) {
      navigator.push(
        WrappedPage.route(
          books: _books,
          sessions: _sessions,
          year: YearWrapped.featuredYear(),
        ),
      );
      return;
    }
    final month = MonthlyRecap.previousMonthOf(DateTime.now());
    navigator.push(
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (_) => MonthlyRecapPage(
          books: _books,
          sessions: _sessions,
          initialMonth: month,
        ),
      ),
    );
  }

  late final AppLifecycleListener _lifecycle;

  /// Set when the app is opened or brought back, until that visit has been
  /// checked for a recap to announce. One look per visit: the sheet belongs to
  /// opening the app, not to wherever the reader is five minutes in.
  bool _recapCheckDue = false;

  /// The system's notification request may be up; the recap waits for it.
  bool _askingPermission = false;

  /// Set by the reader's first session, or by opening the app with some
  /// logged, until notifications have been asked for. The reminder that ships
  /// switched on is about a reading streak, so before that there is nothing
  /// to say yes to.
  bool _permissionDue = false;

  /// Asks for notifications when that is due and nothing else is up: a medal
  /// for the same first session goes first.
  Future<void> _askForReminders() async {
    if (!mounted || !_permissionDue || !_isReady || !_hasSeenOnboarding) return;
    if (_checkingMilestones || _pendingCelebrations.isNotEmpty) return;
    if (_celebrating || CelebrationHold.held.value > 0) return;
    if (!_stackObserver.isSettled) return;

    _permissionDue = false;
    _askingPermission = true;
    try {
      await NotificationService.instance.ensurePermissionRequested();
    } finally {
      _askingPermission = false;
      _announceRecap();
      _askForStoreRating();
    }
  }

  /// Something that goes before the store's rating prompt is up or coming.
  bool get _ratingMustWait =>
      _checkingMilestones ||
      _pendingCelebrations.isNotEmpty ||
      _celebrating ||
      _askingPermission ||
      CelebrationHold.held.value > 0;

  /// After a finished book, the store's own rating prompt: last, once the
  /// book is rated, the next in its series offered and any medals seen.
  /// Called again as each thing it waits on ends.
  Future<void> _askForStoreRating() async {
    if (!RatingService.instance.isDue || _ratingMustWait) return;
    // A beat for the last sheet to slide away, and for what was saved in it
    // to be checked for medals.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted || !RatingService.instance.isDue || _ratingMustWait) return;
    await RatingService.instance.maybePromptAfterFinish(
      finishedBookCount: _books
          .where((b) => b['shelf_id'] == Shelf.finished)
          .length,
    );
  }

  /// With no medal left to show, what waited for them: the notification
  /// request, then a recap to announce and the store's rating prompt, which
  /// wait for the answer.
  void _afterMilestones() {
    _askForReminders();
    _announceRecap();
    _askForStoreRating();
  }

  /// A celebration is up; the recap waits for it to close.
  bool _celebrating = false;

  void _onReturn() {
    if (!_hasSeenOnboarding) return;
    _recapCheckDue = true;
    // A beat later, so a notification tap that brought the app back, which
    // arrives just after it, has been handled first.
    Future.delayed(const Duration(milliseconds: 600), () async {
      // What this visit announces is settled before looking for more.
      await _announceRecap();
      await NewsService.instance.refresh();
    });
  }

  /// Offer a recap the reader hasn't opened, once, as the app opens; with
  /// none, a note they haven't been shown. One sheet a visit, and what an
  /// update changed goes first: it is why the app looks different today.
  ///
  /// Called again as each thing it waits on comes in: both lists, the
  /// milestone check, the notification request, a celebration closing.
  Future<void> _announceRecap() async {
    if (!mounted || !_recapCheckDue) return;
    if (!_isReady || !_hasSeenOnboarding) return;
    if (!_booksLoaded || !_sessionsLoaded) return;
    if (_checkingMilestones || _pendingCelebrations.isNotEmpty) return;
    if (_celebrating || _askingPermission) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;

    _recapCheckDue = false;
    // Here for something else: a session running, a notification tapped, or a
    // page left open last time. The next visit looks again.
    if (NotificationService.instance.tappedPayload.value != null ||
        widget.timerService.state != TimerState.idle ||
        !_stackObserver.isSettled) {
      return;
    }
    final note = NewsService.instance.toAnnounce;
    if (note != null && note.kind == NoteKind.update) {
      await _announceNote(navigator, note);
      return;
    }
    final ready = RecapReady.next(
      books: _books,
      sessions: _sessions,
      now: DateTime.now(),
    );
    if (ready == null) {
      if (note != null) await _announceNote(navigator, note);
      return;
    }
    final open = await showRecapReadySheet(navigator.context, ready);
    if (!open || !mounted || !navigator.mounted) return;

    final year = ready.year;
    navigator.push(
      year != null
          ? WrappedPage.route(books: _books, sessions: _sessions, year: year)
          : MaterialPageRoute<void>(
              settings: FullWidthPage.settings,
              builder: (_) => MonthlyRecapPage(
                books: _books,
                sessions: _sessions,
                initialMonth: ready.month,
                onBookTap: (id) => openBookById(
                  navigator.context,
                  id,
                  settingsViewModel: _settingsViewModel,
                ),
              ),
            ),
    );
  }

  /// Shows a note's sheet, then its page if they ask for it.
  Future<void> _announceNote(NavigatorState navigator, AppNote note) async {
    unawaited(NewsService.instance.markAnnounced(note));
    final open = await showNoteSheet(navigator.context, note);
    AnalyticsService.instance.noteAnnounced(note.id, opened: open);
    if (!open || !navigator.mounted) return;
    // The latest update is on What's New, with the ones before it.
    navigator.push(
      note.id == NewsService.instance.latestUpdate?.id
          ? WhatsNewPage.route()
          : NotePage.route(note),
    );
  }

  bool _booksReloadQueued = false;
  bool _sessionsReloadQueued = false;

  // Milestones are checked against both lists at once, so neither can be
  // consulted until both have loaded. Checking early would seed the snapshot
  // from half the data on a first run and then celebrate the rest of it.
  bool _booksLoaded = false;
  bool _sessionsLoaded = false;
  bool _checkingMilestones = false;
  bool _milestoneRecheckQueued = false;
  List<Celebration> _pendingCelebrations = const [];

  /// Diff the new stats against the stored snapshot. Runs after every reload,
  /// so anything that earns a badge — a session, a finished book, an edit that
  /// changes the numbers — is caught without each screen having to remember.
  Future<void> _checkMilestones() async {
    if (!_booksLoaded || !_sessionsLoaded) return;
    // Nothing is earned during onboarding — only imported, and a restore
    // lands books and sessions separately, so a check between them would
    // celebrate the whole library. The first check after it (onDone reloads
    // the books) adopts whatever was brought in.
    if (!_hasSeenOnboarding) return;
    // Books and sessions land separately, so a check often starts while the
    // other list is still arriving. Queue rather than drop, or the stats the
    // in-flight check snapshotted would be the last word until something else
    // happened to touch the database.
    if (_checkingMilestones) {
      _milestoneRecheckQueued = true;
      return;
    }

    _checkingMilestones = true;
    try {
      do {
        _milestoneRecheckQueued = false;
        final stats = ReadingStats.from(books: _books, sessions: _sessions);
        final unlocks = await MilestoneService.check(stats);
        // Goals ride the same check: whatever earns a badge can meet a goal.
        // Kept apart from it, though: the badge snapshot is already written
        // by now, so a goal-check failure must not throw away the medals.
        List<GoalAchievement> goalsMet;
        try {
          goalsMet = await GoalAchievementService.check(widget.goalRepository);
        } catch (e) {
          debugPrint('Goal achievement check failed: $e');
          goalsMet = const [];
        }
        // Seasonal medals ride it too, and are kept apart for the same
        // reason.
        final season = Season.of(DateTime.now());
        final inSeason = seasonStats(season, _books, _sessions);
        List<MilestoneUnlock> seasonal;
        try {
          seasonal = await MilestoneService.checkSeason(season, inSeason);
        } catch (e) {
          debugPrint('Seasonal milestone check failed: $e');
          seasonal = const [];
        }
        // The celebration page ranks them itself, the rarest shown large.
        _pendingCelebrations = [
          ..._pendingCelebrations,
          for (final a in goalsMet) Celebration.goal(a),
          for (final u in seasonal)
            Celebration.seasonBadge(u, inSeason, season),
          for (final u in unlocks) Celebration.badge(u, stats),
        ];
      } while (_milestoneRecheckQueued);
      _flushMilestones();
    } finally {
      _checkingMilestones = false;
      _afterMilestones();
    }
  }

  /// Keep the reminders that quote live numbers in step with the library.
  ///
  /// Same gate as the milestone check: both lists have to be in before the
  /// reminders are worth recomputing, or a half-loaded snapshot would schedule
  /// a streak warning against no sessions at all.
  void _syncNotificationData() {
    if (!_booksLoaded || !_sessionsLoaded) return;
    NotificationService.instance.updateData(books: _books, sessions: _sessions);
  }

  /// Show queued celebrations, but only once the reader is back at the tab
  /// shell — a full-screen celebration dropped on a page could bury a form
  /// mid-save — and never during a [CelebrationHold]. When a hold ends,
  /// [anywhere] shows them where the reader is: the flow it held just ended.
  void _flushMilestones({bool anywhere = false}) {
    if (_pendingCelebrations.isEmpty) return;
    final navigator = _navigatorKey.currentState;
    if (navigator == null || CelebrationHold.held.value > 0) return;
    if (!anywhere && !_stackObserver.isSettled) return;

    final celebrations = _pendingCelebrations;
    _pendingCelebrations = const [];
    _celebrating = true;
    navigator
        .push(MilestoneCelebrationPage.route(celebrations: celebrations))
        .whenComplete(() {
          _celebrating = false;
          // Once it has gone from the stack.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _afterMilestones(),
          );
        });
  }

  void _onCelebrationHold() {
    if (CelebrationHold.held.value > 0) return;
    // After the frame, so the flow's last screen has finished closing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _flushMilestones(anywhere: true);
      _askForReminders();
      _askForStoreRating();
    });
  }

  // A single save can touch several rows (book + cover path, session + book
  // dates), so coalesce the burst into one reload instead of one per write.
  void _scheduleBooksReload() {
    if (_booksReloadQueued) return;
    _booksReloadQueued = true;
    Future.microtask(() {
      _booksReloadQueued = false;
      if (mounted) _loadBooks();
    });
  }

  void _scheduleSessionsReload() {
    if (_sessionsReloadQueued) return;
    _sessionsReloadQueued = true;
    Future.microtask(() {
      _sessionsReloadQueued = false;
      if (mounted) _loadSessions();
    });
  }

  Future<void> _loadBooks() async {
    final books = await widget.bookRepository.getBookRows();
    // Resolve cover paths to current absolute paths. Stored values may be
    // filenames ("42.jpg") or legacy absolute paths from before this fix.
    // On iOS the sandbox UUID changes on app update, making old absolute paths
    // stale — resolveFullPath always rebuilds from the current documents dir.
    final resolvedBooks = <Map<String, dynamic>>[];
    for (final book in books) {
      if (book['cover_path'] != null) {
        final mutable = Map<String, dynamic>.from(book);
        mutable['cover_path'] = await CoverService.resolveFullPath(
          book['cover_path'] as String,
        );
        resolvedBooks.add(mutable);
      } else {
        resolvedBooks.add(book);
      }
    }
    if (!mounted) return;
    setState(() {
      _books = resolvedBooks;
    });
    _booksLoaded = true;
    AnalyticsService.instance.setLibrary(_books);
    LibrarySnapshotService.instance.updateBooks(_books);
    // Years for series books that have none — imports, older books, ones
    // typed in — so release order has something to go on. Quietly, once a
    // run per book; the books reload when any arrive.
    PublishedYearService.instance.fillMissing(
      _books.where((b) => b['series_id'] != null),
    );
    // Goals have no change stream of their own, but restores and demo loads
    // reload the books too; the goal sheet and Goals tab report the rest.
    widget.goalRepository.getGoals().then(
      (goals) => AnalyticsService.instance.setHasGoal(goals.isNotEmpty),
      onError: (_) {},
    );
    _checkMilestones();
    _syncNotificationData();
    _handleNotificationTap();
    _handleFinishRequest();
  }

  Future<void> _addBook(Map<String, dynamic> book) async {
    await widget.bookRepository.addBookRow(book);
    await _loadBooks();
  }

  Future<void> _loadSessions() async {
    final sessions = await widget.sessionRepository.getSessionRows();
    if (!mounted) return;
    // Ones that came with a restore, an import or the demo library wait for
    // the next visit.
    final logged =
        _hasSeenOnboarding &&
        !MilestoneService.bulkInProgress &&
        _sessions.isEmpty &&
        sessions.length == 1;
    if (_sessionsLoaded ? logged : sessions.isNotEmpty) {
      _permissionDue = true;
    }
    setState(() {
      _sessions = sessions;
    });
    _sessionsLoaded = true;
    AnalyticsService.instance.setSessionCount(_sessions.length);
    LibrarySnapshotService.instance.updateSessions(_sessions);
    _checkMilestones();
    _syncNotificationData();
    _handleNotificationTap();
    _handleFinishRequest();
  }

  Future<void> _refreshBooks() async => await _loadBooks();
  Future<void> _refreshSessions() async => await _loadSessions();

  @override
  Widget build(BuildContext context) {
    if (!_isReady) {
      return const MaterialApp(home: Scaffold(body: SizedBox.shrink()));
    }

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: _settingsViewModel.themeModeNotifier,
      builder: (context, themeMode, _) {
        return ValueListenableBuilder<Color>(
          valueListenable: _settingsViewModel.accentColorNotifier,
          builder: (context, accentColor, _) {
            return ValueListenableBuilder<String>(
              valueListenable: _settingsViewModel.selectedFontNotifier,
              builder: (context, fontName, _) {
                return MaterialApp(
                  title: 'ReadStats',
                  debugShowCheckedModeBanner: false,
                  scaffoldMessengerKey: scaffoldMessengerKey,
                  navigatorKey: _navigatorKey,
                  navigatorObservers: [_stackObserver, _liveTimerObserver],
                  builder: (context, child) => LiveTimerDock(
                    timerService: widget.timerService,
                    books: _books,
                    settingsViewModel: _settingsViewModel,
                    onOpen: _openLiveTimer,
                    child: ImportBannerHost(
                      child: TopNoticeHost(
                        child: NoteHost(
                          books: _books,
                          sessions: _sessions,
                          settingsViewModel: _settingsViewModel,
                          importExportService: widget.importExportService,
                          onRestored: () {
                            _refreshBooks();
                            _refreshSessions();
                          },
                          child: child ?? const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                  theme: AppTheme.lightTheme(_settingsViewModel),
                  darkTheme: AppTheme.darkTheme(_settingsViewModel),
                  themeMode: themeMode,
                  home: _hasSeenOnboarding
                      ? NavigationMenu(
                          toggleTheme: _settingsViewModel.toggleTheme,
                          themeMode: themeMode,
                          books: _books,
                          booksLoaded: _booksLoaded,
                          sessionsLoaded: _sessionsLoaded,
                          addBook: _addBook,
                          refreshBooks: _refreshBooks,
                          refreshSessions: _refreshSessions,
                          sessions: _sessions,
                          bookRepository: widget.bookRepository,
                          sessionRepository: widget.sessionRepository,
                          tagRepository: widget.tagRepository,
                          goalRepository: widget.goalRepository,
                          importExportService: widget.importExportService,
                          settingsViewModel: _settingsViewModel,
                          timerService: widget.timerService,
                        )
                      : OnboardingPage(
                          onDone: () {
                            setState(() => _hasSeenOnboarding = true);
                            _refreshBooks();
                          },
                          importExportService: widget.importExportService,
                          hasBooks: _books.isNotEmpty,
                        ),
                );
              },
            );
          },
        );
      },
    );
  }
}
