# Ideas

Proposals, not plans. Nothing here is built. They are in the order I'd do them.

## 1. Switches set by Shortcuts

A new kind of condition, "Gym mode is on", where you name the switch and Shortcuts turns it on or off. Shortcuts can already react to Wi-Fi, CarPlay, NFC tags, chargers, alarms and apps opening, so one condition would cover all of those.

- **For:** the most new rules for the least work, and no new permissions.
- **Against:** each needs a Shortcuts automation on each device, and if one doesn't run, the switch stays wrong. An optional "turns off after" time would limit that.

## 2. Focus Filters that choose rules

The filter now has one setting, Block apps. It could choose which rules to turn on instead, so that Work and Sleep block different things.

- **For:** no automations to make, and it works on every device the Focus reaches.
- **Against:** existing filters would need setting up again.

## 3. Daily limits, and more than one use counter

"Reddit for 20 minutes a day", or "a break every 30 minutes, and a longer one every 2 hours". Each limit needs its own counter.

- **For:** it's the biggest thing the conditions can't say now.
- **Against:** the most work. iOS allows 20 scheduled activities and Nightcore uses up to 9, so about four more counters would fit. iOS also reports false use when a counter starts, which each one would have to handle.

## 4. Your own pause for each rule

Every rule now turns off for 1 hour with one tap. Each could have its own length, a wait first, a limit per day, or no way to turn it off.

- **For:** the one-tap pause is the easiest way round every rule.
- **Against:** a strict rule with a mistake in it is hard to escape, so "no way to turn it off" should still end at the next morning.

## 5. Editable times

Bedtime (10:30 pm), the assumed waking time (9:00 am) and the rest that counts as a break (5 minutes) are still in the code. They could go on a settings screen, with a different bedtime at weekends.

- **For:** small and safe.
- **Against:** little, unless you rarely change them. Hours and days already covers most of it.

## 6. Calendar

"While an event with *focus* in its name is on."

- **For:** useful for planned work.
- **Against:** another permission, and iOS won't wake the app when an event changes, so late edits would be missed until the next hourly check. A Shortcuts switch may do.

## Decided against, for now

- **"Or" inside a rule.** Two rules sharing a list do the same thing, and the editor stays one flat list.
- **Syncing lists between devices.** Apple's tokens for apps only work on the device that made them.
- **Splitting a long list over several shields.** The limit of 50 is reported to cover the whole app, so it wouldn't help. Ticking a category counts as one.
