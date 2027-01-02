import ActivityKit
import SwiftUI
import WidgetKit

struct BreakLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BreakActivityAttributes.self) { context in
            LockScreenBreak(state: context.state, isOver: context.isStale)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HeadphonesSymbol()
                        .foregroundStyle(Ultraviolet.symbol)
                        .frame(width: 36, height: 36)
                        .padding(.leading, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    BreakCountdown(state: context.state, isOver: context.isStale)
                        .font(.system(.title2, design: .rounded, weight: .semibold))
                        .foregroundStyle(Ultraviolet.accentOnDark)
                        // Timer text takes all the width it's offered, which pushes it out of the island.
                        .frame(width: 64, height: 36, alignment: .trailing)
                        .padding(.trailing, 8)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(context.isStale ? "Break over" : "Look at something far away")
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if context.isStale {
                            Text("You can go back to your apps.")
                                .font(.subheadline)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        } else {
                            BreakProgress(state: context.state)
                                .tint(Ultraviolet.accentOnDark)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Clear of the island's round corners.
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
            } compactLeading: {
                HeadphonesSymbol()
                    .foregroundStyle(Ultraviolet.symbol)
                    .frame(width: 22, height: 22)
            } compactTrailing: {
                BreakCountdown(state: context.state, isOver: context.isStale)
                    .foregroundStyle(Ultraviolet.accentOnDark)
                    .frame(maxWidth: 44)
            } minimal: {
                MinimalBreak(state: context.state, isOver: context.isStale)
            }
            .keylineTint(Ultraviolet.accentOnDark)
        }
    }
}

private struct LockScreenBreak: View {
    @Environment(\.colorScheme) private var colorScheme

    let state: BreakActivityAttributes.ContentState
    let isOver: Bool

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                HeadphonesSymbol()
                    .foregroundStyle(isDark ? AnyShapeStyle(Ultraviolet.symbol) : AnyShapeStyle(.white))
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isOver ? "Break over" : "Look at something far away")
                        .font(.headline)
                    Text(isOver ? "You can go back to your apps." : "Eye break")
                        .font(.subheadline)
                }
                Spacer(minLength: 8)
                BreakCountdown(state: state, isOver: isOver)
                    .font(.system(.title, design: .rounded, weight: .semibold))
                    .foregroundStyle(tint)
                    // Timer text takes all the width it's offered.
                    .frame(maxWidth: 72, alignment: .trailing)
            }
            if !isOver {
                BreakProgress(state: state)
                    .tint(tint)
            }
        }
        .foregroundStyle(.white)
        .padding()
        .frame(maxWidth: .infinity)
        .background(isDark ? AnyShapeStyle(Ultraviolet.darkActivity) : AnyShapeStyle(Ultraviolet.surface))
    }

    private var tint: Color { isDark ? Ultraviolet.accentOnDark : .white }
}

private struct MinimalBreak: View {
    let state: BreakActivityAttributes.ContentState
    let isOver: Bool

    var body: some View {
        if isOver {
            Image(systemName: "checkmark")
                .foregroundStyle(Ultraviolet.accentOnDark)
                .accessibilityLabel("Break over")
        } else {
            BreakProgress(state: state)
                .progressViewStyle(.circular)
                .tint(Ultraviolet.accentOnDark)
                .overlay {
                    HeadphonesSymbol()
                        .foregroundStyle(Ultraviolet.symbol)
                        .padding(6)
                }
        }
    }
}

private struct BreakCountdown: View {
    let state: BreakActivityAttributes.ContentState
    let isOver: Bool

    var body: some View {
        if isOver {
            Image(systemName: "checkmark")
                .accessibilityLabel("Break over")
        } else {
            Text(timerInterval: state.startedAt...state.endsAt, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }
}

/// Fills up as the break goes on.
private struct BreakProgress: View {
    let state: BreakActivityAttributes.ContentState

    var body: some View {
        ProgressView(timerInterval: state.startedAt...state.endsAt, countsDown: false) {
            Text("Eye break")
        } currentValueLabel: {
            EmptyView()
        }
        .labelsHidden()
    }
}
