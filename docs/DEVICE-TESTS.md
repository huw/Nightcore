# Device tests

Things only a real iPhone or iPad can answer, because iOS decides when to wake the app and doesn't promise much. Diagnostics in the app has the raw facts, scheduled activities and event log, so share that log when something's off.

Install the build from TestFlight (see [SHIPPING.md](SHIPPING.md)). There's no Mac attached, so there's no console or debugger to fall back on.

## Set-up

- [ ] Screen Time, Health, Location (Always) and Notifications can all be granted from Set-up.
- [ ] Each rule's app picker saves, and is still there after restarting the device.
- [ ] After updating, the old rules, lists and places are all still there.
- [ ] A rule can be added, edited and deleted, and a list can be shared between rules.
- [ ] Picking more than 50 apps or websites shows a warning.
- [ ] "Everything except" rules block other apps and websites, and leave the allowlist open.

## Shields and buttons

- [ ] Each rule shows the right title, text and buttons.
- [ ] "Check now" opens the app, and it does the right thing when it gets there.
- [ ] With several rules blocking one app, the shield shows the hardest to clear: night, focus, Reddit, morning, earn the feeds, eyes, then slow the feeds.
- [ ] No app shows iOS's own grey shield instead of Nightcore's.
- [ ] "Turn off for 1 hour" clears the shield, and the rule comes back by itself with the app closed.

## Waking and time of day

- [ ] Night starts at 22:30 with the app closed.
- [ ] It ends when a real sleep session is recorded, and how long after waking that takes.
- [ ] With no sleep data, it ends at 09:00.
- [ ] A nap or getting up in the night doesn't count as waking.

## Health

- [ ] Sleep, Time in Daylight, workouts and mindful minutes reach the app while it's closed, and how late they are.
- [ ] A locked phone keeps the previous values instead of losing them.
- [ ] Two sources recording the same workout or meditation aren't counted twice.
- [ ] The iPad gets the same Health data soon enough to be useful.

## Places

- [ ] Arriving at or leaving a saved place updates Night with the app closed. Leaving home at 2 am should unlock.
- [ ] Arriving at a focus place blocks the Focus apps within a few minutes with the app closed, and leaving unblocks them.
- [ ] Reddit is blocked at home at any time of day, and opens when you leave.
- [ ] With Nightcore closed, turning on a Focus with its filter blocks the Focus mode apps, and turning it off unblocks them. Switching straight to a Focus without the filter unblocks them too.
- [ ] After updating, places saved earlier are still there.
- [ ] This still works after a restart, and after swiping the app away.

## Eyes

- [ ] With the push service set up, "Start break" shows the Live Activity without opening the app. The log has the answer and how long it took.
- [ ] The expanded Live Activity isn't cut off, and it goes away after the break.
- [ ] With a place or time condition added, use elsewhere doesn't count.
- [ ] The shield appears after 30 minutes of counted use, not noticeably earlier.
- [ ] Putting the device down for 5 minutes or more restarts the count, and normal use doesn't.
- [ ] "Start break" shows the 30 second countdown and Live Activity, then clears the shield.
- [ ] With the app closed, the shield clears by itself when a break ends.
- [ ] The countdown finishes if you leave the app, and a notification arrives.
- [ ] After 5 minutes or more behind the shield, it clears by itself or on the first press.

## Slow the feeds

- [ ] The first tap starts the wait, and the shield redraws to say when it opens.
- [ ] After 15 seconds the shield clears by itself. The log says whether the wait or the `visit` schedule did it, or that iOS ended the wait early.
- [ ] If it doesn't clear, tapping Open does it.
- [ ] Reopening within 5 minutes doesn't ask you to wait again.
- [ ] The app opens properly on a device with more than 50 websites in the list. Its websites open too, until the visit ends.
- [ ] The shield comes back after 5 minutes, including while you're still in the app.
- [ ] This works for a website, and for an app that's covered by a picked category.
- [ ] A Shortcuts "When app is closed" automation running End Visit ends the visit.

## Wake-ups

- [ ] Scheduled one-shots (which start in the past) fire at their end time.
- [ ] The hourly heartbeat fixes a shield that was left in the wrong state.
- [ ] The monitor extension doesn't get killed for using too much memory.
- [ ] After a restart, shields are right once the device has been unlocked.
