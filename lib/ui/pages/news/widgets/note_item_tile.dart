import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/ui/pages/news/changes_page.dart';
import 'package:read_stats/ui/pages/news/note_destinations.dart';
import 'package:read_stats/ui/pages/news/widgets/note_item_summary.dart';
import 'package:read_stats/ui/pages/news/widgets/note_picture.dart';
import 'package:read_stats/ui/themes/app_theme.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// One thing an update brought. Closed, it says what in a line; open, it shows
/// it, says what to look for, and leads to it.
class NoteItemTile extends StatelessWidget {
  final AppNote note;
  final NoteItem item;
  final bool expanded;
  final VoidCallback onToggle;

  const NoteItemTile({
    super.key,
    required this.note,
    required this.item,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(child: NoteItemSummary(item: item)),
          if (item.hasMore) ...[
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: expanded ? 0.5 : 0,
              duration: motionDuration(
                context,
                const Duration(milliseconds: 200),
              ),
              child: const Icon(Icons.expand_more),
            ),
          ],
        ],
      ),
    );
    if (!item.hasMore) return MergeSemantics(child: row);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(onTap: onToggle, child: row),
        ),
        AnimatedSize(
          duration: motionDuration(context, const Duration(milliseconds: 200)),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: expanded
              ? _Details(note: note, item: item)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _Details extends StatelessWidget {
  final AppNote note;
  final NoteItem item;

  const _Details({required this.note, required this.item});

  void _view(BuildContext context, {required bool now}) =>
      Navigator.push(context, ChangesPage.route(note, at: item, now: now));

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final now = item.now;
    final destination = noteDestinations[item.open];
    final dots = now?.dots ?? const <NoteDot>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (now != null)
          now.isScreen
              ? _Phones(
                  item: item,
                  now: now,
                  onView: ({required now}) => _view(context, now: now),
                )
              : _Sections(
                  item: item,
                  now: now,
                  onView: ({required now}) => _view(context, now: now),
                ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, now == null ? 0 : 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, dot) in dots.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      NoteDotMark(number: i + 1),
                      const SizedBox(width: 12),
                      Expanded(child: Text(dot.text, style: style)),
                    ],
                  ),
                ),
              for (final point in item.points)
                NoteBullet(
                  point,
                  style: style,
                  // In line with the numbers above.
                  width: dots.isEmpty ? 20 : 36,
                  center: dots.isNotEmpty,
                ),
              if (destination != null || now != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    if (destination != null)
                      FilledButton.tonal(
                        style: AppTheme.tonalButton(context),
                        onPressed: () {
                          AnalyticsService.instance.noteItemOpened(item.open!);
                          destination.open(context);
                        },
                        child: Text('Go to ${destination.name}'),
                      ),
                    if (now != null)
                      TextButton.icon(
                        icon: Icon(
                          item.before == null
                              ? Icons.fullscreen
                              : Icons.compare,
                          size: 20,
                        ),
                        label: Text(
                          item.before == null ? 'Look closer' : 'Compare',
                        ),
                        // The old one first, so the switch shows the change.
                        onPressed: () =>
                            _view(context, now: item.before == null),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A line with a bullet before it.
class NoteBullet extends StatelessWidget {
  final String text;
  final TextStyle? style;

  /// From the edge to the text.
  final double width;

  /// The bullet's; the text's when null.
  final Color? color;

  /// Whether the bullet sits in the middle of the first 24 pixels, under a
  /// column of numbers, rather than at the edge.
  final bool center;

  const NoteBullet(
    this.text, {
    super.key,
    this.style,
    this.width = 20,
    this.color,
    this.center = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.only(left: center ? 9 : 0),
            child: SizedBox(
              width: width - (center ? 9 : 0),
              child: Text('•', style: style?.copyWith(color: color)),
            ),
          ),
        ),
        Expanded(child: Text(text, style: style)),
      ],
    ),
  );
}

/// A picture that opens at full size.
class _Tappable extends StatelessWidget {
  final bool now;
  final void Function({required bool now}) onView;
  final Widget child;

