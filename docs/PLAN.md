# Nightcore: build plan

Nightcore shields apps on iPhone and iPad using rules about time, place, health and screen use. It is a personal app for one person, so there is no in-app rule editor: rules are written in Swift, and the app shows what each one is doing and why.

## Model

- An app is shielded if **any** rule covering it is blocking right now. Rules are independent and nothing latches.
- A rule blocks when **all** its conditions are true and it isn't paused.
- "Or" is written as a second rule. "Unlocks after a workout or meditation" is "blocks while there is no workout and no meditation".
- All memory lives in **facts**, never in rules. Evaluation is a pure function of `(rule, facts, now)`.
- Turning a rule off means pausing it for one hour. It comes back by itself.

| Rule (id) | Apps | Blocks while all of these are true |
|---|---|---|
| Eyes (`eyes`) | everything except its allowlist | 30+ min of counted use since the last rest |
| Night (`night`) | everything except its allowlist | it is night (22:30 until waking), at a night place |
| Morning (`morning`) | only the picked apps | awake < 1 h, daylight since waking < 20 min |
| Earn the feeds (`earnFeeds`) | only the picked feeds (one shared list) | workouts since waking < 30 min in total, meditation since waking < 10 min in total |
| Focus (`focus`) | only the picked feeds (one shared list) | at a focus place, at any time |
| Focus mode (`focusMode`) | only the picked apps | a Focus with Nightcore's filter is on |
| Slow the feeds (`slowFeeds`) | only the picked feeds (one shared list) | no visit in progress to that app |

Earn the feeds, Focus and Slow the feeds share one app selection. Every other rule has its **own**.

Focus mode uses a Focus Filter (`SetFocusFilterIntent`), which is added to each Focus in Settings. iOS runs it when the Focus turns on, and with default values when it turns off. Opening the app checks the current one, in case a change was missed.

### Unknown facts

A condition returns `.met`, `.notMet` or `.unknown`. `.unknown` counts as met, so a rule fails closed. Pausing always works. A rule with missing setup (its app list not yet confirmed, including an empty allowlist nobody has opened, or no place of the right kind for Night or Focus) is `.needsSetup` and does not block.

### Waking

- Merge asleep samples (unspecified, core, deep, REM) from all sources into sessions, joining gaps of 60 min or less. In-bed and awake samples are ignored.
- A **waking** is the end of a session with 3+ hours actually asleep that ends after 04:00 local time. Naps and getting up in the night are therefore ignored.
- If there is no recorded waking for the night that began at the last bedtime, assume **09:00**. A recorded waking always beats the assumed one, even if it is later.
- `wakeTime` is the latest waking (recorded or assumed) at or before now.
- `healthWindowStart` is what health tasks count from: `wakeTime` when recorded, or 04:00 that day when assumed, so a workout before an assumed 09:00 still counts.
- "It is night" from the latest 22:30 at or before now until there is a recorded waking after it, or the following 09:00, whichever comes first.

### Rest (Eyes)

- Tapping **Start break** on the shield starts a 30 s break with a Live Activity, then clears the shield. If iOS won't start the Live Activity from the shield, the app opens to do it.
- If 5+ minutes have passed since the shield went up, everything was blocked in that time, so the break has already happened. The shield clears by itself if iOS gives us a callback, and otherwise the button clears it instantly.
- Usage is reported in 5 min ticks. If the wall-clock gap between ticks is 5+ min longer than the tick, a rest happened and the count restarts. This is approximate, because iOS has no "screen went off" event.

### Visits (Slow the feeds)

- The wait happens on the shield itself. A tap starts it, the shield redraws to say when it opens, and after 15 s it clears by itself. The visit starts then, even if you have left.
- Two things clear it: the shield action extension asks iOS for time to wait it out, and the `visit` one-shot is the backup. If both fail, a tap on Open does it. A break started from the shield works the same way.
- A visit is for one app (or website) and lasts 5 min of wall-clock time. A visit is at most 5 min of use, so anyone coming back after that has either used it up or left. Reopening within those 5 min continues the visit.
- An `EndVisitIntent` lets a Shortcuts "When app is closed" automation end the visit early.

