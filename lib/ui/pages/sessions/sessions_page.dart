import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/domain/reading_stats.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/session_book_options.dart';
import 'package:read_stats/ui/pages/sessions/session_form_page.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_routes.dart';
import 'package:read_stats/ui/pages/sessions/widgets/reading_timer_widget.dart';
import 'package:read_stats/ui/pages/sessions/widgets/session_calendar.dart';
import 'package:read_stats/ui/pages/sessions/widgets/session_day_group.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/month_picker_popup.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';

class SessionsPage extends StatefulWidget {
  final List<Map<String, dynamic>> books;
  final List<Map<String, dynamic>> sessions;
  final Function() refreshSessions;
  final Function() refreshBooks;
  final SettingsViewModel settingsViewModel;
  final SessionRepository sessionRepository;
  final BookRepository bookRepository;
  final ReadingTimerService timerService;

  const SessionsPage({
    super.key,
    required this.books,
    required this.sessions,
    required this.refreshSessions,
    required this.refreshBooks,
    required this.settingsViewModel,
    required this.sessionRepository,
    required this.bookRepository,
    required this.timerService,
  });

  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  late Map<int, Map<String, dynamic>> _bookMap;
  late DateTime _selectedMonth;
  final GlobalKey _monthLabelKey = GlobalKey();

  /// The session list's scroll, and the timer card at the top of it: once the
  /// card has scrolled out of view, a running session shows in the live timer
  /// bar above the navigation instead, as it does on every other tab.
  final ScrollController _sessionsScroll = ScrollController();
  final GlobalKey _timerKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _sessionsScroll.addListener(_onSessionsScroll);
    _initializeBookMap();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  @override
  void didUpdateWidget(covariant SessionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The calendar has no pages before the first session's month.
    final first = _firstSessionMonth;
    if (first != null && _selectedMonth.isBefore(first)) {
      _selectedMonth = first;
    }
    if (oldWidget.books != widget.books) {
      _initializeBookMap();
      widget.refreshSessions();
    }
  }

  @override
  void dispose() {
    _sessionsScroll.dispose();
    super.dispose();
  }

  void _onSessionsScroll() {
    // The render box's last laid-out height, not `context.size`: the running
    // clock marks the card dirty every second, and `context.size` asserts on
    // a dirty element when a scroll lands in between.
    final box = _timerKey.currentContext?.findRenderObject() as RenderBox?;
    final cardHeight = box != null && box.hasSize ? box.size.height : 150.0;
    LiveTimer.timerCardInView.value = _sessionsScroll.offset <= cardHeight - 24;
  }

  void _initializeBookMap() {
    setState(() {
      _bookMap = {for (var book in widget.books) book['id']: book};
    });
  }

