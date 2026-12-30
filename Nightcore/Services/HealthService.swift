import Foundation
import HealthKit
import NightcoreCore
import Observation

/// Reads sleep, daylight, workouts and mindful minutes into `Facts`.
@MainActor
@Observable
final class HealthService {
    static let shared = HealthService()

    private(set) var lastError: String?

    @ObservationIgnored private var observers: [HKObserverQuery] = []

    private static let sleepType = HKCategoryType(.sleepAnalysis)
    private static let daylightType = HKQuantityType(.timeInDaylight)
    private static let mindfulType = HKCategoryType(.mindfulSession)
    private static let workoutType = HKObjectType.workoutType()
    private static let types: [HKSampleType] = [sleepType, daylightType, workoutType, mindfulType]
    private static let sleepHistory: TimeInterval = 3 * 24 * 60 * 60

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    /// HealthKit only says whether the person has been asked, never whether they refused.
    func needsRequest() async -> Bool {
        guard isAvailable else {
            return false
        }
        let status = try? await healthStore.statusForAuthorizationRequest(toShare: [], read: Set(Self.types))
        return status != .unnecessary
    }

    func requestAccess() async {
        guard isAvailable else {
            lastError = "Health isn't available on this device."
            return
        }
        do {
            try await healthStore.requestAuthorization(toShare: [], read: Set(Self.types))
        } catch {
            lastError = "Health access couldn't be requested: \(error.localizedDescription)"
            EventLog.write("HealthService: request failed: \(error)")
            return
        }
        // Observers stop with an error if they were started before access was asked for.
        startObserving()
        await read(reason: "health access")
    }

    func startObserving() {
        guard isAvailable else {
            return
        }
        observers.forEach(healthStore.stop)
        observers = Self.types.map(makeObserver)
        for (type, observer) in zip(Self.types, observers) {
            healthStore.execute(observer)
            healthStore.enableBackgroundDelivery(for: type, frequency: .immediate) { _, error in
                if let error {
                    EventLog.write("HealthService: background delivery for \(type.identifier) failed: \(error)")
                }
            }
        }
    }

    /// Returns false, leaving the old facts, if anything couldn't be read.
    @discardableResult
    func read(reason: String) async -> Bool {
        guard isAvailable else {
            lastError = "Health isn't available on this device."
            return false
        }
        let now = Date()
        let calendar = Calendar.current
        do {
            let waking = try await latestWaking(now: now, calendar: calendar)
            let clock = WakingClock(recordedWaking: waking, now: now, calendar: calendar)
            let start = min(clock.healthWindowStart, now)
            let daylight = try await daylightTotal(from: start, to: now)
            let workout = try await workoutTotal(from: start, to: now)
            let meditation = try await mindfulTotal(from: start, to: now)

            StateStore.update { facts in
                // A read that started later has already finished.
                if let readAt = facts.healthReadAt, readAt > now, readAt <= Date() {
                    return
                }
                facts.recordedWaking = waking
                facts.daylight = daylight
                facts.workout = workout
                facts.meditation = meditation
                facts.healthReadAt = now
            }
            lastError = nil
            EventLog.write(
                "HealthService (\(reason)): daylight \(Int(daylight / 60)) min, "
                    + "workout \(Int(workout / 60)) min, meditation \(Int(meditation / 60)) min"
            )
            return true
        } catch let error as HKError where error.code == .errorDatabaseInaccessible {
            lastError = "Health data is locked while the device is locked, so the last values are kept."
            EventLog.write("HealthService (\(reason)): store locked")
        } catch {
            lastError = "Health couldn't be read: \(error.localizedDescription)"
            EventLog.write("HealthService (\(reason)): \(error)")
        }
        return false
    }

    /// Built outside the main actor, because HealthKit calls the handler on its own queue.
    private nonisolated func makeObserver(for type: HKSampleType) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            if let error {
                EventLog.write("HealthService: observer for \(type.identifier): \(error)")
                completion()
                return
            }
            Task { @MainActor in
                await AppModel.shared.healthChanged(reason: "\(type.identifier) changed")
                completion()
            }
        }
    }

    private func latestWaking(now: Date, calendar: Calendar) async throws -> Date? {
        let samples = try await categorySamples(Self.sleepType, from: now - Self.sleepHistory, to: now)
        let asleep = samples.filter { sample in
            HKCategoryValueSleepAnalysis(rawValue: sample.value).map {
                HKCategoryValueSleepAnalysis.allAsleepValues.contains($0)
            } ?? false
        }
        let intervals = asleep.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        return SleepAnalyser.latestWaking(in: intervals, now: now, calendar: calendar)
    }

    /// Daylight samples are amounts within a span, so HealthKit's own sum is used, which
    /// counts overlapping sources once.
    private func daylightTotal(from start: Date, to end: Date) async throws -> TimeInterval {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: Self.daylightType, predicate: predicate),
            options: .cumulativeSum
        )
        do {
            let statistics = try await descriptor.result(for: healthStore)
            return statistics?.sumQuantity()?.doubleValue(for: .second()) ?? 0
        } catch let error as HKError where error.code == .errorNoData {
            return 0
        }
    }

    private func workoutTotal(from start: Date, to end: Date) async throws -> TimeInterval {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
        let workouts = try await descriptor.result(for: healthStore)
        // `duration` leaves out pauses.
        let intervals = workouts.map { workout in
            (workout.startDate, min(workout.endDate, workout.startDate + workout.duration))
        }
        return Self.mergedDuration(intervals, from: start, to: end)
    }

    private func mindfulTotal(from start: Date, to end: Date) async throws -> TimeInterval {
        let samples = try await categorySamples(Self.mindfulType, from: start, to: end)
        return Self.mergedDuration(samples.map { ($0.startDate, $0.endDate) }, from: start, to: end)
    }

    private func categorySamples(
        _ type: HKCategoryType,
        from start: Date,
        to end: Date
    ) async throws -> [HKCategorySample] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: type, predicate: predicate)],
            sortDescriptors: []
        )
        return try await descriptor.result(for: healthStore)
    }

    /// Time covered by the intervals within the window, counting overlaps once.
    private static func mergedDuration(_ intervals: [(Date, Date)], from start: Date, to end: Date) -> TimeInterval {
        var total: TimeInterval = 0
        var coveredUntil = start
        for (from, until) in intervals.sorted(by: { $0.0 < $1.0 }) {
            let clippedStart = max(from, coveredUntil)
            let clippedEnd = min(until, end)
            if clippedEnd > clippedStart {
                total += clippedEnd.timeIntervalSince(clippedStart)
                coveredUntil = clippedEnd
            }
        }
        return total
    }
}
