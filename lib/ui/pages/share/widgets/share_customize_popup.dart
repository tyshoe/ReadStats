import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

/// What to leave off the image, raised from the button at [anchorKey]: small,
/// with nothing dimmed behind it, so the image is seen changing above it.
///
/// [builder] gets a callback that redraws the popup, for after a change.
Future<void> showShareCustomizePopup({
  required BuildContext context,
  required GlobalKey anchorKey,
  required Widget Function(BuildContext context, VoidCallback refresh) builder,
}) async {
  final box = anchorKey.currentContext?.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (box == null || overlay == null) return;

  final cs = Theme.of(context).colorScheme;
  final anchor = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  final right = math.max(8.0, overlay.size.width - anchor.right);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogContext, animation, _) => Stack(
      children: [
        Positioned(
          bottom: overlay.size.height - anchor.top + 4,
          right: right,
          child: FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale:
                  Tween<double>(
                    begin: reduceMotionOf(dialogContext) ? 1 : 0.9,
                    end: 1,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
              alignment: Alignment.bottomRight,
              child: Material(
                color: cs.surfaceContainerHigh,
                elevation: 12,
                shadowColor: Colors.black.withValues(alpha: 0.35),
                surfaceTintColor: Colors.transparent,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: math.min(300, overlay.size.width - right - 8),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: StatefulBuilder(
                    builder: (context, setPopup) =>
                        builder(context, () => setPopup(() {})),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
