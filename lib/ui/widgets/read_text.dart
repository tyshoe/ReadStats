import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:read_stats/data/models/read.dart';
import 'package:read_stats/domain/read_history.dart';

/// How a read is put into words wherever it is named: the book page's
/// reading history, its sessions, and the session form.
abstract final class ReadText {
  /// "Read 2": [read]'s place among [reads], counting from 1 for the first.
  /// Null when the book has only one read (nothing to tell apart) or [read]
  /// isn't among them.
  static String? name(List<Read> reads, int? readId) {
    if (reads.length < 2 || readId == null) return null;
    final i = ReadHistory.ordered(reads).indexWhere((r) => r.id == readId);
    return i < 0 ? null : 'Read ${i + 1}';
  }

  /// "Reading now", "Finished" or "Unfinished", as the shelves are named.
  static String status(Read read) => read.isReading
      ? 'Reading now'
      : read.isFinished
      ? 'Finished'
      : 'Unfinished';

  /// The icon for how [read] stands.
  static IconData icon(Read read) => read.isReading
      ? Icons.auto_stories
      : read.isFinished
      ? Icons.check_circle
      : Icons.do_not_disturb_on;

  /// "3 sessions", or "No sessions logged".
  static String sessions(int n) =>
      n == 0 ? 'No sessions logged' : '$n ${n == 1 ? 'session' : 'sessions'}';

  /// When [read] ran: "Since Dec 9, 2026", "Oct 4, 2026 – Oct 17, 2026", or
  /// whichever end it has.
  static String dates(Read read, DateFormat format) {
    final start = ReadHistory.parse(read.startedAt);
    final end = ReadHistory.parse(read.finishedAt);
    String f(DateTime d) => format.format(d);
    if (read.isReading) {
      return start == null ? 'No start date' : 'Since ${f(start)}';
    }
    if (start != null && end != null) return '${f(start)} – ${f(end)}';
    if (end != null) return 'Ended ${f(end)}';
    if (start != null) return 'Started ${f(start)}';
    return 'No dates';
  }
}
