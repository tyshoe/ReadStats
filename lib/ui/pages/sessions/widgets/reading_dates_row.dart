import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/shelf.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/ui/themes/app_theme.dart';

/// A book's Started and Finished dates as a page edits them, and what moving
/// the book to a shelf does to them. The session pages and the book page's
/// shelf menu share it, so a shelf move means the same thing everywhere.
///
/// Moving to a shelf on a day:
///
/// | To         | Started       | Finished                                  |
/// |------------|---------------|-------------------------------------------|
/// | Finished   | fill if empty | the day, when the book came from another  |
/// |            |               | shelf and the reader hasn't picked one    |
/// |            |               | here; else kept, filled if empty          |
/// | Reading    | fill if empty | kept                                      |
/// | Unfinished | fill if empty | kept                                      |
/// | To Read    | kept          | kept                                      |
///
/// Finishing a book that came from another shelf is a new finish, so it takes
/// the new day even over an older read's date. Reading never clears a finish
/// date: a finished book moved back to Reading is being read again, and the
/// date is the earlier read's — kept so it can become that read's history.
///
/// A start the move fills is the day of the read's first session when that
/// comes earlier — a book read since August and shelved as Finished today
/// started in August. And on a book being read, whose Started field is the
/// current read's, a move pulls that start back to an earlier session day:
/// a read can't start after a session in it.
///
/// Switching shelves again takes back whatever an earlier switch filled. Dates
/// the reader picked always win, and the × on a field is how a date gets
/// cleared on purpose.
///
/// The page shows one pair of dates; what the move does to the book's reads
/// is `ReadMoves.move`'s to decide when it is saved.
class ReadingDates {
  // As loaded, to tell which dates the save should write.
  DateTime? _loadedStarted;
  DateTime? _loadedFinished;
  int? _loadedShelf;

  /// The first session of the read going on (or about to start), for a
  /// start date a move fills.
  DateTime? _firstSession;

  // The book's dates plus the reader's own picks — what shelf moves build on.
  DateTime? _ownStarted;
  DateTime? _ownFinished;

  /// Whether the reader picked or cleared each date here.
  bool _startedTouched = false;
  bool _finishedTouched = false;

  /// The last shelf moved to, so a change of session day can redo it.
  int? _shelf;
  DateTime? _shelfDay;

  /// The book's reads, oldest first, once looked up: what the field labels
  /// name.
  List<Read> _reads = const [];

  /// What the fields show.
  DateTime? started;
  DateTime? finished;

  /// The book's dates and the shelf it is on as the page opens, and the day
  /// of the current read's first session if it has one.
  void load(
    DateTime? started,
    DateTime? finished, {
    required int? shelfId,
    DateTime? firstSession,
  }) {
    _loadedStarted = _ownStarted = this.started = started;
    _loadedFinished = _ownFinished = this.finished = finished;
    _loadedShelf = shelfId;
    _firstSession = firstSession;
    _startedTouched = false;
    _finishedTouched = false;
    _shelf = null;
    _shelfDay = null;
    _reads = const [];
  }

  /// The book's reads became known after [load] (they are looked up while
  /// the page opens).
  set reads(List<Read> value) => _reads = ReadHistory.ordered(value);

  /// Applies [shelfId]'s dates on top of the book's own, with [day] for the
  /// ones it sets — see the table above.
  void selectShelf(int shelfId, DateTime day) {
    _shelf = shelfId;
    _shelfDay = day;
    _apply();
  }