## Platform

- iOS and iPadOS **26.5** minimum (`ShieldActionResponse.openParentalControlsApp`). Swift 5 language mode. SwiftUI. No third-party runtime dependencies. SwiftLint plugin stays as it is.
- FamilyControls with `.individual` authorisation. Each device has its own selections, usage and state. Tokens don't transfer between devices.

### Targets

| Target | Bundle ID | Folder | Frameworks |
|---|---|---|---|
| Nightcore (app) | `cool.huw.nightcore` | `Nightcore/` | everything |
| NightcoreMonitor | `.monitor` | `NightcoreMonitor/` | DeviceActivity, ManagedSettings, FamilyControls |
| NightcoreShieldConfiguration | `.shieldconfiguration` | `NightcoreShieldConfiguration/` | ManagedSettingsUI |
| NightcoreShieldAction | `.shieldaction` | `NightcoreShieldAction/` | ManagedSettings, DeviceActivity |
| NightcoreLiveActivity | `.liveactivity` | `NightcoreLiveActivity/` | WidgetKit, ActivityKit |

- `Shared/` is compiled into the app and the three Screen Time extensions. `SharedActivity/` (only `BreakActivityAttributes.swift`) is compiled into the app and the Live Activity extension, which only draws the break countdown (Apple builds Live Activities with WidgetKit, but there are no widgets).
- `Packages/NightcoreCore/` is a local Swift package with **only Foundation**. It holds all logic that can be tested, builds on Linux, and is linked by the app and the Screen Time extensions.
- App Group `group.cool.huw.nightcore` on the app and all Screen Time extensions. Family Controls entitlement on the same four. HealthKit and background delivery on the app only.
- Info.plists and entitlements live in `Config/`, outside the synchronised folders. The project uses `PBXFileSystemSynchronizedRootGroup` (objectVersion 77), so adding a file needs no project edit.
- The monitor extension has roughly a 6 MB memory limit. Keep extensions small: no SwiftUI, no HealthKit, no Location, no large JSON.

## Contracts

These names are fixed so that the parts can be built separately. Add private helpers freely.

### NightcoreCore (all `public`, `Sendable`, `Codable` where stored)

```swift
enum RuleID: String, Codable, CaseIterable, Sendable { case eyes, night, morning, earnFeeds, focus, focusMode, slowFeeds }

enum Coverage { case everythingExcept, only }

enum Condition: Hashable {
    case usedSinceRest(atLeast: TimeInterval)
    case night
    case atPlace(PlaceKind) // .night or .focus
    case awake(lessThan: TimeInterval)
    case daylight(lessThan: TimeInterval)
    case workout(lessThan: TimeInterval)
    case meditation(lessThan: TimeInterval)
    case noVisitInProgress
}

struct Rule: Identifiable { let id: RuleID; let name: String; let coverage: Coverage; let conditions: [Condition] }

struct RuleSettings {            // every number in the app, one static `.current`
    bedtime 22:30, assumedWake 09:00, healthWindowFloor 04:00, minimumSleep 3 h, sleepGap 60 min
    useBeforeBreak 30 min, tick 5 min, breakLength 30 s, naturalRest 5 min
    waitBeforeVisit 15 s, visitLength 5 min, pauseLength 1 h
}

struct Facts: Codable {
    var recordedWaking: Date?
    var daylight, workout, meditation: TimeInterval?      // since healthWindowStart; nil = never read
    var healthReadAt: Date?
    var isAtNightPlace: Bool?; var isAtFocusPlace: Bool?; var placeReadAt: Date?
    var nightPlaceCount: Int; var focusPlaceCount: Int
    var eyes: EyesState
    var visits: [String: Visit]                            // key = stable string for a token
    var pausedUntil: [RuleID: Date]
    var rulesWithSelection: Set<RuleID>
}

struct EyesState: Codable { var countingSince: Date?; var carried: TimeInterval; var lastTickAt: Date?; var lastTickUse: TimeInterval; var dueAt: Date?; var breakEndsAt: Date? }
struct Visit: Codable { var waitEndsAt: Date; var endsAt: Date? }   // both set by the tap

enum Check { case met, notMet, unknown }
enum RuleStatus { case blocking, clear, paused(until: Date), needsSetup }
struct ConditionResult { let condition: Condition; let check: Check; let explanation: String }   // "Awake for 1 h 12 min of 2 h"
struct RuleResult { let rule: Rule; let status: RuleStatus; let conditions: [ConditionResult]; let nextChange: Date? }

enum Evaluator { static func evaluate(_ rule: Rule, facts: Facts, now: Date, calendar: Calendar) -> RuleResult }
enum SleepAnalyser { static func latestWaking(in: [DateInterval], now: Date, calendar: Calendar) -> Date? }
struct WakingClock { wakeTime, isRecorded, healthWindowStart, isNight, nightEnds(for: now) }
enum EyesTracker {   // pure transitions on EyesState; returns the new state plus an Effect
    enum Effect { case none, restart(remaining: TimeInterval), retry, shield, clear }
    static func start, tick(use:), startBreak, checkBreak, naturalRestCheck
}
enum VisitTracker { static func tap(on: Visit?, now:) -> Visit; static func isInProgress; static func nextChange }
let nightcoreRules: [Rule]      // Rules.swift, the file to edit
```

