import 'package:flutter/widgets.dart';

/// Whether the reader has asked their phone for less motion.
///
/// Each platform says so its own way: Android's Remove animations arrives as
/// `disableAnimations`, iPhone's Reduce Motion as `reduceMotion`. Flutter
/// hurries its own animations along for the first but does nothing about the
/// second, so anything here that moves or scales has to ask. Short fades and
/// colour changes can stay as they are.
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    MediaQuery.reduceMotionOf(context);

/// How long something that moves should take: [full], or no time to speak of
/// with reduced motion. It still runs, so the end state and `onEnd` arrive as
/// usual, and it isn't zero because scrolling refuses that.
Duration motionDuration(BuildContext context, Duration full) =>
    reduceMotionOf(context) ? const Duration(milliseconds: 1) : full;
