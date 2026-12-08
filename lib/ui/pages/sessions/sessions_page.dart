import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/cover_shape.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/goal_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/session_book_options.dart';
import 'package:read_stats/ui/pages/sessions/session_form_page.dart';
import 'package:read_stats/ui/pages/sessions/widgets/goals_tab.dart';
import 'package:read_stats/ui/pages/sessions/widgets/mini_timer_bar.dart';
import 'package:read_stats/ui/pages/sessions/widgets/reading_timer_widget.dart';
import 'package:read_stats/ui/pages/sessions/widgets/session_calendar.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/month_picker_popup.dart';

class SessionsPage extends StatefulWidget {
  final List<Map<String, dynamic>> books;
  final List<Map<String, dynamic>> sessions;
  final Function() refreshSessions;
  final Function() refreshBooks;
  final SettingsViewModel settingsViewModel;
  final SessionRepository sessionRepository;
  final BookRepository bookRepository;
  final GoalRepository goalRepository;
  final ReadingTimerService timerService;

  /// The tab to open on: 0 Sessions, 1 Goals.
  final int initialTab;

  const SessionsPage({
    super.key,
    required this.books,
    required this.sessions,
    required this.refreshSessions,
    required this.refreshBooks,
    required this.settingsViewModel,
    required this.sessionRepository,
    required this.bookRepository,
    required this.goalRepository,
    required this.timerService,
    this.initialTab = 0,
  });

  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late Map<int, Map<String, dynamic>> _bookMap;
  late String _dateFormatString;
  late final VoidCallback _formatListener;
  late DateTime _selectedMonth;
  int _monthStepDirection = 1;
  final GlobalKey _monthLabelKey = GlobalKey();

  /// The session list's scroll, and the timer card at the top of it: once the
  /// card has scrolled out of view, a running session shows as a slim bar
  /// pinned above the list instead.
  final ScrollController _sessionsScroll = ScrollController();
  final GlobalKey _timerKey = GlobalKey();
  bool _timerOutOfView = false;

  @override
  void initState() {
    super.initState();
    _sessionsScroll.addListener(_onSessionsScroll);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _tabController.addListener(() => setState(() {}));
    _initializeBookMap();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
    _dateFormatString = widget.settingsViewModel.defaultDateFormatNotifier.value;

    _formatListener = () {
      if (mounted) {
        setState(() {
          _dateFormatString = widget.settingsViewModel.defaultDateFormatNotifier.value;
        });
      }
    };
    widget.settingsViewModel.defaultDateFormatNotifier.addListener(_formatListener);
  }

