import ActivityKit
import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// The widget extension: only the reading session's Live Activity, on the
/// Lock Screen and in the Dynamic Island. Tapping it opens the app; on iOS 17
/// its buttons pause, resume and finish the session (ReadingTimerIntents).
///
/// Laid out like the app's timer card: cover, title and author, the clock in a
/// fixed column on the right, then Pause or Resume beside Finish. Paused dims
/// the cover and title and greys the clock, and Resume turns solid.
@main
struct ReadingTimerBundle: WidgetBundle {
  var body: some Widget {
    ReadingTimerLiveActivity()
  }
}

/// Secondary text on the activity's dark background.
private let dim = Color.white.opacity(0.6)

struct ReadingTimerLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: ReadingTimerAttributes.self) { context in
      LockScreenView(model: SessionModel(context))
        .activityBackgroundTint(Color.black.opacity(0.85))
        .activitySystemActionForegroundColor(.white)
    } dynamicIsland: { context in
      let model = SessionModel(context)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          CoverView(model: model, width: 40, height: 60)
            .padding(.leading, 4)
        }
        DynamicIslandExpandedRegion(.center) {
          TitleBlock(model: model)
        }
        DynamicIslandExpandedRegion(.trailing) {
          ClockColumn(model: model, width: 100)
            .padding(.trailing, 4)
        }
        DynamicIslandExpandedRegion(.bottom) {
          ControlsRow(model: model)
            .padding(.top, 6)
        }
      } compactLeading: {
        AppLogo(paused: model.paused)
      } compactTrailing: {
        CompactClock(model: model)
      } minimal: {
        ZStack(alignment: .bottomTrailing) {
          AppLogo(paused: model.paused)
          if model.paused {
            Image(systemName: "pause.fill")
              .font(.system(size: 6, weight: .bold))
              .foregroundStyle(.white)
              .frame(width: 12, height: 12)
              .background(Circle().fill(Color(white: 0.23)))
              .offset(x: 3, y: 3)
          }
        }
      }
      .keylineTint(model.accent)
    }
  }
}

/// Everything the views need, worked out once per render.
private struct SessionModel {
  let title: String
  let author: String
  let accent: Color
  let cover: UIImage?
  let state: ReadingTimerAttributes.ContentState
  /// Paused by the reader, by the app, or by a sleep countdown that has run
  /// out while the app was asleep (the activity went stale at that moment).
  let paused: Bool
  let pausedBySleep: Bool

  init(_ context: ActivityViewContext<ReadingTimerAttributes>) {
    let now = Date()
    var stale = false
    if #available(iOS 16.2, *) { stale = context.isStale }
    let state = context.state
    title = context.attributes.title
    author = context.attributes.author
    accent = Color(argb: context.attributes.accent)
    cover = Self.loadCover(context.attributes.coverFile)
    self.state = state
    pausedBySleep = state.sleptBy(now) || (stale && state.pausesAt != nil)
    paused = state.isPaused(at: now) || pausedBySleep
  }

  /// Seconds to show while paused (held at a sleep countdown's end).
  var frozenSeconds: Int { state.elapsed(at: Date()) }

  /// When a running sleep countdown will pause the session.
  var sleepAt: Date? {
    guard !paused, let at = state.pausesAt, at > Date() else { return nil }
    return at
  }

  private static func loadCover(_ file: String?) -> UIImage? {
    guard let file, let folder = ReadingTimerShared.coversFolder else { return nil }
    return UIImage(contentsOfFile: folder.appendingPathComponent(file).path)
  }
}

private struct LockScreenView: View {
  let model: SessionModel

  var body: some View {
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        CoverView(model: model, width: 48, height: 72)
        TitleBlock(model: model)
        ClockColumn(model: model, width: 104)
      }
      ControlsRow(model: model)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
  }
}

/// The book's cover, or an accent tile with a book when it has none.
private struct CoverView: View {
  let model: SessionModel
  let width: CGFloat
  let height: CGFloat

  var body: some View {
    Group {
      if let cover = model.cover {
        Image(uiImage: cover)
          .resizable()
          .scaledToFill()
          .frame(width: width, height: height)
          .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
      } else {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .fill(model.accent.opacity(0.22))
          .overlay(
            Image(systemName: "book.fill")
              .font(.system(size: width * 0.42))
              .foregroundStyle(model.accent)
          )
          .frame(width: width, height: height)
      }
    }
    .opacity(model.paused ? 0.55 : 1)
  }
}

