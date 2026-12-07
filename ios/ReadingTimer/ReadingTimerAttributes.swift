import ActivityKit
import Foundation

/// The reading session as the Lock Screen and the Dynamic Island show it.
///
/// Compiled into both the app, which starts, updates and ends the activity
/// (Runner/ReadingTimerActivity.swift), and the widget extension, which draws
/// it (ReadingTimerLiveActivity.swift). The two must agree on this shape.
///
/// No App Group is needed: everything the views draw travels in here.
@available(iOS 16.1, *)
struct ReadingTimerAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    /// Where the clock would read 0:00 had the session never paused: the
    /// moment it was last sent, less the time read so far. The system counts
    /// up from here by itself, so the clock keeps going with the app asleep.
    var countingFrom: Date

    /// When a sleep countdown will pause the session, so the clock stops
    /// there on its own even if the app is asleep when it does.
    var pausesAt: Date?

    /// Seconds read, frozen, while the session is paused. Nil while running.
    var pausedElapsed: Int?
  }

  /// The book being read. A session for another book is a new activity.
  var bookId: Int
  var title: String
  var author: String

  /// The reader's accent colour, as Flutter's ARGB.
  var accent: Int
}
