import ActivityKit
import Foundation

/// The reading session as the Lock Screen and the Dynamic Island show it.
///
/// Compiled into both the app, which starts, updates and ends the activity
/// (Runner/ReadingTimerActivity.swift), and the widget extension, which draws
/// it (ReadingTimerLiveActivity.swift). The two must agree on this shape.
///
/// Fields added after the first release are optional, so an activity left
/// running by the previous version still decodes after an update.
@available(iOS 16.1, *)
struct ReadingTimerAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    /// Where the clock would read 0:00 had the session never paused: the
    /// moment it was last sent, less the time read so far. The system counts
    /// up from here by itself, so the clock keeps going with the app asleep.
    var countingFrom: Date

    /// When a sleep countdown will pause the session, so the clock stops
    /// there on its own even if the app is asleep when it does. The activity
    /// goes stale at this moment too, which redraws it as paused.
    var pausesAt: Date?

    /// Seconds read, frozen, while the session is paused. Nil while running.
    var pausedElapsed: Int?

    /// True while paused because a sleep countdown ran out.
    var pausedBySleep: Bool?
  }

  /// The book being read. A session for another book is a new activity.
  var bookId: Int
  var title: String
  var author: String

  /// The reader's accent colour, as Flutter's ARGB.
  var accent: Int

  /// The cover thumbnail's file name in the shared App Group folder, or nil
  /// when the book has none (a tile with a book icon stands in).
  var coverFile: String?
}

/// The App Group the app and the widget extension share, so the extension can
/// read the cover thumbnail the app writes. Listed in both targets'
/// entitlements, and enabled for both App IDs in the developer portal.
enum ReadingTimerShared {
  static let appGroup = "group.com.tyshoe.readstats"

  /// Where cover thumbnails live, or nil if the App Group isn't available
  /// (an unsigned build), in which case the activity shows no cover.
  static var coversFolder: URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent("LiveActivityCovers", isDirectory: true)
  }
}
