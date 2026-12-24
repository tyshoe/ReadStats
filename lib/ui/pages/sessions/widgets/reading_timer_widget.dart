import 'package:flutter/material.dart';
import 'package:read_stats/data/database/database_helper.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/planner_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/fullscreen_timer_page.dart';
import 'package:read_stats/ui/pages/sessions/post_session_page.dart';
import 'package:read_stats/ui/pages/sessions/session_book_options.dart';
import 'package:read_stats/ui/pages/sessions/widgets/live_timer_routes.dart';
import 'package:read_stats/ui/pages/sessions/widgets/resume_sheen.dart';
import 'package:read_stats/ui/pages/sessions/widgets/spoken_elapsed.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/book_page_progress.dart';
import 'package:read_stats/ui/widgets/book_picker_sheet.dart';
import 'package:read_stats/ui/widgets/book_type.dart';
import 'package:read_stats/ui/widgets/up_next_cover.dart';

class ReadingTimerWidget extends StatefulWidget {
  final ReadingTimerService timerService;
  final List<Map<String, dynamic>> books;
  final Map<String, dynamic>? defaultBook;
  final SessionRepository sessionRepository;
  final BookRepository bookRepository;
  final SettingsViewModel settingsViewModel;
  final VoidCallback onSessionSaved;

  const ReadingTimerWidget({
    super.key,
    required this.timerService,
    required this.books,
    this.defaultBook,
    required this.sessionRepository,
    required this.bookRepository,
    required this.settingsViewModel,
    required this.onSessionSaved,
  });

  @override
  State<ReadingTimerWidget> createState() => _ReadingTimerWidgetState();
}