private struct TitleBlock: View {
  let model: SessionModel

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(model.title)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(model.paused ? Color.white.opacity(0.7) : .white)
        .lineLimit(2)
      if !model.author.isEmpty {
        Text(model.author)
          .font(.system(size: 13))
          .foregroundStyle(dim)
          .lineLimit(1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// The clock in a fixed-width column, so nothing moves as it ticks, pauses or
/// passes an hour. A line under it shows only while a sleep countdown is set
/// or has paused the session.
private struct ClockColumn: View {
  let model: SessionModel
  let width: CGFloat

  var body: some View {
    VStack(alignment: .trailing, spacing: 1) {
      SessionClock(model: model)
        .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
        .foregroundStyle(model.paused ? dim : .white)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
      if let sleepAt = model.sleepAt {
        // The range's start is never after its end, which would crash.
        (Text(Image(systemName: "moon.fill")) + Text(" ")
          + Text(timerInterval: min(Date(), sleepAt)...sleepAt, countsDown: true)
          + Text(" left"))
          .font(.system(size: 12, weight: .semibold).monospacedDigit())
          .foregroundStyle(model.accent)
          .lineLimit(1)
          .multilineTextAlignment(.trailing)
      } else if model.pausedBySleep {
        (Text(Image(systemName: "moon.fill")) + Text(" Sleep timer"))
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(dim)
          .lineLimit(1)
      }
    }
    .frame(width: width, alignment: .trailing)
  }
}

/// The compact island's clock: a pause mark beside it while paused.
private struct CompactClock: View {
  let model: SessionModel

  var body: some View {
    HStack(spacing: 4) {
      if model.paused {
        Image(systemName: "pause.fill")
          .font(.system(size: 11, weight: .bold))
      }
      // A timer's text takes all the width it's offered, so it gets a fixed
      // one: room for 1:02:03, right-aligned against the island's edge.
      SessionClock(model: model)
        .font(.system(size: 15, weight: .semibold).monospacedDigit())
        .multilineTextAlignment(.trailing)
        .frame(width: 62, alignment: .trailing)
    }
    .foregroundStyle(model.paused ? dim : model.accent)
  }
}

/// Pause (soft) or Resume (solid) beside Finish, as on the app's timer card.
/// Buttons in a Live Activity need iOS 17; on iOS 16 the card has none.
private struct ControlsRow: View {
  let model: SessionModel

  var body: some View {
    if #available(iOS 17.0, *) {
      HStack(spacing: 10) {
        if model.paused {
          Button(intent: ResumeReadingIntent()) {
            ControlLabel(title: "Resume", icon: "play.fill")
              .foregroundStyle(.white)
              .background(Capsule().fill(model.accent))
          }
          .buttonStyle(.plain)
        } else {
          Button(intent: PauseReadingIntent()) {
            ControlLabel(title: "Pause", icon: "pause.fill")
              .foregroundStyle(model.accent)
              .background(Capsule().fill(model.accent.opacity(0.22)))
          }
          .buttonStyle(.plain)
        }
        Button(intent: FinishReadingIntent()) {
          ControlLabel(title: "Finish", icon: "flag.fill")
            .foregroundStyle(.white)
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(.plain)
      }
    }
  }
}

private struct ControlLabel: View {
  let title: String
  let icon: String

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: icon)
      Text(title)
    }
    .font(.system(size: 15, weight: .semibold))
    .frame(maxWidth: .infinity, minHeight: 40)
    .contentShape(Capsule())
  }
}

/// The ReadStats icon, dimmed while paused.
private struct AppLogo: View {
  let paused: Bool

  var body: some View {
    Image("AppLogo")
      .resizable()
      .frame(width: 22, height: 22)
      .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
      .opacity(paused ? 0.5 : 1)
  }
}

/// The session's time: counted by the system while running, so it ticks with
/// the app asleep, and stopping by itself at a sleep countdown; written out
/// while paused.
private struct SessionClock: View {
  let model: SessionModel

  var body: some View {
    if model.paused {
      Text(Self.format(model.frozenSeconds))
    } else {
      // A range whose end is before its start would crash, so the end is
      // never earlier than the start.
      let state = model.state
      let end = max(state.pausesAt ?? Date.distantFuture, state.countingFrom)
      Text(timerInterval: state.countingFrom...end, countsDown: false)
    }
  }

  /// 4:05, or 1:02:03 past an hour — as the system's own timer writes it.
  static func format(_ seconds: Int) -> String {
    let s = max(seconds, 0)
    let h = s / 3600
    let m = (s % 3600) / 60
    let sec = s % 60
    return h > 0
      ? String(format: "%d:%02d:%02d", h, m, sec)
      : String(format: "%d:%02d", m, sec)
  }
}

extension Color {
  /// A colour from Flutter's ARGB integer.
  init(argb: Int) {
    self.init(
      .sRGB,
      red: Double((argb >> 16) & 0xFF) / 255,
      green: Double((argb >> 8) & 0xFF) / 255,
      blue: Double(argb & 0xFF) / 255,
      opacity: 1
    )
  }
}