`noVisitInProgress` is per app, so the evaluator treats the rule as blocking whenever it is set up and not paused. The shield layer subtracts apps with a visit in progress.

`EyesTracker.tick(use:)` must reject impossible ticks: iOS often reports every threshold as soon as monitoring starts. If less than half the claimed use (less 30 s) has passed since `countingSince`, ignore it and everything after it, and start a new counter 2, 4, 8 then 16 min later. Half, because apps side by side on an iPad both count.

### Shared (needs Screen Time frameworks)

```swift
enum AppGroup { static let id; static var defaults; static var containerURL }
struct StateStore { static func read() -> Facts; @discardableResult static func update(_ body: (inout Facts) -> Void) -> Facts }
    // One JSON file, atomic writes, held under flock only for the read-modify-write. File protection: completeUntilFirstUserAuthentication.
enum SelectionStore { static func selection(for: RuleID) -> FamilyActivitySelection; static func save(_:for:); static var countedForEyes: FamilyActivitySelection }
enum ShieldEngine {
    static func refresh(reason: String)          // evaluate every rule, write each rule's ManagedSettingsStore, reschedule wake-ups
    static func pause(_ id: RuleID), resume(_ id: RuleID)
    static func rules(blocking application/category/webDomain token) -> [RuleResult]   // in display order
}
enum Scheduler { }                                 // the only code that touches DeviceActivityCenter
enum EventLog { static func write(_ message: String, source: ...); static func read(); static func clear() }   // capped at about 200 KB
enum ShieldText { }                                // title, subtitle and button labels for a RuleResult
```

- One named `ManagedSettingsStore` per rule. `everythingExcept` uses `.all(except: selection.applicationTokens)` for both application categories and web domain categories. `only` uses the picked apps, categories and web domains. A visit removes that one app, using `except:` where it is covered by a category.
- Apple caps exceptions and shielded tokens at 50. The picker screen must warn above 50.
- When several rules block the same app, the shield shows the hardest to clear: night, morning, earnFeeds, eyes, slowFeeds.
- `refresh` is idempotent, quick, and safe to call from any process.

### Wake-ups (all through `Scheduler`)

iOS only re-evaluates when it wakes us, so `ShieldEngine.refresh` is called from: app launch and foreground, every monitor callback, every shield button tap, HealthKit background delivery, and place changes. DeviceActivity names (limit is 20):