class _ReadingTimerWidgetState extends State<ReadingTimerWidget>
    with AutomaticKeepAliveClientMixin {
  /// The card is the first item of the session list, which disposes items
  /// that scroll far enough away. Kept alive so a book picked but not yet
  /// started isn't forgotten while the reader browses.
  @override
  bool get wantKeepAlive => true;

  /// The book the reader chose with Change book, until a session is saved.
  /// Only the id is kept: the book itself is looked up fresh on every build,
  /// so its progress, cover and shelf are never a stale copy.
  int? _pickedBookId;

  /// The planner's queue, in order — the first books offered when there is
  /// no book in progress. Empty until loaded.
  List<int> _plannerQueue = const [];

  @override
  void initState() {
    super.initState();
    DatabaseHelper.plannerChanged.addListener(_loadPlanner);
    _loadPlanner();
  }

  @override
  void dispose() {
    DatabaseHelper.plannerChanged.removeListener(_loadPlanner);
    super.dispose();
  }

  Future<void> _loadPlanner() async {
    final entries = await PlannerRepository().getPlannerBooks();
    if (!mounted) return;
    setState(() => _plannerQueue = [for (final e in entries) e.bookId]);
  }

  /// What to offer when there is no book in progress: the planner's queue
  /// first, in its order, then Want to Read, newest first — at most a strip's
  /// worth.
  List<Map<String, dynamic>> _nextBookSuggestions() {
    final byId = {for (final b in widget.books) b['id'] as int: b};
    final seen = <int>{};
    final suggestions = <Map<String, dynamic>>[];
    void offer(Map<String, dynamic>? book) {
      if (book == null || suggestions.length >= _maxSuggestions) return;
      final shelf = book['shelf_id'] as int?;
      if (shelf == Shelf.currentlyReading || !Shelf.acceptsSessions(shelf)) {
        return;
      }
      if (seen.add(book['id'] as int)) suggestions.add(book);
    }

    for (final id in _plannerQueue) {
      offer(byId[id]);
    }
    final wantToRead = widget.books
        .where((b) => b['shelf_id'] == Shelf.wantToRead)
        .toList()
      ..sort((a, b) => ((b['date_added'] as String?) ?? '')
          .compareTo((a['date_added'] as String?) ?? ''));
    wantToRead.forEach(offer);
    return suggestions;
  }

  static const _maxSuggestions = 12;
  static const _suggestionCoverWidth = 72.0;

  /// The book the card is about: the one being timed, else the reader's
  /// pick, else the suggestion — so the card is never left without a book
  /// while there is one to read.
  Map<String, dynamic>? get _selectedBook {
    Map<String, dynamic>? byId(int? id) =>
        id == null ? null : widget.books.where((b) => b['id'] == id).firstOrNull;
    final timed = byId(widget.timerService.bookId);
    if (timed != null) return timed;
    final picked = byId(_pickedBookId);
    if (picked != null && Shelf.acceptsSessions(picked['shelf_id'] as int?)) {
      return picked;
    }
    return widget.defaultBook;
  }

  String _formatElapsed(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _showBookPicker() async {
    final result = await showBookPickerSheet(
      context: context,
      books: sessionBookOptions(widget.books),
      title: 'Select a book',
      emptyMessage: 'Add a book to your library first',
      groupOf: sessionBookGroup,
    );

    if (result != null) setState(() => _pickedBookId = result['id'] as int?);
  }

  void _handleSessionSaved() {
    // Back to the suggestion, which the saved session has just updated.
    if (mounted) setState(() => _pickedBookId = null);
    widget.onSessionSaved();
  }

  // Starting is a mode switch from browsing the app to reading, so it hands
  // straight over to the immersive timer — which is also where the sleep timer
  // is set. Only ever on an explicit tap: a session restored on launch leaves
  // the reader wherever they meant to go.
  void _handleStart() {
    final book = _selectedBook;
    if (book == null) return;

    widget.timerService.start(book['id']);
    _openFullscreen();
  }

  void _openFullscreen() async {
    final book = _selectedBook;
    if (book == null || !mounted) return;

    final result = await Navigator.push<Map<String, dynamic>?>(
      context,
      MaterialPageRoute(
        settings: LiveTimer.timerRouteSettings,
        builder: (_) => FullscreenTimerPage(
          book: book,
          timerService: widget.timerService,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
          settingsViewModel: widget.settingsViewModel,
          onSessionSaved: _handleSessionSaved,
        ),
      ),
    );

    if (result != null && mounted) {
      await afterFinishingBook(
        context: context,
        book: result,
        bookRepository: widget.bookRepository,
        settingsViewModel: widget.settingsViewModel,
      );
    }
  }

  void _handleStop() async {
    final book = _selectedBook;
    if (book == null || !mounted) return;

    // Pause rather than stop so the user can resume from the save page.
    if (widget.timerService.state == TimerState.running) {
      widget.timerService.pause();
    }

    final result = await Navigator.push<Map<String, dynamic>?>(
      context,
      MaterialPageRoute(
        settings: LiveTimer.timerRouteSettings,
        builder: (_) => PostSessionPage(
          book: book,
          timerService: widget.timerService,
          sessionRepository: widget.sessionRepository,
          bookRepository: widget.bookRepository,
          settingsViewModel: widget.settingsViewModel,
          onSaved: _handleSessionSaved,
        ),
      ),
    );

    // If the user resumed instead of saving, the timer is running again — nothing to do.
    // If they saved and the book was marked finished, result is the book map.
    if (result != null && mounted) {
      await afterFinishingBook(
        context: context,
        book: result,
        bookRepository: widget.bookRepository,
        settingsViewModel: widget.settingsViewModel,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: widget.timerService,
      builder: (context, _) {
        final state = widget.timerService.state;
        final theme = Theme.of(context);
        final accent = widget.settingsViewModel.accentColorNotifier.value;

        // The same card as every section on Profile and Sessions.
        return Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: state == TimerState.idle && _selectedBook == null
              ? _buildNextBookContent(theme, accent)
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: state == TimerState.idle
                      ? _buildIdleContent(theme, accent)
                      : _buildActiveContent(theme, accent, state),
                ),
        );
      },
    );
  }

  /// The book the timer is for, as the card's headline: cover, title,
  /// author and type. Not a control — the book is changed with the button
  /// beside Start, where Finish sits once a session runs.
  /// The book's cover at the card's one size, or a stand-in of the same
  /// size — on the ready and the running card alike, so the text beside it
  /// never moves when a session starts.
  Widget _buildCover(ThemeData theme, Map<String, dynamic>? book) {
    final coverPath = book?['cover_path'] as String?;
    if (coverPath != null && coverPath.isNotEmpty) {
      return BookCover(
        path: coverPath,
        semanticLabel: null,
        shape: book!['cover_shape'] as int?,
        width: 60,
      );
    }
    final scheme = theme.colorScheme;
    return Container(
      width: 60,
      height: 90,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(
        book?['book_type_id'] == BookType.audiobook
            ? Icons.headphones
            : Icons.menu_book,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildBookHeader(ThemeData theme) {
    final scheme = theme.colorScheme;
    final book = _selectedBook;
    final author = book?['author'] as String?;

    return Row(
      children: [
        _buildCover(theme, book),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Up next',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                book?['title'] as String? ?? 'Nothing in progress',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: book == null ? scheme.onSurfaceVariant : null,
                ),
              ),
              if (author?.isNotEmpty == true) ...[
                const SizedBox(height: 2),
                Text(
                  author!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (book != null) ...[
                const SizedBox(height: 8),
                BookTypeBadge(bookTypeId: book['book_type_id'] as int?),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// No book in progress: an invitation to pick the next one, with the books
  /// the reader has lined up — the planner's queue, then Want to Read — one
  /// tap from being ready. A tap gets the book ready rather than starting
  /// it, so a stray tap while scrolling the strip can't begin a session.
  Widget _buildNextBookContent(ThemeData theme, Color accent) {
    final scheme = theme.colorScheme;
    final suggestions = _nextBookSuggestions();
    final hasSuggestions = suggestions.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Ready for your next book?',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                hasSuggestions
                    ? 'Tap a book to get it ready, then start reading.'
                    : 'Choose a book from your library to start reading.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (hasSuggestions) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: _suggestionCoverWidth * 1.5 + 22,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: suggestions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => UpNextCover(
                book: suggestions[i],
                width: _suggestionCoverWidth,
                hero: false,
                onTap: () => setState(
                  () => _pickedBookId = suggestions[i]['id'] as int?,
                ),
              ),
            ),
          ),
        ],
        Padding(
          padding: EdgeInsets.fromLTRB(16, hasSuggestions ? 12 : 16, 16, 16),
          // Beside the strip, the covers are the invitation and this is the
          // way to everything else; alone, it is the one thing to do.
          child: hasSuggestions
              ? _neutralButton(
                  theme,
                  onPressed: _showBookPicker,
                  icon: Icons.library_books,
                  label: 'Browse all books',
                )
              : FilledButton.icon(
                  onPressed: _showBookPicker,
                  icon: const Icon(Icons.menu_book, size: 20),
                  label: const Text('Choose a book'),
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.accentFill,
                    minimumSize: const Size.fromHeight(52),
                    textStyle: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  /// Where the reader is in the book: by page, or for an audiobook, which has
  /// none, by time. On both the ready and the running card — while reading,
  /// it is the page the session began on.
  Widget _buildProgress(Map<String, dynamic> book, Color accent) {
    if (book['book_type_id'] == BookType.audiobook) {
      return BookAudioProgress(
        bookId: book['id'] as int,
        bookMinutes: book['duration_minutes'] as int?,
        sessionRepository: widget.sessionRepository,
        color: accent,
      );
    }
    return BookPageProgress(
      bookId: book['id'] as int,
      pageCount: book['page_count'] as int?,
      sessionRepository: widget.sessionRepository,
      color: accent,
    );
  }

  Widget _buildIdleContent(ThemeData theme, Color accent) {
    final book = _selectedBook;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildBookHeader(theme),
        if (book != null) _buildProgress(book, accent),
        const SizedBox(height: 16),
        // The same row as Pause and Finish, in the same places and styles:
        // starting a session only swaps the two labels.
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _handleStart,
                icon: const Icon(Icons.play_arrow, size: 22),
                // As on the book's own page.
                label: Text(
                  book?['shelf_id'] == Shelf.currentlyReading
                      ? 'Continue'
                      : 'Start reading',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.accentFill,
                  minimumSize: const Size.fromHeight(52),
                  textStyle: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _neutralButton(
                theme,
                onPressed: _showBookPicker,
                icon: Icons.swap_horiz,
                label: 'Change book',
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// The card's second action — Change book idle, Finish once running — kept
  /// neutral, as on the full screen timer: the accent is for the one action
  /// that carries reading on.
  Widget _neutralButton(
    ThemeData theme, {
    required VoidCallback onPressed,
    required IconData icon,
    required String label,
  }) {
    final scheme = theme.colorScheme;
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: scheme.onSurface.withValues(alpha: 0.10),
        foregroundColor: scheme.onSurface,
        minimumSize: const Size.fromHeight(52),
        textStyle: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // A countdown is set full screen, but it has to be *visible* here too:
  // someone who minimized mid-session shouldn't be surprised by a pause they
  // were never warned about. Read-only on purpose — the picker stays in one
  // place rather than being mirrored into two.
  //
  // It stays up while the session is paused rather than vanishing: the
  // countdown is measured against elapsed time, so it holds where it is
  // instead of draining in the background, and saying so is the point.
  Widget? _buildCountdownStatus(ThemeData theme, Color accent, bool isRunning) {
    final service = widget.timerService;
    final remaining = service.remaining;

    final IconData icon;
    final String label;
    String? spoken;
    final held = isRunning ? '' : ', paused';
    var timeUp = false;

    if (!isRunning && service.pausedBySleep) {
      // The countdown clears itself as it fires, so the mode is no longer on
      // the service to read — this branch is what remembers it was a sleep.
      icon = Icons.bedtime;
      label = 'Paused by the sleep timer';
    } else if (remaining == null) {
      return null;
    } else if (service.countdownEnd == CountdownEnd.pause) {
      icon = Icons.bedtime;
      final left = _formatElapsed(remaining);
      label = isRunning ? 'Sleeps in $left' : 'Sleeps in $left · paused';
      spoken = 'Sleep timer, ${spokenElapsed(remaining)} left$held';
    } else if (remaining.inMilliseconds <= 0) {
      icon = Icons.hourglass_bottom;
      label = "Time's up · +${_formatElapsed(-remaining)}";
      spoken = "Time's up";
      timeUp = true;
    } else {
      icon = Icons.hourglass_top;
      final left = _formatElapsed(remaining);
      label = isRunning ? '$left left' : '$left left · paused';
      spoken = 'Countdown, ${spokenElapsed(remaining)} left$held';
    }

    // Everything here is quiet status except a chime that has come due, which
    // is the one line asking the reader to do something.
    final color = timeUp ? accent : theme.colorScheme.mutedText;
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            semanticsLabel: spoken,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: timeUp ? FontWeight.w600 : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveContent(ThemeData theme, Color accent, TimerState state) {
    final scheme = theme.colorScheme;
    final elapsed = widget.timerService.elapsed;
    final book = _selectedBook;
    final isRunning = state == TimerState.running;
    final countdownStatus = _buildCountdownStatus(theme, accent, isRunning);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The expand button pins to the top right of the card while the
        // cover and clock stay centred against each other, so it reads as
        // card chrome rather than as part of the row it sits in.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Row(
                children: [
                  _buildCover(theme, book),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _formatElapsed(elapsed),
                            semanticsLabel: '${spokenElapsed(elapsed)} read',
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: isRunning
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(
                          book?['title'] ?? '',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if ((book?['author'] as String?)?.isNotEmpty == true)
                          Text(
                            book!['author'] as String,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Full screen',
              icon: const Icon(Icons.open_in_full, size: 20),
              color: scheme.onSurfaceVariant,
              visualDensity: VisualDensity.compact,
              onPressed: _openFullscreen,
            ),
          ],
        ),
        if (book != null) _buildProgress(book, accent),
        if (countdownStatus != null) ...[
          const SizedBox(height: 12),
          countdownStatus,
        ],
        const SizedBox(height: 16),
        // Fixed places in both states: the left button toggles Pause and
        // Resume, Finish stays on the right — one tap to end a session,
        // and nothing jumps when the timer pauses.
        Row(
          children: [
            Expanded(
              child: ResumeSheen(
                active: !isRunning,
                child: FilledButton.icon(
                  onPressed: isRunning
                      ? widget.timerService.pause
                      : widget.timerService.resume,
                  icon: Icon(
                    isRunning ? Icons.pause : Icons.play_arrow,
                    size: 22,
                  ),
                  label: Text(isRunning ? 'Pause' : 'Resume'),
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.accentFill,
                    minimumSize: const Size.fromHeight(52),
                    textStyle: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _neutralButton(
                theme,
                onPressed: _handleStop,
                icon: Icons.flag,
                label: 'Finish',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
