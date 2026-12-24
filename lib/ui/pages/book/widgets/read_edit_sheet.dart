import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/data/models/read_status.dart';
import 'package:read_stats/data/repositories/read_repository.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/domain/read_moves.dart';
import 'package:read_stats/ui/pages/book/widgets/rating_favorite_row.dart';
import 'package:read_stats/ui/pages/sessions/widgets/reading_dates_row.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/read_text.dart';

/// One read from a book's reading history, to correct or delete: its dates,
/// whether it was finished or given up, and its rating. The read going on now
/// has only its start here; finishing it is the shelf's job.
///
/// Deleting takes the read's sessions with it, after saying how many. The
/// book's shelf and dates follow whatever the history becomes (see
/// `ReadMoves.edit` and `ReadMoves.delete`).
Future<void> showReadEditSheet({
  required BuildContext context,
  required Read read,
  required int number,
  required int sessionCount,
  required bool useStars,
  ReadRepository? repository,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _ReadEditSheet(
      read: read,
      number: number,
      sessionCount: sessionCount,
      useStars: useStars,
      repository: repository ?? ReadRepository(),
    ),
  );
}

class _ReadEditSheet extends StatefulWidget {
  final Read read;
  final int number;
  final int sessionCount;
  final bool useStars;
  final ReadRepository repository;

  const _ReadEditSheet({
    required this.read,
    required this.number,
    required this.sessionCount,
    required this.useStars,
    required this.repository,
  });

  @override
  State<_ReadEditSheet> createState() => _ReadEditSheetState();
}

class _ReadEditSheetState extends State<_ReadEditSheet> {
  late DateTime? _started = _parse(widget.read.startedAt);
  late DateTime? _finished = _parse(widget.read.finishedAt);
  late int _status = widget.read.status;
  late double? _rating = widget.read.rating;
  late final _ratingText = TextEditingController(
    text: widget.read.rating?.toStringAsFixed(2) ?? '',
  );
  bool _saving = false;

  Read get _read => widget.read;

  static DateTime? _parse(String? v) =>
      v == null || v.isEmpty ? null : DateTime.tryParse(v);

  /// A picked day keeps the time the stored date had, so an untouched field
  /// doesn't count as a change.
  String? _iso(DateTime? picked, String? stored) {
    if (picked == null) return null;
    final old = _parse(stored);
    if (old != null &&
        old.year == picked.year &&
        old.month == picked.month &&
        old.day == picked.day) {
      return stored;
    }
    return picked.toIso8601String();
  }

  String? get _startIso => _iso(_started, _read.startedAt);
  String? get _finishIso =>
      _read.isReading ? null : _iso(_finished, _read.finishedAt);

  bool get _changed =>
      _startIso != _read.startedAt ||
      _finishIso != _read.finishedAt ||
      _status != _read.status ||
      _rating != _read.rating;

  String? get _problem =>
      ReadMoves.problem(startedAt: _startIso, finishedAt: _finishIso);

  @override
  void dispose() {
    _ratingText.dispose();
    super.dispose();
  }

  Future<void> _pick(bool isStart) async {
    final date = await pickReadingDate(
      context,
      isStart: isStart,
      started: _started,
      finished: _finished,
      fallback: DateTime.now(),
    );
    if (date == null) return;
    setState(() => isStart ? _started = date : _finished = date);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await widget.repository.editRead(
      _read,
      startedAt: _startIso,
      finishedAt: _finishIso,
      status: _status,
      rating: _read.isReading ? _read.rating : _rating,
    );
    AnalyticsService.instance.readChanged(action: 'edit');
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final n = widget.sessionCount;
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete read ${widget.number}?'),
        content: Text(
          n == 0
              ? "This can't be undone."
              : 'Its $n ${n == 1 ? 'session is' : 'sessions are'} deleted '
                    "too. This can't be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: cs.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    await widget.repository.deleteRead(_read);
    AnalyticsService.instance.readChanged(action: 'delete');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final problem = _problem;
    final ended = !_read.isReading;
    final n = widget.sessionCount;
    String format(DateTime? d) =>
        d == null ? 'Not set' : DateFormat('MMM d, y').format(d);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.onSurfaceVariant.withAlpha(80),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Read ${widget.number}',
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          Text(
                            ReadText.sessions(n),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: _changed && problem == null && !_saving
                          ? _save
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.accentFill,
                      ),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 16),
              if (ended) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(
                        value: ReadStatus.finished,
                        icon: Icon(Icons.check_circle),
                        label: Text('Finished'),
                      ),
                      ButtonSegment(
                        value: ReadStatus.abandoned,
                        icon: Icon(Icons.do_not_disturb_on),
                        label: Text('Unfinished'),
                      ),
                    ],
                    selected: {_status},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() => _status = s.first),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: PickerField(
                        label: 'Started',
                        value: format(_started),
                        icon: Icons.calendar_today,
                        onTap: () => _pick(true),
                        onClear: _started == null
                            ? null
                            : () => setState(() => _started = null),
                      ),
                    ),
                    if (ended) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: PickerField(
                          label: _status == ReadStatus.finished
                              ? 'Finished'
                              : 'Ended',
                          value: format(_finished),
                          icon: Icons.event_available,
                          onTap: () => _pick(false),
                          onClear: _finished == null
                              ? null
                              : () => setState(() => _finished = null),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    problem,
                    style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
                  ),
                ),
              if (ended) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: RatingFavoriteRow(
                    useStars: widget.useStars,
                    rating: _rating,
                    ratingController: _ratingText,
                    onRatingChanged: (r) => setState(() => _rating = r),
                    isFavorite: false,
                    onFavoriteToggled: null,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: Icon(Icons.delete, color: cs.error),
                title: Text(
                  'Delete this read',
                  style: TextStyle(color: cs.error),
                ),
                subtitle: n == 0
                    ? null
                    : Text('Its ${n == 1 ? 'session goes' : '$n sessions go'} too'),
                enabled: !_saving,
                onTap: _delete,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