  const _Tappable({
    required this.now,
    required this.onView,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: now ? 'Look closer' : 'Look closer at how it was',
    child: GestureDetector(
      onTap: () => onView(now: now),
      child: child,
    ),
  );
}

/// Whole screens in phones: the old one back and faded, the new one larger and
/// in front, or alone in the middle. They run off the edge, unless the new one
/// has numbers on it, which have to be seen.
class _Phones extends StatelessWidget {
  final NoteItem item;
  final NotePicture now;
  final void Function({required bool now}) onView;

  const _Phones({required this.item, required this.now, required this.onView});

  @override
  Widget build(BuildContext context) {
    final before = item.before;
    final whole = now.dots.isNotEmpty;
    final up = item.showBottom && !whole;
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth, 480.0);
        final margin = (box.maxWidth - width) / 2;

        Widget phone(
          NotePicture picture, {
          required bool isNow,
          required double size,
        }) => _Tappable(
          now: isNow,
          onView: onView,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            verticalDirection: up
                ? VerticalDirection.up
                : VerticalDirection.down,
            children: [
              if (before != null) ...[
                NoteTag(isNow ? 'Now' : 'Before', muted: !isNow),
                const SizedBox(height: 8),
              ],
              Opacity(
                opacity: isNow ? 1 : 0.6,
                child: PhoneFrame(
                  width: width * size,
                  child: NotePictureView(picture: picture),
                ),
              ),
            ],
          ),
        );

        final left = margin + width * (before == null ? 0.2 : 0.42);
        final inset = width * 0.05;
        final front = phone(
          now,
          isNow: true,
          size: before == null ? 0.6 : 0.53,
        );
        return Container(
          height: whole ? null : width * 0.92,
          color: noteStageColor(context),
          child: Stack(
            children: [
              if (before != null)
                Positioned(
                  left: margin + width * 0.05,
                  top: up ? null : width * 0.13,
                  bottom: up ? width * 0.13 : null,
                  child: phone(before, isNow: false, size: 0.4),
                ),
              if (whole)
                Padding(
                  padding: EdgeInsets.fromLTRB(left, inset, 0, inset),
                  child: front,
                )
              else
                Positioned(
                  left: left,
                  top: up ? null : inset,
                  bottom: up ? inset : null,
                  child: front,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Part of a screen, whole: across the card, or the old and the new one side
/// by side with the new one larger.
class _Sections extends StatelessWidget {
  final NoteItem item;
  final NotePicture now;
  final void Function({required bool now}) onView;

  const _Sections({
    required this.item,
    required this.now,
    required this.onView,
  });

  @override
  Widget build(BuildContext context) {
    final before = item.before;
    Widget section(NotePicture picture, {required bool isNow}) => LayoutBuilder(
      builder: (context, box) => _Tappable(
        now: isNow,
        onView: onView,
        child: Column(
          children: [
            if (before != null) ...[
              NoteTag(isNow ? 'Now' : 'Before', muted: !isNow),
              const SizedBox(height: 8),
            ],
            FramedPicture(picture: picture, width: math.min(box.maxWidth, 420)),
          ],
        ),
      ),
    );

    return Container(
      color: noteStageColor(context),
      padding: const EdgeInsets.all(16),
      child: before == null
          ? section(now, isNow: true)
          : Row(
              children: [
                Expanded(flex: 3, child: section(before, isNow: false)),
                const SizedBox(width: 12),
                Expanded(flex: 4, child: section(now, isNow: true)),
              ],
            ),
    );
  }
}

/// Which of the two a picture is, on a pill.
class NoteTag extends StatelessWidget {
  final String label;

  /// For what is no longer so.
  final bool muted;

  const NoteTag(this.label, {super.key, this.muted = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: muted ? cs.surfaceContainerHighest : cs.inverseSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelLarge?.copyWith(
          color: muted ? cs.onSurfaceVariant : cs.onInverseSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
