import 'dart:math';

import 'package:flutter/material.dart';
import 'package:read_stats/domain/chart_descriptions.dart';
import 'package:read_stats/ui/themes/readable_colors.dart';
import 'package:read_stats/ui/widgets/large_text.dart';
import 'package:read_stats/ui/widgets/reduced_motion.dart';

class RatingSummaryWidget extends StatelessWidget {
  final Map<double, int> ratingData;
  final int selectedYear;
  final String? title;

  /// Called with 1–5 when a bar with books in it is tapped.
  final ValueChanged<int>? onStarTap;

  const RatingSummaryWidget({
    super.key,
    required this.ratingData,
    required this.selectedYear,
    this.title,
    this.onStarTap,
  });

  @override
  Widget build(BuildContext context) {
    final large = hasLargeText(context);
    Map<int, int> histogram = {for (int i = 1; i <= 5; i++) i: 0};
    ratingData.forEach((rating, count) {
      int star = rating.round().clamp(1, 5);
      histogram[star] = (histogram[star] ?? 0) + count;
    });

    final totalRatings = histogram.values.fold(0, (a, b) => a + b);
    final maxCount = histogram.values.isEmpty ? 0 : histogram.values.reduce(max);

    final avgRating = totalRatings > 0
        ? (ratingData.entries.map((e) => e.key * e.value).reduce((a, b) => a + b) / totalRatings)
        : 0.0;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null) ...[
              Text(
                title!,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 12),
            ],
            Flex(
              direction: large ? Axis.vertical : Axis.horizontal,
              mainAxisSize: large ? MainAxisSize.min : MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Left (above, with large text): overall summary
                SizedBox(
                  width: large ? null : 70,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        avgRating.toStringAsFixed(1),
                        semanticsLabel:
                            '${avgRating.toStringAsFixed(1)} stars on average',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const Icon(Icons.star_rounded, size: 24, color: Color(0xFFFBCB04)),
                      const SizedBox(height: 4),
                      Text(
                        '$totalRatings ${totalRatings == 1 ? 'rating' : 'ratings'}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.mutedText,
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 16, height: 16),

                // Right: distribution bars
                Flexible(
                  flex: large ? 0 : 1,
                  fit: large ? FlexFit.loose : FlexFit.tight,
                  child: Column(
                    children: List.generate(5, (i) {
                      final star = 5 - i;
                      final count = histogram[star] ?? 0;
                      final percent = maxCount > 0 ? count / maxCount : 0.0;
                      final pct = totalRatings > 0 ? (count / totalRatings * 100).round() : 0;

                      final row = Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            SizedBox(
                              width: growWithText(context, 16),
                              child: Text(
                                '$star',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Stack(
                                children: [
                                  Container(
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.inverseSurface.withAlpha(51),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(begin: 0, end: percent),
                                    duration: motionDuration(
                                      context,
                                      const Duration(milliseconds: 400),
                                    ),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, value, _) => FractionallySizedBox(
                                      widthFactor: value,
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        height: 16,
                                        decoration: BoxDecoration(
                                          color: Theme.of(context).primaryColor,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: growWithText(context, 52),
                              child: Text(
                                '$count ($pct%)',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.mutedText,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      );
                      // A bar opens the books behind it.
                      final opens = onStarTap != null && count > 0;
                      return Semantics(
                        container: true,
                        button: opens,
                        label:
                            '${spokenCount(star, 'star')}, '
                            '${spokenCount(count, 'book')}, $pct%',
                        onTap: opens ? () => onStarTap!(star) : null,
                        excludeSemantics: true,
                        child: !opens
                            ? row
                            : InkWell(
                                onTap: () => onStarTap!(star),
                                borderRadius: BorderRadius.circular(6),
                                child: row,
                              ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
