import SwiftUI

struct BreakView: View {
    private var breaks: BreakController { .shared }

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                Image(systemName: breaks.interval == nil ? "checkmark.circle" : "eye")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                if let interval = breaks.interval {
                    Text("Look at something far away")
                        .font(.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(timerInterval: interval, countsDown: true)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                } else {
                    Text("Break done")
                        .font(.title)
                        .accessibilityAddTraits(.isHeader)
                    Text("You can go back to your apps.")
                }
                Button("Close") { breaks.isPresented = false }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
    }
}
