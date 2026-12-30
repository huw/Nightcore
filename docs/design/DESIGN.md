# Design

What the owner has approved, and what is still open.
The mock-ups are in the "Nightcore design" canvas: https://claude.ai/artifact/Y14BiwN1yvXgwTUx7EwxQJ (only the owner can open it).

## Approved

- **Colour:** Ultraviolet (blue, violet, magenta), replacing the old purple-to-teal gradient.
- **App icon:** thick white cat-ear headphones with no extra detail, on the Ultraviolet gradient with plain stars a little darker than the background.
- **Symbol in the app:** the flat cat-ear headphones, `CatHeadphones` in the asset catalogue. It is deliberately slimmer than the app icon.
- **Live Activity:** the owner "generally" likes the layout. The symbol and colours change as above.

## Not approved yet

- **Home:** the mock-up puts the rule that is blocking in a large card at the top, with the other rules below. The owner has seen it but has not commented on it.
- **Break screen:** the layout has been seen and not objected to. The version with the new symbol is on the canvas under "New symbol in the app".
- **Not designed:** the shields for the six rules, Rule, Places, Set-up, Diagnostics and iPad widths.

## Files

| File | Use |
|---|---|
| `Nightcore/Assets.xcassets/AppIcon.appiconset` | Light, dark and tinted icons, 1024 px, opaque, Display P3 (tinted is greyscale) |
| `SharedActivity/Symbols.xcassets/CatHeadphones.imageset` | The flat symbol: a vector template image, so it takes any foreground style |
| `docs/design/icon-layers` | The icon's flat shapes, back to front, for building a layered icon in Icon Composer |

The app and the Live Activity share the symbol. The shield extensions don't include `SharedActivity`, so they will need it added when their design is settled.

The icons are flat images with the glass look drawn in. A layered `.icon` file would let the system draw real Liquid Glass, but it needs Icon Composer on a Mac. If you build one, use the shapes in `icon-layers` with the background gradient below, and turn off anything that doubles the shading.

## Gradients

Display P3 red, green, blue, evenly spaced from top to bottom.
They were mixed in OKLCH, so use all seven stops: two end colours alone would give a duller middle.

| Position | Background | Surface | Symbol |
|---|---|---|---|
| 0 | 0.813, 0.282, 0.982 | 0.694, 0.108, 0.859 | 0.813, 0.282, 0.982 |
| 1/6 | 0.703, 0.271, 0.995 | 0.636, 0.151, 0.927 | 0.703, 0.271, 0.995 |
| 2/6 | 0.593, 0.257, 0.997 | 0.570, 0.194, 0.981 | 0.593, 0.257, 0.997 |
| 3/6 | 0.489, 0.237, 0.997 | 0.488, 0.229, 0.996 | 0.505, 0.285, 0.997 |
| 4/6 | 0.394, 0.223, 0.996 | 0.395, 0.225, 0.994 | 0.432, 0.320, 0.998 |
| 5/6 | 0.297, 0.217, 0.986 | 0.297, 0.220, 0.983 | 0.360, 0.351, 0.998 |
| 1 | 0.177, 0.222, 0.960 | 0.177, 0.222, 0.960 | 0.269, 0.372, 0.993 |

- **Background:** decoration with no text on it, such as the app icon.
- **Surface:** anything with white text on it: the light break screen, the light Live Activity and the light Home card. White text has a contrast of at least 4.8:1 everywhere on it.
- **Symbol:** the symbol on black or near-black. Fit the gradient to the symbol's own bounds, not to a larger frame, or most of it turns blue.

## Other colours

| Use | Display P3 | Notes |
|---|---|---|
| Accent on dark | 0.857, 0.463, 0.995 | Timer text and progress bars on black |
| Accent on light | 0.549, 0.207, 0.989 | About 5:1 on white. A suggestion: the owner has not seen it. The current `AccentColor` is too pale for text on white |
| Dark break screen | sRGB `#0C0814` | |
| Dark Live Activity | sRGB `#140E22` | |

## Break screen

- It exists only in the app. A shield can show only an icon, title, subtitle, colours, a background blur and up to two buttons, so it can't show a countdown.
- The symbol fills from the bottom to the top over the 30 seconds. The unfilled part is white at 22% opacity.
- Light: white symbol on the surface gradient. Dark: symbol gradient on the dark colour.
- With Reduce Motion, move the fill once a second instead of smoothly.
- Text: "Look at something far away", the time left in rounded digits, then "Close". When finished: "Break done", "You can go back to your apps.", "Done".

## Live Activity

- **Lock Screen:** symbol, "Look at something far away", "Eye break", the time left, and a progress bar below.
- **Compact:** symbol on the left, time left on the right.
- **Minimal:** a progress ring around the symbol, and a tick when finished.
- **Expanded:** symbol and time left on top, then the text and the progress bar.
- **Finished:** "Break over", "You can go back to your apps." and a tick.
- Use the system's timer text and timer progress views. The filling symbol can't animate in a Live Activity, so it stays whole there.

## Rules for every screen

- Never show a status by colour alone: always add a symbol or words.
- Show screen use in steps of 5 minutes, because the app can't know it exactly.
- Use native controls, SF Symbols and Dynamic Type, and give the symbol a VoiceOver label only where it carries meaning.
