import NightcoreCore
import SwiftUI

/// The rule that is blocking, at the top of Home.
struct BlockingCard: View {
    let result: RuleResult

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("\(result.rule.name) is blocking", systemImage: "lock.fill")
                        .font(.subheadline.weight(.semibold))
                    Text(result.rule.coverage == .only ? "The apps you picked are blocked" : "Most apps are blocked")
                        .font(.title.bold())
                }
                Spacer(minLength: 8)
                Image(systemName: result.rule.symbol)
                    .font(.largeTitle)
                    .accessibilityHidden(true)
            }
            WaysToOpen(result: result)
        }
        .tint(.white)
        .foregroundStyle(.white)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    struct Background: View {
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            if colorScheme == .dark {
                Ultraviolet.darkCard
            } else {
                Ultraviolet.surface
            }
        }
    }
}

/// Takes the card's place when nothing is blocking.
struct OpenCard: View {
    let next: (name: String, date: Date)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Right now", systemImage: "lock.open")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Most apps are open")
                .font(.title.bold())
            if let next {
                Text("Next: \(next.name) starts at \(NightcoreFormat.time(next.date, calendar: .current)).")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

struct RuleRow: View {
    let result: RuleResult

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: result.rule.symbol)
                .foregroundStyle(.tint)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        name
                        Spacer(minLength: 8)
                        status
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        name
                        status
                    }
                }
                detail
                    .font(.subheadline)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(result.rule.name)
            .font(.headline)
    }

    private var status: some View {
        let wait = result.status == .blocking ? visit?.wait : nil
        let isUrgent = wait == nil && (result.status == .blocking || result.status == .needsSetup)
        return Label(
            wait.map { "\(NightcoreFormat.duration($0)) wait" } ?? result.status.words,
            systemImage: wait == nil ? result.status.symbol : "hourglass"
        )
        .font(.subheadline.weight(isUrgent ? .semibold : .regular))
        .foregroundStyle(isUrgent ? .primary : .secondary)
    }

    private var visit: (wait: TimeInterval, length: TimeInterval)? { ShieldEngine.visitTerms([result]) }

    @ViewBuilder private var detail: some View {
        switch result.status {
        case .needsSetup:
            Text(result.missingSetup ?? "")
                .foregroundStyle(.secondary)
        case .paused:
            Text("Turned off. Comes back by itself.")
                .foregroundStyle(.secondary)
        case .blocking:
            if let visit {
                Text("Then a \(NightcoreFormat.duration(visit.length)) visit to that app.")
                    .foregroundStyle(.secondary)
            } else {
                WaysToOpen(result: result)
            }
        case .clear:
            if let condition = result.conditions.first(where: { $0.check == .notMet }) {
                Text(condition.explanation)
                    .foregroundStyle(.secondary)
                if case .used = condition.condition, let progress = condition.progress {
                    UseSteps(progress: progress)
                }
            }
        }
    }
}

/// What would stop a blocking rule. Any one of its conditions ending is enough.
private struct WaysToOpen: View {
    let result: RuleResult

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if result.conditions.count > 1 {
                Text("Opens at whichever comes first:")
                    .font(.subheadline)
            }
            if result.conditions.isEmpty {
                Text("Always blocks")
            }
            ForEach(result.conditions, id: \.self) { condition in
                if condition.check == .met, let progress = condition.progress {
                    ProgressRow(progress: progress, end: condition.changesAt)
                } else {
                    Label(
                        condition.change.prefix(1).uppercased() + condition.change.dropFirst(),
                        systemImage: ConditionKind(condition.condition).symbol
                    )
                }
            }
        }
    }
}

private struct ProgressRow: View {
    let progress: ConditionProgress
    let end: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(progress.name)
                    Spacer(minLength: 12)
                    Text(amount)
                }
                VStack(alignment: .leading) {
                    Text(progress.name)
                    Text(amount)
                }
            }
            .font(.subheadline)
            .monospacedDigit()
            ProgressView(value: progress.fraction)
                .accessibilityHidden(true)
        }
    }

    private var amount: String {
        let value = NightcoreFormat.duration(progress.value)
        let time = end.map { ", at \(NightcoreFormat.time($0, calendar: .current))" } ?? ""
        return "\(value) of \(NightcoreFormat.duration(progress.limit))\(time)"
    }
}

/// Use is only known in steps, so this shows steps rather than a smooth bar.
private struct UseSteps: View {
    let progress: ConditionProgress

    var body: some View {
        let tick = RuleSettings.current.tick
        let used = Int(progress.value / tick)
        HStack(spacing: 4) {
            ForEach(0..<max(1, Int(progress.limit / tick)), id: \.self) { step in
                Capsule()
                    .fill(step < used ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}
