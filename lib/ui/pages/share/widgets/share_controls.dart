import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';
import 'package:read_stats/ui/widgets/tap_area.dart';

/// Story, Post or Sticker, in the page's bar. Like the rest of the page's
/// controls it is gray: the image is what has color here.
class ShareFormatPicker extends StatelessWidget {
  /// The formats any card here comes in, and the ones this card does: the
  /// rest stay in place, grayed out, so the picker holds still on a swipe.
  final Set<ShareFormat> offered;
  final Set<ShareFormat> available;
  final ShareFormat selected;
  final ValueChanged<ShareFormat> onSelected;

  const ShareFormatPicker({
    super.key,
    required this.offered,
    required this.available,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    if (offered.length < 2) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Stack(
        children: [
          // Drawn shorter than the names' tap areas, which reach past it.
          Positioned.fill(
            top: 5,
            bottom: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final f in ShareFormat.values)
                  if (offered.contains(f))
                    TapArea(
                      child: Semantics(
                        button: true,
                        enabled: available.contains(f),
                        selected: f == selected,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: available.contains(f)
                              ? () => onSelected(f)
                              : null,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: f == selected
                                  ? cs.onSurface
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: Text(
                              f.label,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                                color: f == selected
                                    ? cs.surface
                                    : cs.onSurface.withValues(
                                        alpha: available.contains(f)
                                            ? 0.82
                                            : 0.4,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The designs by name, under the preview: where you are in them and a way to
/// jump, in place of dots.
class ShareCardTabs extends StatefulWidget {
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  const ShareCardTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  @override
  State<ShareCardTabs> createState() => _ShareCardTabsState();
}

class _ShareCardTabsState extends State<ShareCardTabs> {
  late final List<GlobalKey> _keys = [
    for (final _ in widget.labels) GlobalKey(),
  ];

  @override
  void initState() {
    super.initState();
    _reveal(Duration.zero);
  }

  @override
  void didUpdateWidget(ShareCardTabs old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      _reveal(motionDuration(context, const Duration(milliseconds: 200)));
    }
  }

  /// Brings the selected tab into view: a swipe, or where the page opened,
  /// can be on one past the edge.
  void _reveal(Duration duration) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tab = _keys[widget.selected].currentContext;
      if (!mounted || tab == null) return;
      Scrollable.ensureVisible(tab, alignment: 0.5, duration: duration);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _CenteredScroll(
      height: kMinInteractiveDimension,
      children: [
        for (final (i, label) in widget.labels.indexed)
          Semantics(
            key: _keys[i],
            button: true,
            selected: i == widget.selected,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onSelected(i),
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: cs.onSurface.withValues(
                      alpha: i == widget.selected ? 1 : 0,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: i == widget.selected
                          ? cs.surface
                          : cs.onSurface.withValues(alpha: 0.82),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The backgrounds as swatches of themselves, in a row that scrolls when it
/// doesn't fit.
class ShareLookPicker extends StatelessWidget {
  final List<ShareLook> looks;
  final int selected;
  final ValueChanged<int> onSelected;

  const ShareLookPicker({
    super.key,
    required this.looks,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final swatches = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, look) in looks.indexed)
          Tooltip(
            message: look.label,
            child: Semantics(
              button: true,
              selected: i == selected,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 38,
                    height: 38,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: i == selected
                            ? cs.onSurface
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: Container(
                      // So a swatch the page's own color still shows.
                      foregroundDecoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: cs.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                      child: ClipOval(child: _swatch(look)),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: swatches,
    );
  }

  Widget _swatch(ShareLook look) {
    final blur = look.blur;
    if (blur != null) {
      return RawImage(
        image: blur.image,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
      );
    }
    if (look.transparent) {
      return CustomPaint(
        painter: CheckerPainter(base: look.base, square: 6),
        child: Center(
          child: Text(
            'Aa',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 13,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: look.ink,
            ),
          ),
        ),
      );
    }
    return ColoredBox(color: look.base);
  }
}

/// What the card on screen can leave out, and its own edit if it has one.
class ShareDetailChips extends StatelessWidget {
  final ShareCard card;
  final Set<ShareDetail> hidden;
  final ValueChanged<ShareDetail> onToggle;
  final ValueChanged<ShareCardAction> onAction;

  const ShareDetailChips({
    super.key,
    required this.card,
    required this.hidden,
    required this.onToggle,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final action = card.action;

    Widget chip({
      required String label,
      required IconData? icon,
      required bool on,
      required VoidCallback onTap,
      bool? selected,
    }) => TapArea(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: on ? cs.secondaryContainer : Colors.transparent,
          shape: StadiumBorder(
            side: BorderSide(color: on ? cs.secondary : cs.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 15, color: cs.onSecondaryContainer),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: on ? cs.onSecondaryContainer : cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [
        if (action != null)
          chip(
            label: action.label,
            icon: action.icon,
            on: true,
            onTap: () => onAction(action),
          ),
        for (final d in card.details)
          chip(
            label: d.label,
            icon: hidden.contains(d) ? null : Icons.check_rounded,
            on: !hidden.contains(d),
            selected: !hidden.contains(d),
            onTap: () => onToggle(d),
          ),
      ],
    );
  }
}

/// A row that is centered when it fits and scrolls when it doesn't.
class _CenteredScroll extends StatelessWidget {
  final double height;
  final List<Widget> children;

  const _CenteredScroll({required this.height, required this.children});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: box.maxWidth,
              minHeight: height,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The squares that stand for "nothing here", in a shade the sticker's own
/// text reads on — a white sticker on white squares would show nothing.
class CheckerPainter extends CustomPainter {
  final Color base;
  final double square;

  const CheckerPainter({required this.base, this.square = 12});

  @override
  void paint(Canvas canvas, Size size) {
    final dark = base.computeLuminance() < 0.5;
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final other = Paint()
      ..color = Color.alphaBlend(
        (dark ? Colors.white : Colors.black).withValues(alpha: 0.07),
        base,
      );
    for (var y = 0; y * square < size.height; y++) {
      for (var x = y % 2; x * square < size.width; x += 2) {
        canvas.drawRect(
          Rect.fromLTWH(
            x * square,
            y * square,
            square,
            square,
          ).intersect(Offset.zero & size),
          other,
        );
      }
    }
  }

  @override
  bool shouldRepaint(CheckerPainter old) =>
      old.base != base || old.square != square;
}
