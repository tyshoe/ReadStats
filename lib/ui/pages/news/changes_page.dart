import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/data/models/app_note.dart';
import 'package:read_stats/data/services/analytics_service.dart';
import 'package:read_stats/ui/pages/news/widgets/note_item_summary.dart';
import 'package:read_stats/ui/pages/news/widgets/note_picture.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/page_frame.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// A note's pictures at full size, a swipe or an arrow apart, to pinch closer.
/// The bar says which note; what each picture is about sits under it, in the
/// words of the row it was opened from, and moves with it.
class ChangesPage extends StatefulWidget {
  final AppNote note;

  /// The one to start at. It has a picture.
  final NoteItem at;

  /// Whether to start on the new screen.
  final bool now;

  const ChangesPage({
    super.key,
    required this.note,
    required this.at,
    required this.now,
  });

  static Route<void> route(
    AppNote note, {
    required NoteItem at,
    required bool now,
  }) => MaterialPageRoute<void>(
    settings: FullWidthPage.settings,
    fullscreenDialog: true,
    builder: (_) => ChangesPage(note: note, at: at, now: now),
  );

  @override
  State<ChangesPage> createState() => _ChangesPageState();
}

class _ChangesPageState extends State<ChangesPage> {
  late final _changes = [
    for (final item in widget.note.items)
      if (item.now != null) item,
  ];
  late int _index = _changes.indexOf(widget.at);
  late final _pages = PageController(initialPage: _index);

  /// The changes turned to their new screen. The others show the old one
  /// first, so the switch shows the change.
  late final _now = <int>{if (widget.now) _index};

  /// Moving a finger looks around a picture that is closer up, instead of
  /// turning to the next.
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.screen('note_changes');
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) => _pages.animateToPage(
    index,
    duration: motionDuration(context, const Duration(milliseconds: 300)),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final count = _changes.length;

    return Scaffold(
      backgroundColor: cs.surfaceContainer,
      appBar: AppBar(
        leading: const CloseButton(),
        titleSpacing: 0,
        centerTitle: false,
        backgroundColor: cs.surfaceContainer,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          widget.note.title,
          maxLines: 2,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          if (count > 1) ...[
            IconButton(
              tooltip: 'Previous picture',
              icon: const Icon(Icons.chevron_left),
              onPressed: _index > 0 ? () => _go(_index - 1) : null,
            ),
            Text(
              '${_index + 1} of $count',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            IconButton(
              tooltip: 'Next picture',
              icon: const Icon(Icons.chevron_right),
              onPressed: _index < count - 1 ? () => _go(_index + 1) : null,
            ),
          ],
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
        // The next one is ready before it is swiped to.
        allowImplicitScrolling: true,
        itemCount: count,
        onPageChanged: (index) => setState(() {
          _index = index;
          _zoomed = false;
        }),
        itemBuilder: (context, index) => _Change(
          change: _changes[index],
          now: _changes[index].before == null || _now.contains(index),
          current: index == _index,
          onChanged: (now) =>
              setState(() => now ? _now.add(index) : _now.remove(index)),
          onZoomed: (zoomed) => setState(() => _zoomed = zoomed),
        ),
      ),
    );
  }
}

/// One picture, and under it what it is about. Where there was one before,
/// the switch puts it in the other's place.
///
/// The two don't slide or fade, on purpose: when they swap at once, what stays
/// the same stays still and the eye goes to what changed.
class _Change extends StatelessWidget {
  final NoteItem change;
  final bool now;

  /// Whether it is the one being looked at.
  final bool current;
  final ValueChanged<bool> onChanged;
  final ValueChanged<bool> onZoomed;

  const _Change({
    required this.change,
    required this.now,
    required this.current,
    required this.onChanged,
    required this.onZoomed,
  });

