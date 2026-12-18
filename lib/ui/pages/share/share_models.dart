import 'package:flutter/material.dart';
import 'package:read_stats/ui/pages/share/share_look.dart';

/// The shape of the image. Sizes are in layout units and drawn at 3×, so a
/// story comes out 1080×1920 and a post 1080×1350 on every phone.
enum ShareFormat {
  story('Story', Size(360, 640), EdgeInsets.fromLTRB(26, 76, 26, 92)),
  post('Post', Size(360, 450), EdgeInsets.fromLTRB(26, 26, 26, 20)),

  /// No frame and nothing behind it: cropped to the card, to place over a
  /// photo. Its height follows its content.
  sticker('Sticker', Size(332, 440), EdgeInsets.all(10));

  const ShareFormat(this.label, this.size, this.padding);

  final String label;
  final Size size;

  /// Room kept clear round the card. A story's is where Instagram and others
  /// draw the profile row and the reply bar.
  final EdgeInsets padding;

  bool get isSticker => this == sticker;
}

/// A part of a card the reader can turn off. Each card names the ones it has.
enum ShareDetail {
  title('Title'),

  /// A poster's, kept apart: its cover often has the title on show already,
  /// which says nothing about the other cards.
  posterTitle('Title'),
  rating('Rating'),
  dates('Dates'),
  numbers('Numbers'),
  info('Book info'),
  pace('Pace'),
  headline('Headline');

  const ShareDetail(this.label);

  final String label;
}

/// Everything a card needs to draw itself.
class ShareEnv {
  final ShareFormat format;
  final ShareLook look;
  final Set<ShareDetail> hidden;

  /// The room there is. A card may take less height; one that would take more
  /// is scaled down to fit.
  final Size box;

  const ShareEnv({
    required this.format,
    required this.look,
    required this.hidden,
    required this.box,
  });

  bool shows(ShareDetail detail) => !hidden.contains(detail);
}

/// One design the reader can swipe to.
class ShareCard {
  /// For analytics: a fixed word.
  final String id;

  /// On the tab under the preview.
  final String label;

  final Widget Function(BuildContext context, ShareEnv env) builder;

  final Set<ShareFormat> formats;

  /// What can be turned off on this card, in the order offered.
  final List<ShareDetail> details;

  /// The card paints its whole frame itself — a yearly recap slide, a poster.
  /// It gets no background, padding or mark, though it may take its colors
  /// from the look. Backgrounds aren't offered when every card is one.
  final bool ownFrame;

  /// An edit this card alone offers, beside its details.
  final ShareCardAction? action;

  const ShareCard({
    required this.id,
    required this.label,
    required this.builder,
    this.formats = const {
      ShareFormat.story,
      ShareFormat.post,
      ShareFormat.sticker,
    },
    this.details = const [],
    this.ownFrame = false,
    this.action,
  });
}

class ShareCardAction {
  final String label;
  final IconData icon;

  /// Changes whatever the card reads; the page redraws it afterwards.
  final Future<void> Function(BuildContext context) run;

  const ShareCardAction({
    required this.label,
    required this.icon,
    required this.run,
  });
}

/// One thing to share: its cards, best first, and what goes with the image.
class ShareRequest {
  /// For analytics: a fixed word. See `AnalyticsService.shared`.
  final String content;

  /// File name for the image, without a timestamp or extension.
  final String fileName;

  /// Sent beside the image, where the app takes text.
  final String text;

  final List<ShareCard> cards;
  final int initialCard;

  /// The cover the backgrounds are drawn from. Without one they come from
  /// [seed].
  final String? coverPath;

  /// Usually the app's accent.
  final Color seed;

  /// For analytics: where the page was opened from, when that matters. See
  /// `AnalyticsService.shared`.
  final String? source;

  const ShareRequest({
    required this.content,
    required this.fileName,
    required this.text,
    required this.cards,
    required this.seed,
    this.coverPath,
    this.initialCard = 0,
    this.source,
  });
}
