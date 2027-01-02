# Nightcore
Nightcore shields apps on your iPhone and iPad using rules about time, place, health and screen use. Night time at home blocks your apps, mornings stay quiet until you've been up for a while or seen some daylight, and feeds take a little more effort to get into.

It's a personal app, built for one person. You make the rules in the app, and it shows you what each one is doing and why.

## The rules
You keep **lists** of apps and **places**, and make **rules** from them. A rule blocks one or more lists (or everything except them) while all of its conditions are true. Conditions can be about night, hours and days, places, time since waking, daylight, workouts, meditation, a Focus, or how long you've used your device without a break.

An app is shielded if any rule covering it is blocking. You can turn a rule off for an hour, after which it comes back by itself.

It starts with these rules:

| Rule | Apps | Blocks while all of these are true |
|---|---|---|
| Eyes | everything except its allowlist | you've had 30 minutes or more of counted use since the last rest |
| Night | everything except its allowlist | it's night (22:30 until waking) and you're at a night place, such as home |
| Morning | only the apps you pick | you've been awake for less than 1 hour, with less than 20 minutes of daylight |
| Earn the feeds | only the feeds you pick | you've done less than 30 minutes of workouts and less than 10 minutes of meditation since waking |
| Focus | only the feeds you pick | you're at a focus place, such as a library |
| Focus mode | only the apps you pick | a Focus with Nightcore's filter is on, such as Work |
| No Reddit at home | only the apps you pick | you're at home |
| Slow the feeds | only the feeds you pick | you haven't waited 15 seconds for a 5 minute visit to that app |

Earn the feeds, Focus and Slow the feeds share one list.

## Changing the code
The starting rules are in [`Rules.swift`](Packages/NightcoreCore/Sources/NightcoreCore/Rules.swift), and numbers that aren't part of a rule (such as bedtime) are in `RuleSettings`. The logic lives in `Packages/NightcoreCore`, which only needs Foundation, so you can test a change with:

```sh
cd Packages/NightcoreCore && swift test
```

## Building it
There's no Mac involved: GitHub Actions builds the app and uploads it to TestFlight, so every push to `main` or a `preview/` branch ends up on your devices. You'll need iOS or iPadOS 26.5 or later. If you're not me, you'll also need to change the team and bundle IDs.

- [Shipping](docs/SHIPPING.md): the one-off set-up, all in a browser.
- [Device tests](docs/DEVICE-TESTS.md): what still needs checking on a real device.
- [Plan](docs/PLAN.md): how it all works.
- [Ideas](docs/IDEAS.md): what could come next.

## Why the name?
Like [Emocore](https://github.com/huw/Emocore), it's named after a 'core' music genre. Nightcore is the genre of sped-up, pitched-up remixes of other songs, and this app is very interested in your nights. You can [learn more about it and listen to some Nightcore on Rate Your Music](https://rateyourmusic.com/genre/nightcore/).
