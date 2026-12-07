import ActivityKit
import AppIntents
import Foundation

/// What the Live Activity's buttons ask of the session.
enum ReadingTimerAction: String {
  case pause, resume, finish
}

/// Carries a button tap on the Live Activity to the app's timer.
///
/// Compiled into both targets, but the intents below are LiveActivityIntents,
/// so iOS always runs them in the app's process (waking it in the background
/// if need be), never the widget extension's. Each tap redraws the activity
/// straight away, so the card answers at once, then hands the action to Dart
/// through [handler], which the app sets at launch. The action also waits in
/// UserDefaults until Dart has it, for a tap that launched the app before
/// Flutter was listening; Dart takes it from there when it starts.
enum ReadingTimerControl {
  static let pendingKey = "readingTimerPendingAction"

  /// Set by the app (Runner/ReadingTimerActivity.swift): hands an action and
  /// the moment it was tapped to Dart, and reports whether Dart took it.
  nonisolated(unsafe) static var handler: ((ReadingTimerAction, Date) async -> Bool)?

  @available(iOS 16.2, *)
  static func perform(_ action: ReadingTimerAction) async {
    let now = Date()
    UserDefaults.standard.set(
      ["action": action.rawValue, "atMs": now.timeIntervalSince1970 * 1000],
      forKey: pendingKey)
    await redraw(action, at: now)
    if let handler, await handler(action, now) {
      UserDefaults.standard.removeObject(forKey: pendingKey)
    }
  }

  /// Shows the result of [action] without waiting for the app's timer, which
  /// then sends the same state again (a no-op) or corrects it.
  @available(iOS 16.2, *)
  private static func redraw(_ action: ReadingTimerAction, at now: Date) async {
    for activity in Activity<ReadingTimerAttributes>.activities {
      let state = activity.content.state
      let next: ReadingTimerAttributes.ContentState
      switch action {
      case .pause, .finish:
        // Finish pauses too: the app opens on the save page with the clock held.
        guard state.pausedElapsed == nil else { continue }
        next = .init(
          countingFrom: state.countingFrom,
          pausesAt: nil,
          pausedElapsed: state.elapsed(at: now),
          pausedBySleep: state.sleptBy(now))
      case .resume:
        guard state.isPaused(at: now) else { continue }
        next = .init(
          countingFrom: now.addingTimeInterval(-Double(state.elapsed(at: now))),
          pausesAt: nil,
          pausedElapsed: nil,
          pausedBySleep: nil)
      }
      await activity.update(ActivityContent(state: next, staleDate: nil))
    }
  }
}

@available(iOS 16.1, *)
extension ReadingTimerAttributes.ContentState {
  /// Whether a sleep countdown has stopped the clock by [now], whether or not
  /// the app has caught up with it yet.
  func sleptBy(_ now: Date) -> Bool {
    if pausedElapsed != nil { return pausedBySleep == true }
    return pausesAt.map { $0 <= now } ?? false
  }

  func isPaused(at now: Date) -> Bool {
    pausedElapsed != nil || sleptBy(now)
  }

  /// Whole seconds read by [now].
  func elapsed(at now: Date) -> Int {
    if let seconds = pausedElapsed { return seconds }
    let end = min(now, pausesAt ?? now)
    return max(0, Int(end.timeIntervalSince(countingFrom)))
  }
}

@available(iOS 17.0, *)
struct PauseReadingIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Pause reading"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    await ReadingTimerControl.perform(.pause)
    return .result()
  }
}

@available(iOS 17.0, *)
struct ResumeReadingIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Resume reading"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    await ReadingTimerControl.perform(.resume)
    return .result()
  }
}

/// Pauses the session and opens the app on the page that saves it, where the
/// reader adds pages and notes — the same as Finish on the app's timer.
@available(iOS 17.0, *)
struct FinishReadingIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Finish reading"
  static let isDiscoverable = false
  static let openAppWhenRun = true

  func perform() async throws -> some IntentResult {
    await ReadingTimerControl.perform(.finish)
    return .result()
  }
}
