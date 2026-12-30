import ActivityKit
import SwiftUI
import WidgetKit

struct BreakLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BreakActivityAttributes.self) { context in
            HStack {
                Label(context.isStale ? "Break over" : "Eye break", systemImage: "eye")
                    .font(.headline)
                Spacer()
                countdown(context)
                    .font(.title)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "eye")
                        .font(.title)
                        .accessibilityLabel("Eye break")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context)
                        .font(.title)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.isStale ? "Break over" : "Look at something far away")
                }
            } compactLeading: {
                Image(systemName: "eye")
                    .accessibilityLabel("Eye break")
            } compactTrailing: {
                countdown(context)
                    .frame(maxWidth: 44)
            } minimal: {
                countdown(context)
            }
        }
    }

    private func countdown(_ context: ActivityViewContext<BreakActivityAttributes>) -> some View {
        Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
    }
}
