import 'package:flutter/material.dart';
import 'package:read_stats/domain/seasons.dart';

/// A season's icon on a small disc of its colour, for the corner of a
/// seasonal medal wherever one shows, so it never reads as the lifetime
/// medal of the same name. Ringed in [cutout] — the colour behind the medal —
/// so it sits cut out of the medal under it; grey once [muted].
class SeasonMark extends StatelessWidget {
  final Season season;
  final double size;
  final bool muted;

  /// What the mark sits on; the surface unless given.
  final Color? cutout;

  const SeasonMark({
    super.key,
    required this.season,
    required this.size,
    this.muted = false,
    this.cutout,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = muted ? cs.onSurfaceVariant : season.color;
    final behind = cutout ?? cs.surface;
    return Tooltip(
      message: season.name,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.alphaBlend(color.withValues(alpha: 0.22), behind),
          border: Border.all(color: behind, width: size * 0.1),
        ),
        child: Icon(season.icon, size: size * 0.56, color: color),
      ),
    );
  }
}
