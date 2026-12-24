# Screens

## Flow

- Home -> Playing, World select, Settings
- World select -> Playing
- Playing <-> Paused
- Playing -> Continue offer, when no balls are left
- Continue offer -> Playing, when the ad completes
- Continue offer -> Game over, when declined, already used or timed out
- Game over -> Playing or Home

Skip the continue offer when ads are off, no ad is loaded, or it was already used in this run.

## Screens

| Screen | Shows | Details |
| --- | --- | --- |
| Home | Logo, Play, best depth, World select, Settings | The logo is our own drawn lettering, `lib/app/screens/glass_name.dart`. Light runs over it every 7 s, but not with reduced motion. The well moves slowly behind the menu. Best depth is shown after the first finished run. World select comes with its own task |
| Playing | Ball count, depth, streak dots, power-up button, pause | Ball count top centre. Power-up button bottom right |
| Paused | Resume, Restart, Home, sound switches | Resume starts a 3-second countdown |
| Continue offer | Watch an ad for 15 balls, No thanks | Both buttons visible at once. Closes after 6 s |
| Game over | Depth, best depth, world reached, Play again, Home | Play again is the largest button, works within 1 s. A new best depth, in whole metres, says so and lights the well in the accent colour. A run that broke down is never one |
| World select | 24 worlds in a scrolling list, locked or unlocked | Shows each world's start depth and says the run does not count for best depth |
| Settings | Music, sound, vibration, reduced motion, privacy, credits | Changes apply at once and are saved. Music comes with the music files (T025). Privacy and credits open their own page. Credits list the licence of each package |

A first-time player reaches the first throw in one tap. There are no tutorial text screens.

## Look of the screens

- Nothing on screen looks like a default Android control. Buttons, counters and panels share one style: slabs of see-through glass with thick slanted edges that catch the light. Titles and large numbers are drawn from the same cut glass as the name, in our own letters with a dark contour, and have no shade or box behind them. If a translation needs a letter that is not drawn, the font takes over for that whole text.
- Colours come from the current world: its stone behind, its dark colour on panels, its main colour on their edges and its accent for the main button and the best depth. Each world also has one ornament. `docs/style.md` has the list.
- While playing, only the ball count is large. The depth is smaller, and nothing sits in the middle of the screen.
- Numbers are bold and can be read at a glance. A change is shown by a short movement, under 0.2 s, which reduced motion turns off.
- Each screen has one main button. Everything else is quieter.
- Drawings with many parts are painted once into a picture. So are the numbers above the running game, again only when they change. Only the well moves, by stretching one picture of stone over a mesh, so that Home stays cheap while the first run is prepared.

## Display rules

- Portrait only. Text and buttons stay inside the safe area.
- Touch targets are at least 48 dp. A tap on a button never throws a ball.
- When Home, Settings or a page of Settings appears, it takes no touches until no finger was down for 0.4 s, so a double tap does one thing. Taps from a screen reader always work.
- A tap throws when the finger goes down. In Android's gesture areas at the screen edges it throws when the finger lifts, and not at all after 0.5 s or a swipe, so a back swipe costs no ball.
- A new ball is hidden for its first 0.75 m and fully visible at 2.5 m, about 0.08 s after the tap, so it does not flash in front of the camera. The ball count changes at once.
- When a run ends, the well stays in view for 0.8 s before game over. Taps then do nothing.
- The ball count turns red and pulses at 5 or fewer.
- Gem types differ by shape as well as colour.
- Text contrast is at least 4.5:1. Drawn titles and numbers have a dark contour that gives this contrast on any background. With few balls left, the count turns red and the ball gets a red ring.
- Layout survives a system font size of 130%.
- Reduced motion turns off shake, pulsing and glints and slows rotating backgrounds. It is on if the player or the phone asks for it. If the phone does, the switch in Settings is on and fixed, and says why.
- Best depth is the deepest run that ended by the rules on this phone. A run that broke down does not count.
- All text is in `lib/l10n/app_en.arb`. No player-facing text in code.
- The Android back button pauses during play and goes back elsewhere.
