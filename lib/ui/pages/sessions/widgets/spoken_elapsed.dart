import 'package:read_stats/domain/chart_descriptions.dart';

/// A running clock as a screen reader has it: "12 minutes", where the screen
/// has "12:34". Without the seconds, so what is read changes once a minute
/// and not while it is being said.
String spokenElapsed(Duration time) =>
    time.inMinutes < 1 ? 'Less than a minute' : spokenMinutes(time.inMinutes);
