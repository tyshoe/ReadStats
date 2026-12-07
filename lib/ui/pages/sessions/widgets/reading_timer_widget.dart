import 'package:flutter/material.dart';
import 'package:read_stats/data/models/book_type.dart';
import 'package:read_stats/data/repositories/book_repository.dart';
import 'package:read_stats/data/repositories/session_repository.dart';
import 'package:read_stats/data/services/reading_timer_service.dart';
import 'package:read_stats/ui/pages/series/widgets/next_in_series_sheet.dart';
import 'package:read_stats/ui/pages/sessions/fullscreen_timer_page.dart';
import 'package:read_stats/ui/pages/sessions/post_session_page.dart';
import 'package:read_stats/ui/pages/sessions/session_book_options.dart';
import 'package:read_stats/ui/pages/sessions/widgets/resume_sheen.dart';
import 'package:read_stats/ui/settings_view_model.dart';
import 'package:read_stats/ui/widgets/book_cover.dart';
import 'package:read_stats/ui/widgets/book_page_progress.dart';
import 'package:read_stats/ui/widgets/book_picker_sheet.dart';
import 'package:read_stats/ui/widgets/book_selector_tile.dart';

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

  Map<String, dynamic>? _selectedBook;

  @override
  void initState() {
    super.initState();
    widget.timerService.addListener(_onTimerChanged);
    _syncSelectedBook();
  }

  @override
  void didUpdateWidget(covariant ReadingTimerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.timerService != widget.timerService) {
      oldWidget.timerService.removeListener(_onTimerChanged);
      widget.timerService.addListener(_onTimerChanged);
    }
    if (oldWidget.books != widget.books) _syncSelectedBook();
    // When a session is logged elsewhere (e.g. the session form), the
    // most-recent book changes — reflect it in the idle timer.
    if (oldWidget.defaultBook?['id'] != widget.defaultBook?['id'] &&
        widget.timerService.bookId == null &&
        widget.defaultBook != null) {
      setState(() => _selectedBook = widget.defaultBook);
    }
  }

  @override
  void dispose() {
    widget.timerService.removeListener(_onTimerChanged);
    super.dispose();
  }

  void _onTimerChanged() => _syncSelectedBook();

  void _syncSelectedBook() {
    final bookId = widget.timerService.bookId;
    if (bookId != null && _selectedBook?['id'] != bookId) {
      final match = widget.books.where((b) => b['id'] == bookId).firstOrNull;
      if (match != null) setState(() => _selectedBook = match);
    } else if (bookId == null &&
        _selectedBook == null &&
        widget.defaultBook != null) {
      setState(() => _selectedBook = widget.defaultBook);
    }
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

    if (result != null) setState(() => _selectedBook = result);
  }

  void _handleSessionSaved() {
    setState(() => _selectedBook = null);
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

        return Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: state == TimerState.idle
              ? _buildIdleContent(theme, accent)
              : _buildActiveContent(theme, accent, state),
        );
      },
    );
  }

  Widget _buildIdleContent(ThemeData theme, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BookSelectorTile(
            book: _selectedBook,
            placeholder: widget.books.isEmpty
                ? 'Add a book first'
                : 'Tap to choose...',
            onTap: widget.books.isEmpty ? null : _showBookPicker,
          ),
          // Where the reader is in the book: by page, or for an audiobook,
          // which has none, by time. Dimmed like the session form's "read
          // before", so the button under it is the card's one full accent.
          if (_selectedBook != null && _selectedBook!['book_type_id'] == BookType.audiobook)
            BookAudioProgress(
              bookId: _selectedBook!['id'] as int,
              bookMinutes: _selectedBook!['duration_minutes'] as int?,
              sessionRepository: widget.sessionRepository,
              color: accent.withValues(alpha: 0.4),
            )
          else if (_selectedBook != null)
            BookPageProgress(
              bookId: _selectedBook!['id'] as int,
              pageCount: _selectedBook!['page_count'] as int?,
              sessionRepository: widget.sessionRepository,
              color: accent.withValues(alpha: 0.4),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: (_selectedBook == null || widget.books.isEmpty)
                ? null
                : _handleStart,
            icon: const Icon(Icons.play_arrow, size: 20),
            label: const Text('Start reading'),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              disabledBackgroundColor: accent.withAlpha(80),
              // The height of the Pause/Finish row it turns into, so the card
              // doesn't jump when a session starts.
              minimumSize: const Size.fromHeight(52),
              textStyle: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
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
    } else if (remaining.inMilliseconds <= 0) {
      icon = Icons.hourglass_bottom;
      label = "Time's up · +${_formatElapsed(-remaining)}";
      timeUp = true;
    } else {
      icon = Icons.hourglass_top;
      final left = _formatElapsed(remaining);
      label = isRunning ? '$left left' : '$left left · paused';
    }

    // Everything here is quiet status except a chime that has come due, which
    // is the one line asking the reader to do something.
    final color = timeUp ? accent : theme.colorScheme.onSurface.withAlpha(140);
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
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
    final elapsed = widget.timerService.elapsed;
    final book = _selectedBook;
    final isRunning = state == TimerState.running;
    final coverPath = book?['cover_path'] as String?;
    final countdownStatus = _buildCountdownStatus(theme, accent, isRunning);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: [
          // The expand button pins to the top right of the card while the
          // cover and clock stay centred against each other, so it reads as
          // card chrome rather than as part of the row it sits in.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (coverPath != null)
                      BookCover(
                        path: coverPath,
                        shape: book?['cover_shape'] as int?,
                        width: 72,
                      ),
                    if (coverPath != null) const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _formatElapsed(elapsed),
                              style: theme.textTheme.displayMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                fontFeatures: [
                                  const FontFeature.tabularFigures(),
                                ],
                                color: theme.colorScheme.onSurface,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            book?['title'] ?? '',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.onSurface.withAlpha(160),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if ((book?['author'] as String?)?.isNotEmpty == true)
                            Text(
                              book!['author'] as String,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurface.withAlpha(
                                  100,
                                ),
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
                color: theme.colorScheme.onSurface.withAlpha(140),
                visualDensity: VisualDensity.compact,
                onPressed: _openFullscreen,
              ),
            ],
          ),
          if (countdownStatus != null) ...[
            const SizedBox(height: 12),
            countdownStatus,
          ],
          const SizedBox(height: 14),
          // Fixed places in both states: the left button toggles Pause and
          // Resume, Finish stays on the right — one tap to end a session,
          // and nothing jumps when the timer pauses.
          Row(
              children: [
                Expanded(
                  flex: 1,
                  child: ResumeSheen(
                    active: !isRunning,
                    child: FilledButton.icon(
                      onPressed: isRunning
                          ? widget.timerService.pause
                          : widget.timerService.resume,
                      icon: Icon(
                        isRunning ? Icons.pause : Icons.play_arrow,
                        size: 20,
                      ),
                      label: Text(isRunning ? 'Pause' : 'Resume'),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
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
                  flex: 1,
                  child: OutlinedButton.icon(
                    onPressed: _handleStop,
                    icon: const Icon(Icons.flag, size: 20),
                    label: const Text('Finish'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      side: BorderSide(
                        color: theme.colorScheme.outline.withAlpha(80),
                      ),
                      textStyle: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
