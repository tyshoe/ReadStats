import 'package:flutter/material.dart';

/// One part of a [SegmentBar]: how many, in what colour, called what.
typedef Segment = ({int count, Color color, String label});

/// A rounded bar split into coloured parts by count, with an optional
/// legend beneath ("● 12 complete  ● 30 nearly complete"). Empty parts are
/// left out of both.
class SegmentBar extends StatelessWidget {
  final List<Segment> segments;
  final bool legend;
  final double height;

  const SegmentBar({
    super.key,
    required this.segments,
    this.legend = true,
    this.height = 10,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shown = [
      for (final s in segments)
        if (s.count > 0) s,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(height / 2),
          child: SizedBox(
            height: height,
            child: Row(
              children: [
                for (final (i, s) in shown.indexed) ...[
                  // A hairline between parts, so neighbours of similar
                  // colour still read as two.
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: s.count,
                    child: ColoredBox(color: s.color),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (legend) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final s in shown)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: s.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${s.count} ',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: s.label),
                        ],
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}
