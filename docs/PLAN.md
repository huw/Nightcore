# Nightcore: build plan

Nightcore shields apps on iPhone and iPad using rules about time, place, health and screen use. It is a personal app for one person. Rules are made and changed in the app, which shows what each one is doing and why.

## Model

- Three things are saved: **lists** of apps and websites, **places**, and **rules**. Rules refer to lists and places, so several rules can share one.
- A rule has a name, a symbol, its lists, a coverage (only those lists, or everything except them), any number of conditions, and a way through (none, or waiting). Waiting only works for "only those lists", because for "everything except" iOS reports a whole category and never the app.
- An app is shielded if **any** rule covering it is blocking right now. Rules are independent and nothing latches.
- A rule blocks when **all** its conditions are true and it isn't paused. With no conditions it always blocks. Most conditions can be reversed ("away from home", "by day").
- "Or" is written as a second rule. "Unlocks after a workout or meditation" is "blocks while there is no workout and no meditation".
- All memory lives in **facts**, never in rules. Evaluation is a pure function of `(rule, facts, now)`.
- Turning a rule off means pausing it for one hour. It comes back by itself.

### Conditions

| Condition | Options | Reversed |
|---|---|---|
| Night or day | none | by day |
| Hours and days | from, to, weekdays. Hours past midnight belong to the day they start | outside them |
| Place | any one of the chosen places | away from all of them |
| Time since waking | an amount | awake for at least that |
| Daylight, workouts, meditation | an amount since waking | at least that |
| Focus | none (a Focus with Nightcore's filter is on) | no such Focus |
| Use without a break | amount of use, break length, a list of what counts | not possible |

Only one rule can have the use condition, because there is one use counter. Use counts only while that rule's other conditions hold, and a break that is due is dropped when they stop holding. So "eye breaks only by day at the office" is *use without a break*, *by day*, *at the office*.

### The rules it starts with

Made once by `Setup.standard`, then only changed in the app. List ids match the keys selections were saved under when the rules were fixed, so those carry over.

| Rule (id) | Lists | Blocks while all of these are true |
|---|---|---|
| Eyes (`eyes`) | everything except Allowed in eye breaks | 30+ min of counted use since the last rest |
| Night (`night`) | everything except Allowed at night | it is night (22:30 until waking), at a night place |
| Morning (`morning`) | Morning apps | awake < 1 h, daylight since waking < 20 min |
| Earn the feeds (`earnFeeds`) | Feeds | workouts since waking < 30 min in total, meditation since waking < 10 min in total |
| Focus (`focus`) | Feeds | at a focus place, at any time |
| Focus mode (`focusMode`) | Focus mode apps | a Focus with Nightcore's filter is on |
| No Reddit at home (`redditAtHome`) | Reddit | at a night place, at any time |
| Slow the feeds (`slowFeeds`) | Feeds | always, but waiting 15 s opens one app for 5 min |

Focus mode uses a Focus Filter (`SetFocusFilterIntent`), which is added to each Focus in Settings. iOS runs it when the Focus turns on, and with default values when it turns off. Opening the app checks the current one, in case a change was missed.

### Unknown facts

A condition returns `.met`, `.notMet` or `.unknown`. `.unknown` counts as met, so a rule fails closed. Pausing always works. A rule with missing setup (a list nobody has picked, nothing in any of its lists to block, or a place condition with no places) is `.needsSetup` and does not block.

### Waking

- Merge asleep samples (unspecified, core, deep, REM) from all sources into sessions, joining gaps of 60 min or less. In-bed and awake samples are ignored.
- A **waking** is the end of a session with 3+ hours actually asleep that ends after 04:00 local time. Naps and getting up in the night are therefore ignored.
- If there is no recorded waking for the night that began at the last bedtime, assume **09:00**. A recorded waking always beats the assumed one, even if it is later.
- `wakeTime` is the latest waking (recorded or assumed) at or before now.
- `healthWindowStart` is what health tasks count from: `wakeTime` when recorded, or 04:00 that day when assumed, so a workout before an assumed 09:00 still counts.
- "It is night" from the latest 22:30 at or before now until there is a recorded waking after it, or the following 09:00, whichever comes first.

### Rest (Eyes)

- Tapping **Start break** on the shield starts a 30 s break with a Live Activity, then clears the shield. iOS refuses to start a Live Activity from a shield (`unsupportedTarget` in the logs), so the shield asks the push service to. If that isn't set up or fails, the app opens to do it.
- If 5+ minutes have passed since the shield went up, everything was blocked in that time, so the break has already happened. The shield clears by itself if iOS gives us a callback, and otherwise the button clears it instantly.
- Usage is reported in 5 min ticks. If the wall-clock gap between ticks is 5+ min longer than the tick, a rest happened and the count restarts. This is approximate, because iOS has no "screen went off" event.

### Visits (rules where waiting opens an app)

- The wait happens on the shield itself. A tap starts it, the shield redraws to say when it opens, and after 15 s it clears by itself. The visit starts then, even if you have left.
- Two things clear it: the shield action extension asks iOS for time to wait it out, and the `visit` one-shot is the backup. If both fail, a tap on Open does it. A break started from the shield works the same way.
- A visit to an app also opens the websites in that rule's lists. On a real device, an app stayed covered after its own shield was lifted while 50 websites were shielded. Nobody has documented why.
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
typealias RuleID, ListID, PlaceID = String

enum Condition { case used(UseLimit), night, hours(Hours), atPlace(Set<PlaceID>), awake(lessThan:), health(Measure, lessThan:), focusMode }
struct Clause { var condition: Condition; var isNegated: Bool }
enum Opening { case none, visit(wait: TimeInterval, length: TimeInterval) }
struct Rule { let id: RuleID; var name, symbol; var coverage: Coverage; var lists: [ListID]; var clauses: [Clause]; var opening: Opening }
struct AppList { let id: ListID; var name: String; var count: Int? }   // nil = never picked
struct Setup { var lists: [AppList]; var rules: [Rule] }               // everything the app can change
struct RuleSettings                                                     // the numbers that aren't in a rule, such as bedtime

struct Facts          // what has been read or counted: waking, health, places, use, visits, pauses
enum Evaluator { static func evaluate(_ rule: Rule, setup: Setup, facts: Facts, now: Date, calendar: Calendar) -> RuleResult }
struct RuleResult     // status, each condition's answer, explanation and "Opens when…", nextChange, countsUse
struct ShieldPlan     // adds up every blocking rule, within iOS's limits
enum SleepAnalyser, struct WakingClock, enum EyesTracker, enum VisitTracker   // pure functions
```

`EyesTracker.tick(use:)` must reject impossible ticks: iOS often reports every threshold as soon as monitoring starts. If less than half the claimed use (less 30 s) has passed since `countingSince`, ignore it and everything after it, and start a new counter 2, 4, 8 then 16 min later. Half, because apps side by side on an iPad both count.

### Shared (needs Screen Time frameworks)

- `SetupStore` keeps `Setup` in `setup.json`. Only the app writes it, and only the app makes it the first time. Until then the extensions leave the shields alone.
- `StateStore` keeps `Facts` in `state.json`. Both are in the App Group, written atomically, and locked only while being changed.
- `SelectionStore` keeps what is in each list, under `selection.<list id>`.
- `ShieldEngine.refresh(reason:)` evaluates every rule, shields the result and reschedules wake-ups. `Scheduler` is the only code that touches `DeviceActivityCenter`.
- `EventLog` is capped at about 200 KB. `ShieldText` has the words for shields.

**Shields are worked out for all rules together.** Apple allows 50 apps, 50 websites and 50 categories, plus 50 exceptions. Other developers report that this counts across everything an app shields ([normal #178](https://github.com/normalengineering/normal/issues/178), [freedomfrom #83](https://github.com/SamuelColacchia/freedomfrom/issues/83)), and that going over switches blocking off without an error. So `ShieldPlan` adds up every blocking rule, counts duplicates once, keeps the first 50 in a fixed order with the hardest rules first, and logs how many were left out. It is written to three stores: `nightcore.picked` for picked things, `nightcore.visitable` for categories in rules where waiting works (the only ones with exceptions for visits), and `nightcore.everything` for "everything except" rules.

- When several rules block the same app, the shield shows the hardest to clear: rules with only conditions, then ones about health, then use, then ones where waiting works.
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

The buttons follow from the rule:

| Rule has | Primary | Secondary |
|---|---|---|
| the use condition | Start break, or clears at once if already rested | none |
| waiting as its way through | Wait 15s, then clears by itself (Open is the fallback) | OK |
| a health or waking condition | Check now: opens the app, which reads Health and refreshes | OK |
| none of these | OK | none |

Opening the app uses `.openParentalControlsApp`. Before returning it, write a `PendingAction` with a timestamp to the App Group. The app acts on it when it becomes active and ignores it after 2 min.

### App-only services

- `HealthService`: reads sleep, Time in Daylight, workouts and mindful sessions; observer queries registered at launch with immediate background delivery; when the store is locked it keeps the previous facts. Workout and meditation minutes add up; overlapping samples from two sources are merged, not double-counted.
- `PlaceService`: `CLMonitor` over saved places (`Place { id, name, latitude, longitude, radius }`, default 150 m, up to 20), re-created at every launch, plus one location check on foreground. Needs Always permission. Places stay on the device.
- `BreakController`: runs the 30 s break, its Live Activity, and a background task so it finishes if the app is left. Ends with a local notification if the app isn't in front.
- `EndVisitIntent`, `PauseRuleIntent`, exposed through App Shortcuts.

### Screens

Plain SwiftUI `List`s in the style of Emocore, using the existing icon and accent colour.

1. **Home**: a row per rule with its status in words, what will change it next, and Add a rule. Then Lists, Places, Set-up, and Diagnostics.
2. **Rule**: the rule in a sentence, its conditions with live values, its lists, Edit, and "Turn off for 1 hour" / "Turn back on".
3. **Rule editor**: name, symbol, lists, "When all of these are true", way through, and Delete.
4. **Lists**: add, rename, choose apps, see which rules use one, and delete if none do.
5. **Places**: list, add from current location or by moving a map, name, radius, and which rules use it.
6. **Set-up**: Screen Time, Health, Location, Notifications, each with its state and one button. Shown at first launch.
7. **Diagnostics**: raw facts with ages, scheduled activities, event log, refresh, share log. This is how problems get reported, so it matters.
8. **Break**: full-screen countdown.

### Push service

`worker/` is a Cloudflare Worker that starts the break's Live Activity. The app saves its push-to-start token in the App Group. The shield sends the token and the break's start and end to `POST /break`, and the Worker signs a request and passes it to Apple. It stores nothing. A caller needs a device's token, and can only show that device a break countdown, at most 6 times a minute.

- The address is in the `PUSH_SERVICE_URL` secret and is built into the shield action extension. Without it, builds have no push entitlement and behave as before.
- The app ends the Live Activity when iOS starts it in the background. If iOS doesn't, it says the break is over until the app is next opened.

## Verification

- `NightcoreCore` has unit tests that run on Linux.
- `.github/workflows/build.yml`: a cheap Ubuntu job for the package tests, then a macOS job building the app for the simulator without signing. This is only a compile check.
- `.github/workflows/testflight.yml`: tests the package, then archives, signs, checks the entitlements and uploads to TestFlight. The archive is unsigned, so that no development certificate is needed. When its secrets are set, it replaces the simulator build on pushes, so each push compiles once.
- Things only a real device can answer are listed in `docs/DEVICE-TESTS.md`.

## Shipping

The owner has no Mac, so everything runs on GitHub Actions: pushes to `main` and branches beginning `preview/` upload to TestFlight, signed through an App Store Connect API key. Xcode Cloud isn't used, because its first set-up needs Xcode. Set-up steps are in `docs/SHIPPING.md`.