  @override
  Widget build(BuildContext context) {
    final before = change.before;
    final captions = [?before?.caption, ?change.now!.caption];

    final stage = Column(
      children: [
        Expanded(
          child: GestureDetector(
            // The switch below does the same.
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            onTap: before == null ? null : () => onChanged(!now),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: _Zoom(
                // Back to its size once turned away from.
                key: ValueKey(current),
                onZoomed: onZoomed,
                child: _Pictures(change: change, now: now),
              ),
            ),
          ),
        ),
        if (captions.isEmpty)
          const SizedBox(height: 16)
        else
          Padding(
            padding: const EdgeInsets.all(12),
            // As tall as the longer one, so the picture keeps its size.
            child: IndexedStack(
              alignment: Alignment.center,
              index: now ? captions.length - 1 : 0,
              children: [
                for (final caption in captions)
                  Text(caption, textAlign: TextAlign.center),
              ],
            ),
          ),
      ],
    );

    final about = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: MergeSemantics(child: NoteItemSummary(item: change)),
          ),
        ),
        if (before != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: _Switch(now: now, onChanged: onChanged),
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, box) {
        final color = noteStageColor(context);
        // Beside each other where the screen is wide, to leave the picture
        // its height.
        if (box.maxWidth > box.maxHeight * 1.2) {
          return Row(
            children: [
              Expanded(
                child: ColoredBox(
                  color: color,
                  child: SafeArea(top: false, right: false, child: stage),
                ),
              ),
              SizedBox(
                width: math.min(box.maxWidth * 0.4, 400),
                child: SafeArea(top: false, left: false, child: about),
              ),
            ],
          );
        }
        return Column(
          children: [
            Expanded(
              child: ColoredBox(color: color, child: stage),
            ),
            // Large text scrolls, rather than push the picture out.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.45),
              child: SafeArea(top: false, child: about),
            ),
          ],
        );
      },
    );
  }
}

/// Pinch to look closer. Turning from Before to Now keeps the place.
class _Zoom extends StatefulWidget {
  final ValueChanged<bool> onZoomed;
  final Widget child;

  const _Zoom({super.key, required this.onZoomed, required this.child});

  @override
  State<_Zoom> createState() => _ZoomState();
}

class _ZoomState extends State<_Zoom> {
  final _view = TransformationController();
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _view.addListener(() {
      final zoomed = _view.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed == _zoomed) return;
      setState(() => _zoomed = zoomed);
      widget.onZoomed(zoomed);
    });
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    transformationController: _view,
    minScale: 1,
    maxScale: 4,
    panEnabled: _zoomed,
    child: widget.child,
  );
}

/// The pictures as large as they fit, both held so neither blinks as it
/// comes up.
class _Pictures extends StatelessWidget {
  final NoteItem change;
  final bool now;

  const _Pictures({required this.change, required this.now});

  @override
  Widget build(BuildContext context) {
    // One width for both, from the taller, so what stays the same stays put.
    final after = change.now!;
    final before = change.before ?? after;
    final aspect = math.min(before.aspect, after.aspect);
    return LayoutBuilder(
      builder: (context, box) {
        // The frame is a 44th of the width on each side, and a hairline.
        final byHeight = after.isScreen
            ? box.maxHeight / (42 / 44 / aspect + 2 / 44)
            : box.maxHeight * aspect;
        final width = math.min(byHeight, math.min(box.maxWidth, 560.0));
        return Center(
          child: IndexedStack(
            index: now ? 1 : 0,
            children: [
              FramedPicture(picture: before, width: width),
              FramedPicture(picture: after, width: width),
            ],
          ),
        );
      },
    );
  }
}

/// Before or Now, big enough to flick back and forth without looking.
class _Switch extends StatelessWidget {
  static const height = 56.0;

  final bool now;
  final ValueChanged<bool> onChanged;

  const _Switch({required this.now, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.titleMedium;

    Widget half(String label, {required bool value}) {
      final selected = now == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: selected ? cs.accentFill : Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            animationDuration: Duration.zero,
            child: InkWell(
              onTap: () => onChanged(value),
              child: Center(
                child: Text(
                  label,
                  style: style?.copyWith(
                    color: selected ? cs.onPrimary : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: cs.surface,
      shape: const StadiumBorder(),
      child: Container(
        height: height,
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [half('Before', value: false), half('Now', value: true)],
        ),
      ),
    );
  }
}
