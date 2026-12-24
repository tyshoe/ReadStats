import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/domain/read_history.dart';
import 'package:read_stats/ui/pages/book/widgets/detail_section.dart';
import 'package:read_stats/ui/widgets/read_text.dart';

/// Every time through a book, newest first, with what each read logged and
/// the lifetime totals underneath. Shown only for a book read more than once
/// (a book read once has it all on the reading card). Tapping a read opens
/// it to edit or delete.
class BookReadingHistory extends StatelessWidget {
  final List<Read> reads;

  /// The book's sessions rows, every read's.
  final List<Map<String, dynamic>> sessions;
  final bool isAudio;
  final DateFormat dateFormat;

  /// [number] counts from 1 for the first read.
  final void Function(Read read, int number) onTapRead;

  const BookReadingHistory({
    super.key,
    required this.reads,
    required this.sessions,
    required this.isAudio,
    required this.dateFormat,
    required this.onTapRead,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ordered = ReadHistory.ordered(reads);
    final finishedTimes = ordered.where((r) => r.isFinished).length;
    final all = _Totals.of(sessions);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DetailHeading('Reading history'),
        DetailCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, read) in ordered.indexed.toList().reversed) ...[
                _ReadRow(
                  read: read,
                  number: i + 1,
                  totals: _Totals.of([
                    for (final s in sessions)
                      if (s['read_id'] == read.id) s,
                  ]),
                  isAudio: isAudio,
                  dateFormat: dateFormat,
                  onTap: () => onTapRead(read, i + 1),
                ),
                Divider(height: 1, indent: 64, color: cs.outlineVariant),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(
                  children: [
                    Text(
                      switch (finishedTimes) {
                        0 => 'Not finished yet',
                        1 => 'Finished once',
                        _ => 'Finished $finishedTimes times',
                      },
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        all.describe(isAudio),
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What a set of sessions adds up to.
class _Totals {
  final int sessions;
  final int minutes;
  final int pages;

  const _Totals(this.sessions, this.minutes, this.pages);

  factory _Totals.of(Iterable<Map<String, dynamic>> rows) {
    var count = 0, minutes = 0, pages = 0;
    for (final s in rows) {
      count++;
      minutes += (s['duration_minutes'] as num?)?.toInt() ?? 0;
      pages += (s['pages_read'] as num?)?.toInt() ?? 0;
    }
    return _Totals(count, minutes, pages);
  }

  /// "3 sessions · 1h 45m · 64 pages"; an audiobook leaves pages out.
  String describe(bool isAudio) {
    if (sessions == 0) return ReadText.sessions(0);
    return [
      ReadText.sessions(sessions),
      if (minutes > 0) DetailFormat.time(minutes),
      if (!isAudio && pages > 0)
        '${DetailFormat.number(pages)} ${pages == 1 ? 'page' : 'pages'}',
    ].join(' · ');
  }
}

class _ReadRow extends StatelessWidget {
  final Read read;
  final int number;
  final _Totals totals;
  final bool isAudio;
  final DateFormat dateFormat;
  final VoidCallback onTap;

  const _ReadRow({
    required this.read,
    required this.number,
    required this.totals,
    required this.isAudio,
    required this.dateFormat,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final rating = read.rating;

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: read.isReading
                      ? cs.primaryContainer
                      : cs.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  ReadText.icon(read),
                  size: 18,
                  color: read.isReading ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Read $number · ${ReadText.status(read)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (rating != null) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: Color(0xFFFBCB04),
                          ),
                          const SizedBox(width: 2),
                          Text(
                            rating == rating.roundToDouble()
                                ? rating.toStringAsFixed(1)
                                : '$rating',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ReadText.dates(read, dateFormat),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      totals.describe(isAudio),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
