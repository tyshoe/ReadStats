import 'package:flutter/material.dart';
import 'package:read_stats/data/models/notification_pref.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/data/services/notification_prefs_store.dart';
import 'package:read_stats/data/services/recap_store.dart';
import 'package:read_stats/domain/monthly_recap.dart';
import 'package:read_stats/domain/recap_teaser.dart';
import 'package:read_stats/domain/year_wrapped.dart';
import 'package:read_stats/ui/pages/statistics/widgets/recap_cover.dart';
import 'package:read_stats/ui/pages/wrapped/wrapped_style.dart';

/// A recap the reader hasn't opened or been told about, for the sheet that
/// announces it when the app is opened.
class RecapReady {
  /// The yearly recap's year, or null for last month's.
  final int? year;
  final DateTime month;
  final String title;
  final String subtitle;
  final List<RecapBook> covers;

  const RecapReady._({
    this.year,
    required this.month,
    required this.title,
    required this.subtitle,
    required this.covers,
  });

  /// What there is to announce, or null. The year goes before the month, and
  /// takes its turn: two sheets on the 1st of December would be one too many,
  /// and the month is still marked New on Profile.
  ///
  /// A recap whose notification is switched off isn't announced here either.
  static RecapReady? next({
    required List<Map<String, dynamic>> books,
    required List<Map<String, dynamic>> sessions,
    required DateTime now,
  }) {
    final store = RecapStore.instance;
    final prefs = NotificationPrefsStore.instance;
    final month = MonthlyRecap.previousMonthOf(now);

    final year = YearWrapped.featuredYear(now: now);
    if (prefs.of(NotificationType.yearlyWrapped).enabled &&
        store.shouldPromptYear(year, now)) {
      final recap = YearWrapped.forYear(
        books: books,
        sessions: sessions,
        year: year,
      );
      if (!recap.isEmpty) {
        final soFar = year == now.year;
        final teaser = recapTeaser(
          books: recap.booksFinished,
          minutes: recap.minutes,
          pages: recap.displayPages,
          sessions: recap.sessions,
        );
        return RecapReady._(
          year: year,
          month: month,
          title: soFar
              ? 'Your $year recap is ready'
              : 'Your $year recap is complete',
          subtitle: soFar ? '$teaser so far' : teaser,
          covers: _yearCovers(recap),
        );
      }
    }

    if (prefs.of(NotificationType.monthlyRecap).enabled &&
        store.shouldPromptMonth(
          MonthlyRecap.monthKey(month.year, month.month),
        )) {
      final recap = MonthlyRecap.forMonth(
        books: books,
        sessions: sessions,
        year: month.year,
        month: month.month,
      );
      if (!recap.isEmpty) {
        return RecapReady._(
          month: month,
          title: 'Your ${recap.monthNameOnly} recap is ready',
          subtitle: recapTeaser(
            books: recap.booksFinishedCount,
            minutes: recap.minutes,
            pages: recap.pages,
            sessions: recap.sessions,
          ),
          covers: recap.coverBooks,
        );
      }
    }
    return null;
  }

  /// The reader's own top books, else the best rated, else what was read.
  static List<RecapBook> _yearCovers(YearWrapped recap) {
    final seen = <int>{};
    return [
      for (final b in [
        ...recap.topRanked,
        ...recap.highestRated,
        ...recap.finished,
        ...recap.booksByTime,
      ])
        if (seen.add(b.id))
          RecapBook(
            id: b.id,
            title: b.title,
            author: b.author,
            rating: b.rating,
            coverPath: b.coverPath,
            coverShape: b.coverShape,
            pages: b.pages,
          ),
    ].take(5).toList();
  }
}

/// Announces [ready], once: it counts as told as soon as the sheet is up,
/// whichever way it is closed. True if the reader asked to see the recap.
Future<bool> showRecapReadySheet(BuildContext context, RecapReady ready) async {
  final store = RecapStore.instance;
  final year = ready.year;
  store.markMonthPrompted(
    MonthlyRecap.monthKey(ready.month.year, ready.month.month),
  );
  if (year != null) store.markYearPrompted(year, DateTime.now());

  final open = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => RecapReadySheet(ready: ready),
  );
  AnalyticsService.instance.recapPrompted(
    year == null ? 'monthly' : 'yearly',
    opened: open ?? false,
  );
  return open ?? false;
}

/// The month in the app's own colors, over a wash of its lead cover like the
/// recap it opens; the year in the yearly recap's.
class RecapReadySheet extends StatelessWidget {
  final RecapReady ready;

  const RecapReadySheet({super.key, required this.ready});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    const palette = WrappedPalette.intro;
    final yearly = ready.year != null;
    final ink = yearly ? Colors.white : cs.onSurface;
    final muted = yearly
        ? Colors.white.withValues(alpha: 0.8)
        : cs.onSurfaceVariant;
    final sheet =
        theme.bottomSheetTheme.backgroundColor ?? cs.surfaceContainerLow;

    return Stack(
      children: [
        Positioned.fill(
          child: yearly
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: palette.gradient,
                    ),
                  ),
                )
              : RecapBackdrop(
                  path: ready.covers
                      .map((b) => b.coverPath)
                      .where((p) => p != null && p.isNotEmpty)
                      .firstOrNull,
                  edges: TileMode.clamp,
                  fade: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      sheet.withValues(alpha: 0.45),
                      sheet.withValues(alpha: 0.75),
                      sheet,
                    ],
                    stops: const [0, 0.4, 0.7],
                  ),
                ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 16),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
                      color: ink.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (ready.covers.isNotEmpty) ...[
                  SizedBox(
                    height: 160,
                    child: RecapCoverFan(books: ready.covers),
                  ),
                  const SizedBox(height: 24),
                ],
                Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    ready.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  ready.subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: muted),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: yearly ? palette.accent : null,
                    foregroundColor: yearly ? Colors.black : null,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('See recap'),
                ),
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: muted,
                  ),
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Later'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