- `heartbeat`: hourly repeating, a safety net
- `night`: daily, 22:30 to 09:00
- `eyes.<time>`: 24 hours from when it starts, with events every 5 min up to 60 min on the counted apps. No selection means everything counts. A new name each time, and events from older ones are ignored.
- Starting or stopping an activity calls the monitor extension back and waits for it, so callbacks caused by our own calls return at once (`Scheduler.isRealStart` and `isRealEnd`). Otherwise both sides hang for up to 30 s.
- `eyesRetry`: a one-shot that replaces a use counter iOS has spoiled.
- `eyesRest`, `eyesBreak`, `visit`, `nextChange`, `pause`: one-shots, implemented as a non-repeating interval that **started at least 16 min ago** and ends at the target time, because intervals must be 15+ min long. `intervalDidEnd` also fires on `stopMonitoring`, so callbacks must always recheck the clock and never assume.

Every callback re-reads state and checks the wall clock. Callbacks can be early, late, repeated or missing.

### Shield buttons

| Rule | Primary | Secondary |
|---|---|---|
| Night | OK (`.close`) | none |
| Morning, Earn the feeds | Check now: opens the app, which reads Health and refreshes | OK |
| Eyes | Start break, or clears at once if already rested. Tries to start the Live Activity itself, and opens the app to do it if iOS refuses | none |
| Focus, Focus mode | OK | none |
| Slow the feeds | Wait 15s, then clears by itself (Open is the fallback) | OK |

Opening the app uses `.openParentalControlsApp`. Before returning it, write a `PendingAction` with a timestamp to the App Group. The app acts on it when it becomes active and ignores it after 2 min.

### App-only services

- `HealthService`: reads sleep, Time in Daylight, workouts and mindful sessions; observer queries registered at launch with immediate background delivery; when the store is locked it keeps the previous facts. Workout and meditation minutes add up; overlapping samples from two sources are merged, not double-counted.
- `PlaceService`: `CLMonitor` over saved places (`Place { id, name, latitude, longitude, radius, kind }`, default 150 m, up to 20), re-created at every launch, plus one location check on foreground. Needs Always permission. Places stay on the device.
- `BreakController`: runs the 30 s break, its Live Activity, and a background task so it finishes if the app is left. Ends with a local notification if the app isn't in front.
- `EndVisitIntent`, `PauseRuleIntent`, exposed through App Shortcuts.

### Screens

Plain SwiftUI `List`s in the style of Emocore, using the existing icon and accent colour.

1. **Home**: a row per rule with its status in words (Blocking, Clear, Paused until 11:40 pm, Needs setup), and what will change it next. Then Places, Set-up, and Diagnostics.
2. **Rule**: conditions with their live values, app picker ("Always allowed" or "Apps to block"), "Apps that count" for Eyes, and "Turn off for 1 hour" / "Turn back on".
3. **Places**: list, add from current location or by moving a map, name, radius, and whether it is for Night or Focus.
4. **Set-up**: Screen Time, Health, Location, Notifications, each with its state and one button. Shown at first launch.
5. **Diagnostics**: raw facts with ages, scheduled activities, event log, refresh, share log. This is how problems get reported, so it matters.
6. **Break**: full-screen countdown.

## Verification

- `NightcoreCore` has unit tests that run on Linux.
- `.github/workflows/build.yml`: a cheap Ubuntu job for the package tests, then a macOS job building the app for the simulator without signing. This is only a compile check.
- `.github/workflows/testflight.yml`: tests the package, then archives, signs and uploads to TestFlight. When its secrets are set, it replaces the simulator build on pushes, so each push compiles once.
- Things only a real device can answer are listed in `docs/DEVICE-TESTS.md`.

## Shipping

The owner has no Mac, so everything runs on GitHub Actions: pushes to `main` and branches beginning `preview/` upload to TestFlight, signed through an App Store Connect API key. Xcode Cloud isn't used, because its first set-up needs Xcode. Set-up steps are in `docs/SHIPPING.md`.