  void _navigateToEditSessionsPage(Map<String, dynamic> session) async {
    int bookId = session['book_id'];
    Map<String, dynamic>? book = _bookMap[bookId];

    if (book != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          settings: FullWidthPage.settings,
          builder: (context) => SessionFormPage(
            session: session,
            book: book,
            availableBooks: [],
            onSave: () {
              widget.refreshSessions();
              widget.refreshBooks();
            },
            settingsViewModel: widget.settingsViewModel,
            sessionRepository: widget.sessionRepository,
            bookRepository: widget.bookRepository,
          ),
        ),
      );
    } else {
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("Error"),
          content: const Text("Book details not found."),
          actions: [
            TextButton(
              child: const Text("OK"),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      );
    }
  }

  void _navigateToAddSessionPage() async {
    final finishedBook = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        settings: FullWidthPage.settings,
        builder: (context) => SessionFormPage(
          availableBooks: sessionBookOptions(widget.books),
          // A guess, not a commitment — the banner is still tappable.
          book: _lastUsedBook(),
          onSave: () {
            widget.refreshSessions();
            widget.refreshBooks();
          },
          settingsViewModel: widget.settingsViewModel,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
        ),
      ),
    );

    if (finishedBook != null && mounted) {
      await _showRatingDialog(finishedBook);
    }
  }

  /// Rating, then what's next if the book is part of a series.
  Future<void> _showRatingDialog(Map<String, dynamic> book) =>
      afterFinishingBook(
        context: context,
        book: book,
        bookRepository: widget.bookRepository,
        settingsViewModel: widget.settingsViewModel,
      );

  /// The book the reader is most likely still in the middle of.
  ///
  /// It's whichever book their newest session belongs to, skipping any that
  /// have since been shelved as Finished or Unfinished — those reads are over,
  /// and a Finished book can't take a session at all. Good enough to pre-fill
  /// the timer and the session form, and always overridable from the picker.
  ///
  /// When that leaves nothing — the last book read was just finished, or no
  /// session has been logged yet — it's the Currently Reading book started
  /// most recently, so the timer still has a book to offer.
  Map<String, dynamic>? _lastUsedBook() {
    final sorted = List<Map<String, dynamic>>.from(widget.sessions)
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    for (final session in sorted) {
      final book = _bookMap[session['book_id']];
      if (book == null) continue;
      final shelfId = book['shelf_id'] as int?;
      if (shelfId == Shelf.finished || shelfId == Shelf.unfinished) {
        continue;
      }
      return book;
    }
    final reading =
        widget.books
            .where((b) => b['shelf_id'] == Shelf.currentlyReading)
            .toList()
          ..sort(
            (a, b) => ((b['date_started'] as String?) ?? '').compareTo(
              (a['date_started'] as String?) ?? '',
            ),
          );
    return reading.firstOrNull;
  }

  DateTime? get _firstSessionMonth {
    if (widget.sessions.isEmpty) return null;
    final earliest = widget.sessions
        .map((s) => DateTime.parse(s['date']))
        .reduce((a, b) => a.isBefore(b) ? a : b);
    return DateTime(earliest.year, earliest.month);
  }

  void _stepMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
      );
    });
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final picked = await showMonthPickerPopup(
      context: context,
      anchorKey: _monthLabelKey,
      selected: _selectedMonth,
      firstMonth: _firstSessionMonth ?? currentMonth,
      lastMonth: currentMonth,
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedMonth = picked);
  }

  bool get _canGoBack {
    final first = _firstSessionMonth;
    return first != null && _selectedMonth.isAfter(first);
  }

  bool get _canGoForward {
    final now = DateTime.now();
    return _selectedMonth.isBefore(DateTime(now.year, now.month));
  }

  /// The selected month's sessions, each carrying its book under `book`,
  /// newest first.
  List<Map<String, dynamic>> _sessionsInMonth() {
    final list = <Map<String, dynamic>>[];
    for (final session in widget.sessions) {
      final date = DateTime.tryParse(session['date']?.toString() ?? '');
      if (date == null ||
          date.year != _selectedMonth.year ||
          date.month != _selectedMonth.month) {
        continue;
      }
      list.add({...session, 'book': _bookMap[session['book_id']]});
    }
    list.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return list;
  }

  /// Consecutive weeks read up to now, and whether this week is one of them
  /// yet. Counted the way Profile counts it, so the two never disagree.
  (int, bool) _weekStreak() {
    final weeks = <int>{};
    for (final s in widget.sessions) {
      final date = DateTime.tryParse(s['date']?.toString() ?? '');
      if (date != null) weeks.add(ReadingStats.weekOrdinal(date));
    }
    final thisWeek = ReadingStats.weekOrdinal(DateTime.now());
    final readThisWeek = weeks.contains(thisWeek);
    var w = readThisWeek ? thisWeek : thisWeek - 1;
    var streak = 0;
    while (weeks.contains(w)) {
      streak++;
      w--;
    }
    return (streak, readThisWeek);
  }

  Widget _buildStreakChip(ThemeData theme) {
    final (streak, readThisWeek) = _weekStreak();
    if (streak == 0) return const SizedBox.shrink();
    final scheme = theme.colorScheme;
    // Lit once this week counts; dimmed while it still has to be earned.
    final color = readThisWeek ? scheme.accentText : scheme.onSurfaceVariant;
    return Tooltip(
      triggerMode: TooltipTriggerMode.tap,
      message: readThisWeek
          ? '$streak-week reading streak'
          : 'Read this week to keep your $streak-week streak',
      child: Container(
        margin: const EdgeInsets.only(right: 16),
        padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
        decoration: BoxDecoration(
          color: readThisWeek
              ? scheme.primary.withValues(alpha: 0.14)
              : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_fire_department, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              streak == 1 ? '1 week' : '$streak weeks',
              style: theme.textTheme.labelLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One of the month's totals: the figure over a small label. A long figure
  /// ("24h 56m") shrinks to its quarter of the row rather than crowding the
  /// next one.
  Widget _buildStat(ThemeData theme, String value, String label) {
    return MergeSemantics(
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// The month at a glance: a heading that names it and steps between months,
  /// then one card with the month's totals over its calendar. Swiping the
  /// calendar steps months too.
  Widget _buildMonthSection(
    ThemeData theme,
    List<Map<String, dynamic>> monthSessions,
  ) {
    final scheme = theme.colorScheme;

    final minutes = monthSessions.fold<int>(
      0,
      (sum, s) =>
          sum + (int.tryParse(s['duration_minutes']?.toString() ?? '') ?? 0),
    );
    final pages = monthSessions.fold<int>(
      0,
      (sum, s) => sum + (int.tryParse(s['pages_read']?.toString() ?? '') ?? 0),
    );
    final days = monthSessions
        .map((s) => (s['date'] as String).substring(0, 10))
        .toSet()
        .length;

    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final chevronColor = scheme.onSurfaceVariant;
    final disabledChevron = scheme.onSurface.withValues(alpha: 0.2);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            // The month, opening the month picker, and the steps either way:
            // the card's own heading, since everything in it is that month.
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                    container: true,
                    button: true,
                    hint: 'Picks another month',
                    child: InkWell(
                      key: _monthLabelKey,
                      onTap: _pickMonth,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: kMinInteractiveDimension,
                        ),
                        padding: const EdgeInsets.only(left: 8, right: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                DateFormat('MMMM yyyy').format(_selectedMonth),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Icon(Icons.arrow_drop_down, color: chevronColor),
                          ],
                        ),
                      ),
                    ),
                  ),
                  ),
                  ),
                  IconButton(
                    tooltip: 'Previous month',
                    icon: const Icon(Icons.chevron_left),
                    color: chevronColor,
                    disabledColor: disabledChevron,
                    onPressed: _canGoBack ? () => _stepMonth(-1) : null,
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    icon: const Icon(Icons.chevron_right),
                    color: chevronColor,
                    disabledColor: disabledChevron,
                    onPressed: _canGoForward ? () => _stepMonth(1) : null,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ShareRow(
                spacing: 0,
                runSpacing: 12,
                largeColumns: 2,
                children: [
                  _buildStat(
                    theme,
                    minutes > 0 ? formatSessionMinutes(minutes) : '0',
                    'Time read',
                  ),
                  _buildStat(theme, '${monthSessions.length}', 'Sessions'),
                  _buildStat(theme, '$days', 'Days read'),
                  _buildStat(theme, '$pages', 'Pages'),
                ],
              ),
            ),
            // The weekday letters hold still while the months slide under.
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 14, 12, 8),
              // Each week below says its own dates.
              child: ExcludeSemantics(child: SessionsCalendarWeekdays()),
            ),
            SessionsCalendarPager(
              month: _selectedMonth,
              firstMonth: _firstSessionMonth ?? currentMonth,
              lastMonth: currentMonth,
              sessions: widget.sessions,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              onMonthChanged: (month) => setState(() => _selectedMonth = month),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmDeleteSession() async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Session'),
            content: const Text(
              'Are you sure you want to delete this session?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(
                  'Delete',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _deleteSession(Map<String, dynamic> session) async {
    await widget.sessionRepository.deleteSession(session['id']);
    widget.refreshSessions();
    widget.refreshBooks();
  }

  /// The month's sessions as one group per day, newest day first.
  List<Widget> _buildDayGroups(
    ThemeData theme,
    List<Map<String, dynamic>> monthSessions,
  ) {
    if (monthSessions.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No sessions this month',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ];
    }

    final byDay = <String, List<Map<String, dynamic>>>{};
    for (final s in monthSessions) {
      byDay
          .putIfAbsent((s['date'] as String).substring(0, 10), () => [])
          .add(s);
    }
    return [
      for (final entry in byDay.entries)
        SessionDayGroup(
          key: ValueKey(entry.key),
          day: DateTime.parse(entry.key),
          sessions: entry.value,
          onTap: _navigateToEditSessionsPage,
          confirmDelete: _confirmDeleteSession,
          onDeleted: _deleteSession,
        ),
    ];
  }

  Widget _buildSessionsTab(ThemeData theme, Color accentColor) {
    final timer = ReadingTimerWidget(
      key: _timerKey,
      timerService: widget.timerService,
      books: widget.books,
      defaultBook: _lastUsedBook(),
      sessionRepository: widget.sessionRepository,
      bookRepository: widget.bookRepository,
      settingsViewModel: widget.settingsViewModel,
      onSessionSaved: () {
        widget.refreshSessions();
        widget.refreshBooks();
      },
    );

    // With no sessions there is nothing to browse, so the timer simply sits
    // above the message. Otherwise it is the list's first item and scrolls
    // away with it, so it is never in the way of reading back through sessions.
    // A tablet keeps the page to a phone-like column; its margins still
    // scroll the list.
    final twoColumns = PageFrame.twoColumns(context);
    final gutter = PageFrame.gutter(
      context,
      maxWidth: twoColumns
          ? PageFrame.maxTwoColumnWidth
          : PageFrame.maxPageWidth,
      min: twoColumns ? 8 : 0,
    );
    final Widget sessionsContent;
    if (widget.sessions.isEmpty) {
      sessionsContent = Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: Column(
        children: [
          // With no books there's nothing to time — the message below says
          // what to do instead.
          if (widget.books.isNotEmpty) timer,
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  widget.books.isEmpty
                      ? 'Add a book to your library to start tracking'
                      : 'No sessions yet. Time to get cozy and read a few pages.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
      );
    } else if (twoColumns) {
      // Side by side on a tablet: the timer and the month on one side, the
      // month's sessions beside them, each scrolling on its own.
      final monthSessions = _sessionsInMonth();
      sessionsContent = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ListView(
              controller: _sessionsScroll,
              padding: EdgeInsets.only(left: gutter, bottom: 24),
              children: [timer, _buildMonthSection(theme, monthSessions)],
            ),
          ),
          Expanded(
            child: Scrollbar(
              child: ListView(
                // Room for the last session to scroll clear of the add
                // button.
                padding: EdgeInsets.only(right: gutter, bottom: 88),
                children: _buildDayGroups(theme, monthSessions),
              ),
            ),
          ),
        ],
      );
    } else {
      final monthSessions = _sessionsInMonth();
      sessionsContent = Scrollbar(
        controller: _sessionsScroll,
        child: ListView(
          controller: _sessionsScroll,
          // Room for the last session to scroll clear of the add button.
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 88),
          children: [
            timer,
            _buildMonthSection(theme, monthSessions),
            ..._buildDayGroups(theme, monthSessions),
          ],
        ),
      );
    }

    return Stack(
      children: [
        sessionsContent,
        // Adds a session read away from the timer — the same + every list
        // page in the app uses to add what it lists.
        if (widget.books.isNotEmpty)
          Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton(
              heroTag: 'sessions_fab',
              tooltip: 'Log a past session',
              backgroundColor: accentColor,
              onPressed: _navigateToAddSessionPage,
              child: Icon(Icons.add, color: theme.colorScheme.onPrimary),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = widget.settingsViewModel.accentColorNotifier.value;

    return Scaffold(
      appBar: GutteredAppBar(
        maxWidth: PageFrame.twoColumns(context)
            ? PageFrame.maxTwoColumnWidth
            : PageFrame.maxPageWidth,
        child: AppBar(
        title: const Text('Sessions'),
        backgroundColor: theme.scaffoldBackgroundColor,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: kMinInteractiveDimension,
        actions: [_buildStreakChip(theme)],
      ),
      ),
      body: _buildSessionsTab(theme, accentColor),
    );
  }
}
