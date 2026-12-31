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
                Image(systemName: result.rule.id.symbol)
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
    let next: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Right now", systemImage: "lock.open")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Most apps are open")
                .font(.title.bold())
            if let next {
                Text("Next: Night starts at \(NightcoreFormat.time(next, calendar: .current)).")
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
            Image(systemName: result.rule.id.symbol)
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
        let isWaiting = result.rule.id == .slowFeeds && result.status == .blocking
        let wait = NightcoreFormat.duration(RuleSettings.current.waitBeforeVisit)
        let isUrgent = !isWaiting && (result.status == .blocking || result.status == .needsSetup)
        return Label(
            isWaiting ? "\(wait) wait" : result.status.words,
            systemImage: isWaiting ? "hourglass" : result.status.symbol
        )
        .font(.subheadline.weight(isUrgent ? .semibold : .regular))
        .foregroundStyle(isUrgent ? .primary : .secondary)
    }

    @ViewBuilder private var detail: some View {
        switch result.status {
        case .needsSetup:
            Text(missingSetup)
                .foregroundStyle(.secondary)
        case .paused:
            Text("Turned off. Comes back by itself.")
                .foregroundStyle(.secondary)
        case .blocking where result.rule.id == .slowFeeds:
            let visit = NightcoreFormat.duration(RuleSettings.current.visitLength)
            Text("Then a \(visit) visit to that app.")
                .foregroundStyle(.secondary)
        case .blocking:
            WaysToOpen(result: result)
        case .clear:
            if let condition = result.conditions.first(where: { $0.check == .notMet }) {
                Text(condition.explanation)
                    .foregroundStyle(.secondary)
                if result.rule.id == .eyes, let progress = condition.progress {
                    UseSteps(progress: progress)
                }
            }
        }
    }

    private var missingSetup: String {
        if !AppModel.shared.facts.rulesWithSelection.contains(result.rule.id) {
            return result.rule.coverage == .only ? "Pick the apps to block." : "Confirm which apps are always allowed."
        }
        return result.rule.id == .focus ? "Add a focus place." : "Add a night place."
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
            ForEach(result.conditions, id: \.condition) { condition in
                if condition.check == .met, let progress = condition.progress {
                    ProgressRow(progress: progress, end: end(of: condition))
                } else {
                    Label(words(for: condition), systemImage: symbol(for: condition.condition))
                }
            }
        }
    }

    /// Being awake ends at a known time. The others depend on what you do.
    private func end(of condition: ConditionResult) -> Date? {
        guard case .awake = condition.condition else {
            return nil
        }
        return result.nextChange
    }

    private func words(for condition: ConditionResult) -> String {
        if condition.check == .unknown {
            return condition.explanation
        }
        switch condition.condition {
        case .night:
            let end = result.nextChange.map { ", or at \(NightcoreFormat.time($0, calendar: .current))" } ?? ""
            return "When you wake\(end)"
        case .atPlace(.night):
            return "When you leave your night places"
        case .atPlace(.focus):
            return "When you leave this focus place"
        case .focusMode:
            return "When you turn off this Focus"
        case .usedSinceRest:
            return "After a \(NightcoreFormat.duration(RuleSettings.current.breakLength)) break"
        case .awake, .daylight, .workout, .meditation, .noVisitInProgress:
            return condition.explanation
        }
    }

    private func symbol(for condition: Condition) -> String {
        switch condition {
        case .night, .awake: return "alarm"
        case .atPlace: return "figure.walk.departure"
        case .usedSinceRest: return "eye"
        case .daylight: return "sun.max"
        case .workout: return "figure.run"
        case .meditation: return "figure.mind.and.body"
        case .noVisitInProgress: return "hourglass"
        case .focusMode: return "moon.zzz"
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

extension RuleID {
    var symbol: String {
        switch self {
        case .eyes: return "eye"
        case .night: return "moon.fill"
        case .morning: return "sunrise"
        case .earnFeeds: return "figure.run"
        case .focus: return "books.vertical"
        case .focusMode: return "moon.zzz"
        case .slowFeeds: return "hourglass"
        }
    }
}
