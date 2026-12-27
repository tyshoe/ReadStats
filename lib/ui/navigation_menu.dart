import 'package:flutter/material.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/repositories/tag_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/import_export_service.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/library/library_page.dart';
import 'package:read_stats/ui/pages/profile/profile_page.dart';
import 'package:read_stats/ui/pages/sessions/sessions_page.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_bar.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_routes.dart';
import 'package:read_stats/ui/pages/settings/settings_page.dart';
import 'package:read_stats/ui/pages/statistics/statistics_page.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/nav_tabs.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:stylish_bottom_bar/stylish_bottom_bar.dart';

/// The bottom-navigation shell holding the four main tabs.
class NavigationMenu extends StatefulWidget {
  final Function(ThemeMode) toggleTheme;
  final ThemeMode themeMode;
  final Function(Map<String, dynamic>) addBook;
  final Function() refreshBooks;
  final Function() refreshSessions;
  final List<Map<String, dynamic>> books;

  /// Whether [books] has been read yet, or is only empty until it is.
  final bool booksLoaded;

  /// The same for [sessions].
  final bool sessionsLoaded;
  final List<Map<String, dynamic>> sessions;
  final BookRepository bookRepository;
  final SessionRepository sessionRepository;
  final TagRepository tagRepository;
  final GoalRepository goalRepository;
  final ImportExportService importExportService;
  final SettingsViewModel settingsViewModel;
  final ReadingTimerService timerService;

  const NavigationMenu({
    super.key,
    required this.toggleTheme,
    required this.themeMode,
    required this.books,
    required this.booksLoaded,
    required this.sessionsLoaded,
    required this.addBook,
    required this.refreshBooks,
    required this.refreshSessions,
    required this.sessions,
    required this.bookRepository,
    required this.sessionRepository,
    required this.tagRepository,
    required this.goalRepository,
    required this.importExportService,
    required this.settingsViewModel,
    required this.timerService,
  });

  @override
  State<NavigationMenu> createState() => _NavigationMenuState();
}

class _NavigationMenuState extends State<NavigationMenu> {
  late int _activeTabIndex;

  @override
  void initState() {
    super.initState();
    _activeTabIndex = widget.settingsViewModel.defaultTabNotifier.value;
    _logTab(_activeTabIndex);
    navTabRequest.addListener(_onTabRequest);
  }

  @override
  void dispose() {
    navTabRequest.removeListener(_onTabRequest);
    super.dispose();
  }

  void _onTabRequest() {
    final index = navTabRequest.value;
    if (index == null) return;
    navTabRequest.value = null;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _selectTab(index);
  }

  // Analytics names, kept as first sent: the Sessions tab stays 'tracking'
  // so its history in reports carries on unbroken.
  static const _tabNames = ['library', 'tracking', 'stats', 'profile'];

