import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:read_stats/domain/wrapped_story.dart';
import 'package:read_stats/ui/pages/share/share_models.dart';
import 'package:read_stats/ui/pages/share/share_page.dart';
import 'package:read_stats/ui/pages/wrapped/slides/wrapped_slide_view.dart';

/// How far the ReadStats mark sits above a story's foot: about 16% of it.
const double _kBrandLift = 104;

/// Opens the share page on [slide], with the year's other shareable slides a
/// swipe away.
///
/// Each is drawn by the same widget the player uses, with its entrance
/// complete, its backdrop still, and the ReadStats mark beneath it — so what
/// is posted is exactly what the reader just saw.
Future<void> openWrappedShare(
  BuildContext context, {
  required WrappedStory story,
  required WrappedSlide slide,
}) {
  final slides = [
    for (final s in story.slides)
      if (s.isShareable) s,
  ];
  final year = story.wrapped.year;

  return openSharePage(
    context,
    ShareRequest(
      content: 'wrapped',
      fileName: 'recap_$year',
      text: 'My $year in reading.',
      seed: Theme.of(context).colorScheme.primary,
      initialCard: math.max(0, slides.indexOf(slide)),
      cards: [
        for (final s in slides)
          ShareCard(
            id: s.name,
            label: s.label,
            ownFrame: true,
            formats: {
              ShareFormat.story,
              // These two fill a story; a post is too short for them.
              if (s != WrappedSlide.byRating && s != WrappedSlide.discoveries)
                ShareFormat.post,
            },
            builder: (_, env) => WrappedSlideView(
              slide: s,
              env: SlideEnv(
                story: story,
                entrance: kAlwaysCompleteAnimation,
                ambient: const AlwaysStoppedAnimation(0.15),
                insets: _insets(s, env.format),
                shareMode: true,
              ),
            ),
          ),
      ],
    ),
  );
}

/// In a story the mark sits on the bottom inset, which keeps it out of the
/// strip feeds crop off a 9:16 image (about 15% at each end) and clear of the
/// reply bar. The summary card carries its own mark, so it gets the same room
/// at both ends and sits centered. A post is shown whole.
EdgeInsets _insets(WrappedSlide slide, ShareFormat format) {
  final finale = slide == WrappedSlide.finale;
  if (format == ShareFormat.post) {
    return finale
        ? const EdgeInsets.symmetric(vertical: 18)
        : const EdgeInsets.fromLTRB(0, 18, 0, 18);
  }
  return finale
      ? const EdgeInsets.symmetric(vertical: 70)
      : const EdgeInsets.fromLTRB(0, 36, 0, _kBrandLift);
}