  void _apply() {
    started = _ownStarted;
    finished = _ownFinished;
    final shelfId = _shelf, day = _shelfDay;
    if (shelfId == null || day == null) return;
    final first = _firstSession;
    final startDay = first != null && first.isBefore(day) ? first : day;
    if (shelfId == Shelf.finished) {
      started ??= startDay;
      if (_loadedShelf != Shelf.finished && !_finishedTouched) {
        finished = day;
      } else {
        finished ??= day;
      }
    } else if (shelfId == Shelf.currentlyReading ||
        shelfId == Shelf.unfinished) {
      // Logging a session means the book was started, even if it's being
      // abandoned in the same breath.
      started ??= startDay;
    }
    // Onto Reading from any other shelf is a new read — a reread, or a book
    // picked back up — which starts now, not when the last one did.
    if (shelfId == Shelf.currentlyReading &&
        _loadedShelf != Shelf.currentlyReading &&
        !_startedTouched) {
      started = startDay;
    }
    if (shelfId != Shelf.wantToRead &&
        _loadedShelf == Shelf.currentlyReading &&
        !_startedTouched &&
        started != null &&
        started!.isAfter(startDay)) {
      started = startDay;
    }
  }

  /// The first session of the current read became known after [load] (it is
  /// looked up while the page opens).
  set firstSession(DateTime? day) {
    _firstSession = day;
    if (_shelf != null) _apply();
  }

  /// The dates a one-tap move of [book] to [shelfId] on [day] writes, as
  /// [changes] gives them — for the book page's shelf menu and "Start
  /// reading" on the next book in a series.
  static Map<String, String?> forMove(
    Map<String, dynamic> book,
    int shelfId,
    DateTime day, {
    DateTime? firstSession,
  }) {
    DateTime? parse(Object? v) =>
        v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;
    final dates = ReadingDates()
      ..load(
        parse(book['date_started']),
        parse(book['date_finished']),
        shelfId: book['shelf_id'] as int?,
        firstSession: firstSession,
      )
      ..selectShelf(shelfId, DateTime(day.year, day.month, day.day));
    return dates.changes;
  }

  /// The session moved to [day]: dates a shelf filled in move with it.
  void moveSessionDay(DateTime day) {
    if (_shelf == null) return;
    _shelfDay = day;
    _apply();
  }

  /// Whether the Finished field holds an earlier read's end rather than this
  /// one's: on Reading, the book shows the read going on and the last one it
  /// finished. A start after that date is a reread's, not a mistake.
  bool get finishIsEarlierRead =>
      (_shelf ?? _loadedShelf) == Shelf.currentlyReading;

  /// The number of the read the Started field is, when it is a reread's and
  /// the Finished field holds an earlier read's end: the read going on, or
  /// the one a move onto Reading begins. Null otherwise — then both fields
  /// are one read's and need no names.
  int? get _readNumber {
    if (!finishIsEarlierRead || _reads.isEmpty) return null;
    final current = ReadHistory.current(_reads);
    final n = current != null
        ? _reads.indexOf(current) + 1
        : _reads.length + 1;
    return n >= 2 ? n : null;
  }

  /// "Read 2 started" on a reread, else "Started".
  String get startedLabel {
    final n = _readNumber;
    return n == null ? 'Started' : 'Read $n started';
  }

  /// "Read 1 finished" (or "ended", for a read given up) on a reread: the
  /// read whose end the field holds. Else "Finished".
  String get finishedLabel {
    if (_readNumber == null) return 'Finished';
    // The book's finish while a read goes on is the last finished read's;
    // moving onto Reading, it is still the latest read's.
    final source = ReadHistory.current(_reads) != null
        ? ReadHistory.lastFinished(_reads)
        : _reads.last;
    if (source == null) return 'Finished';
    final k = _reads.indexOf(source) + 1;
    return source.isAbandoned ? 'Read $k ended' : 'Read $k finished';
  }

  void pickStarted(DateTime date) {
    _ownStarted = started = date;
    _startedTouched = true;
    // A finish date before the new start can't be true any more — unless
    // it's another read's.
    if (!finishIsEarlierRead &&
        finished != null &&
        finished!.isBefore(date)) {
      _ownFinished = finished = null;
      _finishedTouched = true;
    }
  }

  void pickFinished(DateTime date) {
    _ownFinished = finished = date;
    _finishedTouched = true;
  }