  @override
  void didUpdateWidget(covariant SessionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.books != widget.books) {
      _initializeBookMap();
      widget.refreshSessions();
    }
  }

  @override
  void dispose() {
    _sessionsScroll.dispose();
    _tabController.dispose();
    widget.settingsViewModel.defaultDateFormatNotifier.removeListener(_formatListener);
    super.dispose();
  }

  void _onSessionsScroll() {
    final cardHeight = _timerKey.currentContext?.size?.height ?? 150;
    final outOfView = _sessionsScroll.offset > cardHeight - 24;
    if (outOfView != _timerOutOfView) {
      setState(() => _timerOutOfView = outOfView);
    }
  }

  void _scrollToTimer() {
    _sessionsScroll.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  void _initializeBookMap() {
    setState(() {
      _bookMap = {for (var book in widget.books) book['id']: book};
    });
  }

  String _formatDuration(int minutes) {
    if (minutes < 60) {
      return '$minutes\u00A0min';
    }

    final int hours = minutes ~/ 60;
    final int remainingMinutes = minutes % 60;

    if (remainingMinutes == 0) {
      return '${hours}h';
    }

    return '${hours}h\u00A0${remainingMinutes}m';
  }

  String _formatDate(String isoDate) {
    final date = DateTime.parse(isoDate);
    return DateFormat(_dateFormatString).format(date);
  }

  Map<String, List<Map<String, dynamic>>> _groupSessionsByMonthAll() {
    Map<String, List<Map<String, dynamic>>> groupedSessions = {};

    for (var session in widget.sessions) {
      String date = session['date'] ?? '';
      if (date.isEmpty) continue;

      DateTime sessionDate = DateTime.parse(date);
      String monthYear = DateFormat('MMMM yyyy').format(sessionDate);

      int bookId = session['book_id'];
      Map<String, dynamic>? book = _bookMap[bookId];
      var sessionWithBook = {...session, 'book': book};

      groupedSessions.putIfAbsent(monthYear, () => []).add(sessionWithBook);
    }

    return groupedSessions;
  }

  void _navigateToEditSessionsPage(Map<String, dynamic> session) async {
    int bookId = session['book_id'];
    Map<String, dynamic>? book = _bookMap[bookId];

    if (book != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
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

  String _getMessageToDisplay() {
    if (widget.books.isEmpty) {
      return 'Add a book to your library';
    } else if (widget.sessions.isEmpty) {
      return 'No sessions, time to get cozy and read a few pages';
    }
    return '';
  }

  /// The book the reader is most likely still in the middle of.
  ///
  /// It's whichever book their newest session belongs to, skipping any that
  /// have since been shelved as Finished or Unfinished — those reads are over,
  /// and a Finished book can't take a session at all. Good enough to pre-fill
  /// the timer and the session form, and always overridable from the picker.
  Map<String, dynamic>? _lastUsedBook() {
    final sorted = List<Map<String, dynamic>>.from(widget.sessions)
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    for (final session in sorted) {
      final book = _bookMap[session['book_id']];
      if (book == null) continue;
      final shelfId = book['shelf_id'] as int?;
      if (shelfId == Shelf.finished ||
          shelfId == Shelf.unfinished) {
        continue;
      }
      return book;
    }
    return null;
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
      _monthStepDirection = delta;
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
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
    setState(() {
      _monthStepDirection = picked.isAfter(_selectedMonth) ? 1 : -1;
      _selectedMonth = picked;
    });
  }

  Widget _buildMonthNavigator() {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final firstMonth = _firstSessionMonth;

    final canGoBack = firstMonth != null && _selectedMonth.isAfter(firstMonth);
    final canGoForward = _selectedMonth.isBefore(currentMonth);

    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: canGoBack ? () => _stepMonth(-1) : null,
          color: theme.colorScheme.onSurface,
          disabledColor: theme.colorScheme.onSurface.withAlpha(40),
        ),
        Expanded(
          child: InkWell(
            key: _monthLabelKey,
            borderRadius: BorderRadius.circular(8),
            onTap: _pickMonth,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    DateFormat('MMMM yyyy').format(_selectedMonth),
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.arrow_drop_down, size: 20, color: theme.colorScheme.onSurface),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          onPressed: canGoForward ? () => _stepMonth(1) : null,
          color: theme.colorScheme.onSurface,
          disabledColor: theme.colorScheme.onSurface.withAlpha(40),
        ),
      ],
    );
  }

  Widget _buildStats(DateTime start, DateTime end) {
    final sessionsInRange = widget.sessions.where((s) {
      final date = DateTime.parse(s['date']);
      return !date.isBefore(start) && !date.isAfter(end);
    }).toList();

    final totalSessions = sessionsInRange.length;
    final totalMinutes = sessionsInRange.fold<int>(0, (sum, s) {
      final minutes = int.tryParse(s['duration_minutes']?.toString() ?? '0') ?? 0;
      return sum + minutes;
    });

    final totalPages = sessionsInRange.fold<int>(0, (sum, s) {
      final pages = int.tryParse(s['pages_read']?.toString() ?? '0') ?? 0;
      return sum + pages;
    });

    final uniqueDays = sessionsInRange
        .map((s) => s['date']?.toString().substring(0, 10))
        .whereType<String>()
        .toSet()
        .length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatCard("Time", _formatDuration(totalMinutes)),
              _buildStatCard("Sessions", "$totalSessions"),
              _buildStatCard("Days", "$uniqueDays"),
              _buildStatCard("Pages", "$totalPages"),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildSessionCard(Map<String, dynamic> session) {
    final theme = Theme.of(context);
    final book = session['book'];

    final bookTitle = book?['title'] ?? 'Unknown Book';
    final bookAuthor = book?['author'] ?? 'Unknown Author';

    final int pagesRead = int.tryParse(session['pages_read']?.toString() ?? '0') ?? 0;
    final int minutes = int.tryParse(session['duration_minutes']?.toString() ?? '0') ?? 0;
    final String date = session['date'] ?? '';
    final String? coverPath = book?['cover_path'] as String?;

    final double pagesPerMinute = (pagesRead > 0 && minutes > 0) ? pagesRead / minutes : 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Dismissible(
      key: ValueKey(session['id']),
      direction: DismissDirection.endToStart,
      background: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.error,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 28),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      confirmDismiss: (_) async {
        return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete Session'),
            content: const Text('Are you sure you want to delete this session?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text('Delete', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ],
          ),
        ) ?? false;
      },
      onDismissed: (_) async {
        await widget.sessionRepository.deleteSession(session['id']);
        widget.refreshSessions();
        widget.refreshBooks();
      },
      child: Card(
      margin: EdgeInsets.zero,
      elevation: 1,
      shape: const RoundedRectangleBorder(),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _navigateToEditSessionsPage(session),
        child: Padding(
          padding: coverPath != null
              ? const EdgeInsets.fromLTRB(8, 8, 14, 8)
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (coverPath != null) ...[
                // Square covers (audiobooks) keep their shape, centred in the
                // row; portrait covers fill the row's height as before.
                if (book?['cover_shape'] == CoverShape.square)
                  Center(
                    child: BookCover(
                      path: coverPath,
                      shape: CoverShape.square,
                      width: 42,
                      borderRadius: 4,
                    ),
                  )
                else
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.file(
                      File(coverPath),
                      width: 42,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bookTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      bookAuthor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurface.withAlpha(160),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      date.isNotEmpty ? _formatDate(date) : 'No date',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withAlpha(120),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatDuration(minutes),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (pagesRead > 0)
                    Text(
                      '$pagesRead pages',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (pagesRead > 0 && minutes > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.speed,
                          size: 12,
                          color: theme.colorScheme.onSurface.withAlpha(153),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${(pagesPerMinute * 60).round()}/hr',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface.withAlpha(153),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ),
          ),
        ),
      ),
      ),
      ),
      ),
    );
  }

  Widget _buildSessionsTab(ThemeData theme, Color accentColor) {
    final start = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final end = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0);

    final groupedSessions = _groupSessionsByMonthAll()
      ..removeWhere((key, _) => key != DateFormat('MMMM yyyy').format(_selectedMonth));

    final sessionCards = groupedSessions.values.firstOrNull?.map(_buildSessionCard).toList() ?? [];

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
    final sessionsContent = widget.sessions.isEmpty
        ? Column(
            children: [
              timer,
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      _getMessageToDisplay(),
                      style: theme.textTheme.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          )
        : Scrollbar(
            controller: _sessionsScroll,
            child: ListView(
              controller: _sessionsScroll,
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 88),
              children: [
                timer,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(height: 36, child: _buildMonthNavigator()),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: GestureDetector(
                    onHorizontalDragEnd: (details) {
                      final velocity = details.primaryVelocity ?? 0;
                      if (velocity < -200) {
                        final now = DateTime.now();
                        if (_selectedMonth.isBefore(DateTime(now.year, now.month))) {
                          _stepMonth(1);
                        }
                      } else if (velocity > 200) {
                        final first = _firstSessionMonth;
                        if (first != null && _selectedMonth.isAfter(first)) {
                          _stepMonth(-1);
                        }
                      }
                    },
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, animation) {
                        final isIncoming =
                            (child.key as ValueKey<DateTime>).value == _selectedMonth;
                        final begin = Offset(
                          isIncoming
                              ? _monthStepDirection.toDouble()
                              : -_monthStepDirection.toDouble(),
                          0,
                        );
                        return SlideTransition(
                          position: Tween<Offset>(begin: begin, end: Offset.zero)
                              .animate(CurvedAnimation(
                                  parent: animation, curve: Curves.easeInOut)),
                          child: child,
                        );
                      },
                      layoutBuilder: (currentChild, previousChildren) => Stack(
                        children: [
                          ...previousChildren,
                          ?currentChild,
                        ],
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(_selectedMonth),
                        child: SessionsCalendar(
                          start: start,
                          end: end,
                          sessions: widget.sessions,
                          isCurrentMonth: true,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _buildStats(start, end),
                const SizedBox(height: 8),
                const Divider(height: 1),
                const SizedBox(height: 8),
                if (sessionCards.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No sessions this month',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface.withAlpha(120),
                        ),
                      ),
                    ),
                  )
                else
                  ...sessionCards,
              ],
            ),
          );

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              sessionsContent,
              // The running session, kept in reach while the full card is
              // scrolled away. Idle, there is nothing to keep in reach.
              Positioned(
                left: 12,
                right: 12,
                top: 8,
                child: ListenableBuilder(
                  listenable: widget.timerService,
                  builder: (context, _) {
                    final visible = _timerOutOfView &&
                        widget.sessions.isNotEmpty &&
                        widget.timerService.state != TimerState.idle;
                    return IgnorePointer(
                      ignoring: !visible,
                      child: AnimatedSlide(
                        offset: visible ? Offset.zero : const Offset(0, -1.4),
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: AnimatedOpacity(
                          opacity: visible ? 1 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: MiniTimerBar(
                            timerService: widget.timerService,
                            book: _bookMap[widget.timerService.bookId],
                            accent: accentColor,
                            onTap: _scrollToTimer,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (widget.books.isNotEmpty)
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: FloatingActionButton(
                    heroTag: 'sessions_fab',
                    backgroundColor: accentColor,
                    onPressed: _navigateToAddSessionPage,
                    child: Icon(Icons.add, color: theme.colorScheme.onPrimary),
                  ),
                ),
            ],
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
      appBar: AppBar(
        title: const Text('Tracking'),
        backgroundColor: theme.scaffoldBackgroundColor,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 40,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: accentColor,
          labelColor: accentColor,
          dividerColor: theme.dividerColor.withAlpha(128),
          dividerHeight: .25,
          unselectedLabelColor: theme.colorScheme.onSurface.withAlpha(160),
          tabs: const [
            Tab(height: 40, text: 'Sessions'),
            Tab(height: 40, text: 'Goals'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildSessionsTab(theme, accentColor),
          GoalsTab(
            goalRepository: widget.goalRepository,
            settingsViewModel: widget.settingsViewModel,
          ),
        ],
      ),
    );
  }
}
