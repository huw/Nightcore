import SwiftUI

struct BreakView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .largeTitle) private var digitSize = 72.0

    private var breaks: BreakController { .shared }

    var body: some View {
        ScrollView {
            VStack(spacing: 40) {
                Text(breaks.interval == nil ? "Break done" : "Look at something far away")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                FillingSymbol(interval: breaks.interval, style: symbolStyle)
                    .frame(maxWidth: 280)
                if let interval = breaks.interval {
                    Text(timerInterval: interval, countsDown: true)
                        .font(.system(size: digitSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                } else {
                    Text("You can go back to your apps.")
                        .font(.title3)
                }
                closeButton
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(32)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
        .scrollBounceBehavior(.basedOnSize)
        .background {
            background.ignoresSafeArea()
        }
    }

    private var symbolStyle: AnyShapeStyle {
        colorScheme == .dark ? AnyShapeStyle(Ultraviolet.symbol) : AnyShapeStyle(.white)
    }

    @ViewBuilder private var background: some View {
        if colorScheme == .dark {
            Ultraviolet.darkBreak
        } else {
            Ultraviolet.surface
        }
    }

    private var closeButton: some View {
        let isDone = breaks.interval == nil
        return Button {
            breaks.isPresented = false
        } label: {
            Text(isDone ? "Done" : "Close")
                .font(.headline)
                .foregroundStyle(isDone ? Ultraviolet.buttonText : .white)
                .frame(minWidth: 180)
                .padding(.vertical, 15)
                .padding(.horizontal, 20)
                .background(.white.opacity(isDone ? 1 : 0.14), in: .capsule)
                .overlay {
                    Capsule().strokeBorder(.white.opacity(isDone ? 0 : 0.35))
                }
        }
        .buttonStyle(.plain)
    }
}

/// The headphones, filling from the bottom as the break goes on.
private struct FillingSymbol: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Nil once the break is over, when the symbol is full.
    let interval: ClosedRange<Date>?
    let style: AnyShapeStyle

    var body: some View {
        if let interval {
            TimelineView(.animation(minimumInterval: reduceMotion ? 1 : nil)) { context in
                symbol(filled: fraction(of: interval, at: context.date))
            }
        } else {
            symbol(filled: 1)
        }
    }

    private func symbol(filled: Double) -> some View {
        HeadphonesSymbol()
            .foregroundStyle(.white.opacity(0.22))
            .overlay {
                HeadphonesSymbol()
                    .foregroundStyle(style)
                    .mask {
                        GeometryReader { proxy in
                            Rectangle()
                                .frame(height: proxy.size.height * filled)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                    }
            }
    }

    private func fraction(of interval: ClosedRange<Date>, at date: Date) -> Double {
        let length = interval.upperBound.timeIntervalSince(interval.lowerBound)
        guard length > 0 else {
            return 1
        }
        return min(1, max(0, date.timeIntervalSince(interval.lowerBound) / length))
    }
}