  void clearStarted() {
    _ownStarted = started = null;
    _startedTouched = true;
  }

  void clearFinished() {
    _ownFinished = finished = null;
    _finishedTouched = true;
  }

  /// The dates that differ from what was loaded, keyed by column, for
  /// `BookRepository.moveToShelf`. Untouched dates are left out so a
  /// stale copy of the book can't overwrite one this page never changed.
  Map<String, String?> get changes => {
        if (started != _loadedStarted)
          'date_started': started?.toIso8601String(),
        if (finished != _loadedFinished)
          'date_finished': finished?.toIso8601String(),
      };
}

/// A read-only field that opens a picker — dates and times both behave this
/// way, and a TextFormField would need a throwaway controller each build.
class PickerField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  /// Shown in place of [icon] when set, to empty the field.
  final VoidCallback? onClear;

  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        container: true,
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (onClear != null)
                  // Sized to the icon it replaces, so a date appearing or being
                  // cleared doesn't change the field's height.
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.clear),
                      tooltip: 'Clear ${label.toLowerCase()} date',
                      color: theme.colorScheme.onSurfaceVariant,
                      onPressed: onClear,
                    ),
                  )
                else
                  Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The book's own Started and Finished dates, as both session pages show
/// them under "Move to shelf".
class ReadingDatesRow extends StatelessWidget {
  final DateTime? started;
  final DateTime? finished;
  final VoidCallback onPickStarted;
  final VoidCallback onPickFinished;
  final VoidCallback onClearStarted;
  final VoidCallback onClearFinished;

  /// The fields' labels: [ReadingDates.startedLabel] and
  /// [ReadingDates.finishedLabel], which name the reads on a reread.
  final String startedLabel;
  final String finishedLabel;

  const ReadingDatesRow({
    super.key,
    required this.started,
    required this.finished,
    required this.onPickStarted,
    required this.onPickFinished,
    required this.onClearStarted,
    required this.onClearFinished,
    this.startedLabel = 'Started',
    this.finishedLabel = 'Finished',
  });

  static String _format(DateTime? date) =>
      date == null ? 'Not set' : DateFormat('MMM d, y').format(date);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("This book's reading dates",
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: PickerField(
                label: startedLabel,
                value: _format(started),
                icon: Icons.calendar_today,
                onTap: onPickStarted,
                onClear: started == null ? null : onClearStarted,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PickerField(
                label: finishedLabel,
                value: _format(finished),
                icon: Icons.event_available,
                onTap: onPickFinished,
                onClear: finished == null ? null : onClearFinished,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Opens a picker for one of a book's reading dates. Bounded by each other and
/// by today: a book can't be finished before it was started, or on a day that
/// hasn't come. With [finishIsEarlierRead] (see
/// [ReadingDates.finishIsEarlierRead]) the finish is the read before the one
/// [started] begins, so it comes no later than that start.
Future<DateTime?> pickReadingDate(
  BuildContext context, {
  required bool isStart,
  required DateTime? started,
  required DateTime? finished,
  required DateTime fallback,
  bool finishIsEarlierRead = false,
}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final startDay = started == null
      ? null
      : DateTime(started.year, started.month, started.day);
  final DateTime first, last;
  if (isStart) {
    (first, last) = (DateTime(1900), today);
  } else if (finishIsEarlierRead) {
    (first, last) = (
      DateTime(1900),
      startDay != null && startDay.isBefore(today) ? startDay : today,
    );
  } else {
    (first, last) = (startDay ?? DateTime(1900), today);
  }
  // The picker refuses an initial day outside its range, which the stored
  // dates can be (an earlier read's finish before this one's start).
  var initial = (isStart ? started : finished) ?? fallback;
  if (initial.isBefore(first)) initial = first;
  if (initial.isAfter(last)) initial = last;
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first,
    lastDate: last,
    builder: AppTheme.pickerBuilder,
  );
}