  void _logTab(int index) => AnalyticsService.instance.screen(_tabNames[index]);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: widget.settingsViewModel.accentColorNotifier,
      builder: (context, accentColor, child) {
        return ValueListenableBuilder<IconStyle>(
          valueListenable: widget.settingsViewModel.navStyleNotifier,
          builder: (context, tabVisibility, child) => _buildShell(
            context,
            onTap: _selectTab,
            // Library fills the width with covers; the rest keep to a
            // readable column of their own.
            body: _getPage(_activeTabIndex),
          ),
        );
      },
    );
  }

  /// [body] with the tabs: along the bottom, as on a phone, or down the side
  /// once the screen is wide enough that the height is the scarcer.
  Widget _buildShell(
    BuildContext context, {
    required ValueChanged<int> onTap,
    required Widget body,
  }) {
    final wide = WindowWidth.isExpanded(context);
    // The same tree either way, with the rail's and the timer bar's places
    // left empty on a phone, so turning a tablet keeps the page as it was
    // rather than building it again.
    return Scaffold(
      body: Row(
        children: [
          if (wide) _buildRail(onTap: onTap) else const SizedBox.shrink(),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  // The page measures what's beside the rail, not the screen.
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final media = MediaQuery.of(context);
                      return MediaQuery(
                        data: media.copyWith(
                          size: Size(box.maxWidth, media.size.height),
                          padding: wide
                              ? media.padding.copyWith(left: 0)
                              : media.padding,
                          viewPadding: wide
                              ? media.viewPadding.copyWith(left: 0)
                              : media.viewPadding,
                        ),
                        child: body,
                      );
                    },
                  ),
                ),
                if (wide)
                  Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: PageFrame.maxPageWidth,
                      ),
                      child: _buildLiveTimerBar(
                        widget.settingsViewModel.accentColorNotifier.value,
                        bottomInset: MediaQuery.viewPaddingOf(context).bottom,
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide ? null : _buildBottomBar(onTap: onTap),
    );
  }

  /// The tabs down the side, as the bottom bar shows them.
  Widget _buildRail({required ValueChanged<int> onTap}) {
    final settings = widget.settingsViewModel;
    return ListenableBuilder(
      listenable: Listenable.merge([
        settings.accentColorNotifier,
        settings.navStyleNotifier,
      ]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final accent = settings.accentColorNotifier.value;
        final style = settings.navStyleNotifier.value;
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            border: Border(
              right: BorderSide(
                color: theme.dividerColor.withAlpha(128),
                width: .25,
              ),
            ),
          ),
          child: NavigationRail(
            selectedIndex: _activeTabIndex,
            onDestinationSelected: onTap,
            backgroundColor: Colors.transparent,
            groupAlignment: 0,
            labelType: switch (style) {
              IconStyle.simple => NavigationRailLabelType.none,
              IconStyle.animated => NavigationRailLabelType.selected,
              _ => NavigationRailLabelType.all,
            },
            indicatorColor: accent.withValues(alpha: .15),
            selectedIconTheme: IconThemeData(color: accent, size: 28),
            unselectedIconTheme: const IconThemeData(
              color: Colors.grey,
              size: 28,
            ),
            selectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
              color: accent,
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
              color: Colors.grey,
            ),
            destinations: [
              for (final (icon, label) in navTabs)
                NavigationRailDestination(icon: Icon(icon), label: Text(label)),
            ],
          ),
        );
      },
    );
  }

  void _selectTab(int index) {
    if (index != _activeTabIndex) _logTab(index);
    // Sessions always opens at the top, its timer card in view.
    if (index == 1) LiveTimer.timerCardInView.value = true;
    setState(() => _activeTabIndex = index);
  }

  /// The tabs, with a running session above them. Settings shows the same
  /// one, so it follows the accent and style itself as they change there.
  Widget _buildBottomBar({required ValueChanged<int> onTap}) {
    final settings = widget.settingsViewModel;
    return ListenableBuilder(
      listenable: Listenable.merge([
        settings.accentColorNotifier,
        settings.navStyleNotifier,
      ]),
      builder: (context, _) {
        final accent = settings.accentColorNotifier.value;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: PageFrame.maxPageWidth,
                ),
                child: _buildLiveTimerBar(accent),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).dividerColor.withAlpha(128),
                    width: .25,
                  ),
                ),
              ),
              // The tabs keep to the page's width on a tablet, rather
              // than spreading to its corners.
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surface,
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: PageFrame.maxPageWidth,
                    ),
                    child: StylishBottomBar(
                      items: navBarItems(accent),
                      currentIndex: _activeTabIndex,
                      onTap: onTap,
                      option: AnimatedBarOptions(
                        iconSize: 28,
                        iconStyle: settings.navStyleNotifier.value,
                        opacity: 0.3,
                      ),
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      // Its shadow would outline the narrower bar.
                      elevation:
                          MediaQuery.sizeOf(context).width >
                              PageFrame.maxPageWidth
                          ? 0
                          : 8,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The running session, above the navigation on every tab, so the reader
  /// always knows a timer is going — except on Sessions while its own timer
  /// card is on screen, where the bar would only repeat it.
  Widget _buildLiveTimerBar(Color accentColor, {double bottomInset = 0}) {
    final timer = widget.timerService;
    return ListenableBuilder(
      listenable: Listenable.merge([timer, LiveTimer.timerCardInView]),
      builder: (context, _) {
        final book =
            widget.books.where((b) => b['id'] == timer.bookId).firstOrNull;
        final visible = timer.state != TimerState.idle &&
            book != null &&
            !(_activeTabIndex == 1 && LiveTimer.timerCardInView.value);
        return LiveTimerBar(
          visible: visible,
          timerService: timer,
          book: book,
          accent: accentColor,
          padding: EdgeInsets.fromLTRB(12, 6, 12, 6 + bottomInset),
          onTap: () => openLiveTimer(
            navigator: Navigator.of(context),
            book: book!,
            timerService: timer,
            settingsViewModel: widget.settingsViewModel,
            bookRepository: widget.bookRepository,
            onSessionSaved: () {
              widget.refreshSessions();
              widget.refreshBooks();
            },
          ),
        );
      },
    );
  }

  Widget _getPage(int index) {
    switch (index) {
      case 0:
        return LibraryPage(
          books: widget.books,
          booksLoaded: widget.booksLoaded,
          importExportService: widget.importExportService,
          refreshBooks: widget.refreshBooks,
          refreshSessions: widget.refreshSessions,
          settingsViewModel: widget.settingsViewModel,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
        );
      case 1:
        return SessionsPage(
          books: widget.books,
          sessions: widget.sessions,
          refreshSessions: widget.refreshSessions,
          refreshBooks: widget.refreshBooks,
          settingsViewModel: widget.settingsViewModel,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
          timerService: widget.timerService,
        );
      case 2:
        return StatisticsPage(
          bookRepository: widget.bookRepository,
          sessionRepository: widget.sessionRepository,
          settingsViewModel: widget.settingsViewModel,
          books: widget.books,
          sessions: widget.sessions,
          loaded: widget.booksLoaded && widget.sessionsLoaded,
          refreshBooks: widget.refreshBooks,
          refreshSessions: widget.refreshSessions,
        );
      case 3:
      default:
        return ProfilePage(
          books: widget.books,
          sessions: widget.sessions,
          loaded: widget.booksLoaded && widget.sessionsLoaded,
          settingsViewModel: widget.settingsViewModel,
          goalRepository: widget.goalRepository,
          onOpenSettings: (ctx) {
            AnalyticsService.instance.screen('settings');
            Navigator.of(ctx).push(
              MaterialPageRoute(
                settings: LiveTimer.tabbedRouteSettings,
                builder: (_) => Builder(
                  builder: (context) => _buildShell(
                    context,
                    // Back to the tabs, on the one tapped.
                    onTap: (index) {
                      Navigator.of(ctx).popUntil((route) => route.isFirst);
                      _selectTab(index);
                    },
                    body: SettingsPage(
                      toggleTheme: widget.toggleTheme,
                      themeMode: widget.themeMode,
                      importExportService: widget.importExportService,
                      refreshBooks: widget.refreshBooks,
                      refreshSessions: widget.refreshSessions,
                      settingsViewModel: widget.settingsViewModel,
                      timerService: widget.timerService,
                    ),
                  ),
                ),
              ),
            );
          },
        );
    }
  }
}
