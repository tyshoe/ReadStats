import ActivityKit
import Flutter
import Foundation
import ImageIO
import UIKit

/// Shows the running reading session as a Live Activity: on the Lock Screen,
/// and in the Dynamic Island on iPhones that have one. Driven from Dart by
/// LiveActivityService, which calls `show` when the session starts, pauses or
/// resumes and `end` when it's finished.
///
/// The activity's buttons come back the other way: ReadingTimerControl hands
/// each tap to Dart as an `action` call, and Dart collects one that arrived
/// before it was listening with `takeAction`.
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
        ReadingTimerActivity.show(call.arguments as? [String: Any] ?? [:], result)
      case "end":
        ReadingTimerActivity.endAll()
        result(nil)
      case "takeAction":
        let pending = UserDefaults.standard.dictionary(forKey: ReadingTimerControl.pendingKey)
        UserDefaults.standard.removeObject(forKey: ReadingTimerControl.pendingKey)
        result(pending)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let channel = self.channel
    ReadingTimerControl.handler = { action, at in
      await withCheckedContinuation { continuation in
        DispatchQueue.main.async {
          // Answered once: by Dart, or as not taken if it hasn't replied in a
          // few seconds (Flutter still starting), so the intent never hangs.
          // The action stays pending for Dart to collect with takeAction.
          var answered = false
          let answer = { (taken: Bool) in
            guard !answered else { return }
            answered = true
            continuation.resume(returning: taken)
          }
          channel.invokeMethod(
            "action",
            arguments: ["action": action.rawValue, "atMs": at.timeIntervalSince1970 * 1000]
          ) { reply in
            answer((reply as? Bool) == true)
          }
          DispatchQueue.main.asyncAfter(deadline: .now() + 5) { answer(false) }
        }
      }
    }
  }
}

@available(iOS 16.2, *)
enum ReadingTimerActivity {
  /// Starts the activity, or updates the one already showing this book.
  /// Answers "started", "updated", or false when it can't be shown.
  static func show(_ args: [String: Any], _ result: @escaping FlutterResult) {
    guard ActivityAuthorizationInfo().areActivitiesEnabled,
      let bookId = (args["bookId"] as? NSNumber)?.intValue
    else {
      result(false)
      return
    }

    let now = Date()
    let elapsedMs = (args["elapsedMs"] as? NSNumber)?.doubleValue ?? 0
    let running = args["running"] as? Bool ?? true
    let sleepInMs = (args["sleepInMs"] as? NSNumber)?.doubleValue
    let pausesAt = running ? sleepInMs.map { now.addingTimeInterval($0 / 1000) } : nil
    let state = ReadingTimerAttributes.ContentState(
      countingFrom: now.addingTimeInterval(-elapsedMs / 1000),
      pausesAt: pausesAt,
      pausedElapsed: running ? nil : Int(elapsedMs / 1000),
      pausedBySleep: running ? nil : (args["pausedBySleep"] as? Bool ?? false)
    )
    // Stale once a sleep countdown runs out, which redraws the activity as
    // paused even if the app is asleep and can't send the change itself.
    let content = ActivityContent(state: state, staleDate: pausesAt)

    let existing = Activity<ReadingTimerAttributes>.activities
    if let same = existing.first(where: { $0.attributes.bookId == bookId }) {
      for other in existing where other.id != same.id {
        Task { await other.end(nil, dismissalPolicy: .immediate) }
      }
      Task { await same.update(content) }
      result("updated")
      return
    }
    // Another book's session: its title can't change, so it makes way.
    for other in existing {
      Task { await other.end(nil, dismissalPolicy: .immediate) }
    }

    let coverPath = args["coverPath"] as? String
    // The cover is shrunk off the main thread; only then can the activity,
    // which names the thumbnail, be requested.
    DispatchQueue.global(qos: .userInitiated).async {
      let coverFile = coverPath.flatMap {
        ReadingTimerActivity.saveCover(from: $0, bookId: bookId)
      }
      DispatchQueue.main.async {
        let attributes = ReadingTimerAttributes(
          bookId: bookId,
          title: args["title"] as? String ?? "",
          author: args["author"] as? String ?? "",
          accent: (args["accent"] as? NSNumber)?.intValue ?? 0xFF2196F3,
          coverFile: coverFile
        )
        do {
          _ = try Activity<ReadingTimerAttributes>.request(
            attributes: attributes, content: content, pushType: nil)
          result("started")
        } catch {
          // Refused, e.g. while the app is in the background or too many are
          // running. The session itself carries on regardless.
          result(false)
        }
      }
    }
  }

  static func endAll() {
    for activity in Activity<ReadingTimerAttributes>.activities {
      Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
  }

  /// Writes a small copy of the cover into the App Group folder the widget
  /// extension reads, replacing the last session's, and returns its name.
  /// 216 px on the long side is the Lock Screen's 72 pt cover at 3x, so the
  /// widget never decodes a full-size image. Nil when there's no App Group
  /// (an unsigned build) or the file can't be read; the activity then shows
  /// the book tile instead.
  private static func saveCover(from path: String, bookId: Int) -> String? {
    guard let folder = ReadingTimerShared.coversFolder,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)
    else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 216,
    ]
    guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
      let data = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.8)
    else { return nil }

    let files = FileManager.default
    try? files.createDirectory(at: folder, withIntermediateDirectories: true)
    for old in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
      try? files.removeItem(at: old)
    }
    // A fresh name each time, so a changed cover is never a cached one.
    let name = "cover-\(bookId)-\(Int(Date().timeIntervalSince1970)).jpg"
    do {
      try data.write(to: folder.appendingPathComponent(name), options: .atomic)
      return name
    } catch {
      return nil
    }
  }
}
