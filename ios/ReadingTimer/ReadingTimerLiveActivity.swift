import ActivityKit
import SwiftUI
import WidgetKit

/// The widget extension: only the reading session's Live Activity, on the
/// Lock Screen and in the Dynamic Island. Tapping it opens the app.
@main
struct ReadingTimerBundle: WidgetBundle {
  var body: some Widget {
    ReadingTimerLiveActivity()
  }
}

struct ReadingTimerLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: ReadingTimerAttributes.self) { context in
      LockScreenView(attributes: context.attributes, state: context.state)
    } dynamicIsland: { context in
      let accent = Color(argb: context.attributes.accent)
      let paused = context.state.pausedElapsed != nil
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          StatusIcon(paused: paused, accent: accent)
            .font(.title2)
            .padding(.leading, 6)
        }
        DynamicIslandExpandedRegion(.trailing) {
          SessionClock(state: context.state)
            .font(.system(size: 28, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(paused ? Color.secondary : accent)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 140, alignment: .trailing)
            .padding(.trailing, 6)
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(alignment: .leading, spacing: 2) {
            Text(context.attributes.title)
              .font(.headline)
              .lineLimit(1)
            Text(subtitle(context.attributes.author, paused: paused))
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 6)
        }
      } compactLeading: {
        StatusIcon(paused: paused, accent: accent)
      } compactTrailing: {
        // A timer's text takes all the width it's offered, so it gets a fixed
        // one: room for 1:02:03, right-aligned against the island's edge.
        SessionClock(state: context.state)
          .font(.system(size: 15, weight: .semibold).monospacedDigit())
          .foregroundStyle(paused ? Color.secondary : accent)
          .multilineTextAlignment(.trailing)
          .frame(width: 62, alignment: .trailing)
      } minimal: {
        StatusIcon(paused: paused, accent: accent)
      }
      .keylineTint(accent)
    }
  }
}

/// "Author · Paused", or just the author while reading.
private func subtitle(_ author: String, paused: Bool) -> String {
  guard paused else { return author.isEmpty ? "Reading" : author }
  return author.isEmpty ? "Paused" : "\(author) · Paused"
}

private struct LockScreenView: View {
  let attributes: ReadingTimerAttributes
  let state: ReadingTimerAttributes.ContentState

  var body: some View {
    let accent = Color(argb: attributes.accent)
    let paused = state.pausedElapsed != nil
    HStack(spacing: 14) {
      ZStack {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(accent.opacity(0.22))
        StatusIcon(paused: paused, accent: accent)
          .font(.title3)
      }
      .frame(width: 46, height: 46)

      VStack(alignment: .leading, spacing: 2) {
        Text(attributes.title)
          .font(.headline)
          .lineLimit(1)
        if !attributes.author.isEmpty {
          Text(attributes.author)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 8)

      VStack(alignment: .trailing, spacing: 2) {
        SessionClock(state: state)
          .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
          .foregroundStyle(paused ? Color.secondary : accent)
          .multilineTextAlignment(.trailing)
          .frame(maxWidth: 130, alignment: .trailing)
        Text(paused ? "Paused" : "Reading")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .padding(16)
    .activitySystemActionForegroundColor(accent)
  }
}

/// An open book while reading, a pause sign while paused.
private struct StatusIcon: View {
  let paused: Bool
  let accent: Color

  var body: some View {
    Image(systemName: paused ? "pause.fill" : "book.fill")
      .foregroundStyle(paused ? Color.secondary : accent)
  }
}

/// The session's time: counted by the system while running, so it ticks with
/// the app asleep, and stopping by itself at a sleep countdown; written out
/// while paused.
private struct SessionClock: View {
  let state: ReadingTimerAttributes.ContentState

  var body: some View {
    if let seconds = state.pausedElapsed {
      Text(Self.format(seconds))
    } else {
      // A range whose end is before its start would crash, so the end is
      // never earlier than the start.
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
