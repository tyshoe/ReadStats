import ActivityKit
import Flutter
import Foundation

/// Shows the running reading session as a Live Activity: on the Lock Screen,
/// and in the Dynamic Island on iPhones that have one. Driven from Dart by
/// LiveActivityService, which calls `show` when the session starts, pauses or
/// resumes and `end` when it's finished.
///
/// Live Activities need iOS 16.2 for the API used here; on older systems, or
/// with Live Activities switched off for the app in Settings, every call does
/// nothing and returns false. Nothing here throws back into Dart.
final class ReadingTimerActivityChannel {
  private let channel: FlutterMethodChannel

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.tyshoe.readstats/live_activity", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard #available(iOS 16.2, *) else {
        result(false)
        return
      }
      switch call.method {
      case "show":
        result(ReadingTimerActivity.show(call.arguments as? [String: Any] ?? [:]))
      case "end":
        ReadingTimerActivity.endAll()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

@available(iOS 16.2, *)
enum ReadingTimerActivity {
  /// Starts the activity, or updates the one already showing this book.
  /// Returns "started", "updated", or false when it can't be shown.
  static func show(_ args: [String: Any]) -> Any {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
    guard let bookId = (args["bookId"] as? NSNumber)?.intValue else { return false }

    let now = Date()
    let elapsedMs = (args["elapsedMs"] as? NSNumber)?.doubleValue ?? 0
    let running = args["running"] as? Bool ?? true
    let sleepInMs = (args["sleepInMs"] as? NSNumber)?.doubleValue
    let state = ReadingTimerAttributes.ContentState(
      countingFrom: now.addingTimeInterval(-elapsedMs / 1000),
      pausesAt: running ? sleepInMs.map { now.addingTimeInterval($0 / 1000) } : nil,
      pausedElapsed: running ? nil : Int(elapsedMs / 1000)
    )
    let content = ActivityContent(state: state, staleDate: nil)

    let existing = Activity<ReadingTimerAttributes>.activities
    if let same = existing.first(where: { $0.attributes.bookId == bookId }) {
      for other in existing where other.id != same.id {
        Task { await other.end(nil, dismissalPolicy: .immediate) }
      }
      Task { await same.update(content) }
      return "updated"
    }
    // Another book's session: its title can't change, so it makes way.
    for other in existing {
      Task { await other.end(nil, dismissalPolicy: .immediate) }
    }

    let attributes = ReadingTimerAttributes(
      bookId: bookId,
      title: args["title"] as? String ?? "",
      author: args["author"] as? String ?? "",
      accent: (args["accent"] as? NSNumber)?.intValue ?? 0xFF2196F3
    )
    do {
      _ = try Activity<ReadingTimerAttributes>.request(attributes: attributes, content: content, pushType: nil)
      return "started"
    } catch {
      // Refused, e.g. while the app is in the background or too many are
      // running. The session itself carries on regardless.
      return false
    }
  }

  static func endAll() {
    for activity in Activity<ReadingTimerAttributes>.activities {
      Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
  }
}
