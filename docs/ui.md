# Screens

**Coming in stage R:** the plan below (T064), and a quality setting of low, medium and high with a switch for each effect in Settings (T066). Until T064b and T064c are built, the rest of this file describes the app. After it, T064b rewrites "Look of the screens".

## Plan: screens that belong to the open worlds

The owner said yes on 2026-12-31. It replaces thin glowing lines on dark fills. They also said yes to the pictures of T064a.

**Idea:** the world is the screen. The open place comes first, and buttons look like things from it: a wooden sign with snow on top in the snow village, a lantern board by the lake.

| Screen | Design |
| --- | --- |
| Home | Full view of the place last reached, with sky, far land and slow weather. Name at the top, best distance, one large Play sign in reach of a thumb, World select and Settings as small round buttons with a word |
| Playing | Almost empty. Balls and distance on one small plate at the top, pause at the top right, power-up at the bottom right |
| World select | A path to scroll along, with a small picture of each place. Places not reached are in fog, with a lock and the word "Locked" |
| Paused | The world stays visible and calm. Resume is the main button, below it Restart, Home and the switches |
| Game over | The distance in large numbers, then best distance and the place reached. Play again is the largest button |
| Settings | Simple rows with large switches, and the picture quality |

- **Changes with the world:** background, weather, colours, and material and outline of the main button.
- **Never changes:** where things are, the text font, the icons and all display rules of this file.
- Every text lies on a solid plate with at least 4.5 to 1, on snow, at night and with large text.
- No heavy effect runs behind a menu. Weather there is a few points, and reduced motion stops it.
- What the player reads is distance, not depth, with the same numbers.

**The owner's brief for screens** (2026-12-31, to be kept in mind in all work on screens). Gameplay, controls and scoring stay unchanged. Where it differs from the plan above, the brief counts.

- **Look:** bright, clean, cheerful low-poly winter village, not photorealistic. Warm sun, soft blue shadows. This is w01; the other worlds use the same shapes of plates and buttons in their own material and colours.
- **Playing:** ball count top left, distance top centre, pause top right, streak ("combo") text. The middle stays clear for aiming. The power-up button stays bottom right.
- **Screens:** Home, Paused, Game over and Settings, all inside the safe area.
- **Parts:** frosted-glass panels, rounded corners, dark outlines, gold accents, snow caps on buttons, one bold rounded font whose licence allows commercial use.
- **Movement:** buttons squash on a tap, panels slide in, numbers count up. Reduced motion turns these off.
- **Gems** broken in play fly into the ball counter as a picture only. The count itself changes at once, as the rules say.
- **Settings:** effects quality, shake, flashes, sound and vibration, each by itself, beside music and reduced motion.
- Effects never hide glass or targets.
- **Frosted glass is imitated:** a nearly solid, pale plate with a frosty edge. A live blur of the 3D picture costs too much, and text needs 4.5 to 1.

**Settled by the owner:** no slow motion, but a short glow and a sound of its own at a new combo level. The order is scenery, glass break, gems, in-game screen, menus, world effects. The word on the screen is "Combo"; the rules still call it streak. The font is Nunito Black.

**The 12 effects of `docs/open-worlds.md` on screens** (the owner asked on 2026-12-31 to keep them in mind here). Buttons, signs and Home are pictures rendered by our scripts, so most effects are baked in there and cost nothing while a screen is shown. T064a shows them in its pictures.

| Effect | On screens |
| --- | --- |
| 1 Noise, 2 normal maps | Baked: grain, dents and carved edges on signs and plates. Never behind small text |
| 3 Roughness | Baked: ice and glass shine, wood and cloth do not |
| 4 Ambient occlusion, 6 soft shadows | Baked: soft shade under signs and in their corners, so that they stand in the place |
| 5 Sky light | Baked: signs have the sun and sky colour of their world. Warm evening only in evening worlds |
| 7 Reflections | Baked in the pictures of Home, only in worlds with water or ice |
| 8 Inner glow | Baked: snow on a sign, paper, wax, leaves |
| 9 Particles | Live, a few points: weather above Home, and a small puff in the material of the sign when Play is tapped |
| 10 Light beams | Baked in the pictures of Home, where the place has a lamp or low sun |
| 11 Motion blur | None. Menus are still |
| 12 Colour grading | The same colours as the world. Text and its plate are left out, so their contrast stays as measured |

- The switches and the quality setting (T066) act on the running game and on the live points of screens. Baked pictures stay the same in all settings.
- A sign is cut into ends and a middle, so that it grows with its text and its ends keep their shape.
- Button pictures of all worlds share the limits of `docs/assets.md`. T064a proposes their size and the total for 24 worlds.

## Parts and measures of the new screens (T064a)

**The owner said yes on 2026-12-31.** The font is Nunito Black instead of the Roboto in the pictures, and World select gets a path or map as its icon instead of the planet. The pictures show it: Home, Playing, World select, Paused, Game over and Settings in w01, Home in w14, and a sheet of the parts. `tools/assets/preview_screens.py` draws them, with parts from `preview_screen_parts.py` and places from `preview_screen_places.py`. They are drafts, not assets. All sizes are in dp, for a screen of 360 x 780.

**One idea:** every button is a clean plate with something of its world lying on top. In the snow village that is snow, in the paper town a folded paper awning. The main button is a thing of the place: a wooden sign, a long paper lantern. Shapes, places and icons are the same in all worlds.

| Part | Look | Size |
| --- | --- | --- |
| Main button | w01: wood with a golden edge, deep snow on top, cream text. w14: a lit paper lantern with dark lids and gold, dark text. One on each screen | 262 to 290 wide, 86 high without its snow. Never under 170 wide. Text 29 to 34 |
| Quiet button | Pale plate, corners of 18, a darker lower lip of 5, an icon of 24 and a word, a cap on the upper edge | At least 140 x 50, text 16 to 17 |
| Round button | The same as a circle. The power-up one is gold | 52, power-up 72 |
| Plate | Solid pale frost, nothing shows through: light above, a little bluer below, a white edge of 2 inside, two pale stripes, corners of 22 to 28. A cap on large plates only | Screen width less 16 on each side |
| Switch | Gold with the knob at the right when on, grey-blue with it at the left when off, always with the word On or Off | 56 x 32, the whole row of 56 can be touched |
| Choice of three | One bar with three fields, the chosen one gold | 48 high |
| Counters | Ball picture and count (30), and the distance (22), each on a pill. With 5 balls or fewer: red number and a red ring around the ball | 52 high |
| Combo | A gold pill under the distance: "Combo ×2" and 8 dots to the next level. Only while there is a streak | 34 high |
| Name | Two rows of thick letters with a dark line. Ice with snow on it in w01, lit amber in w14 | 322 wide, 250 on a small phone |

**Colours**

| | w01 | w14 |
| --- | --- | --- |
| Plate, above and below | #F6FAFE, #DCE9F6 | #F3E9F7, #D5C6EA |
| Lower lip | #A9C3DD | #9C86C4 |
| Text, quiet text | #10263B, #38506A | #26123F, #4B3569 |
| Text on the main button | #FFF6E3 | #3A1238 |
| Switch off | #B4C6D8 | #B4A6CE |
| Dark line, 2.5 wide | #0E2233 | #150C2E |
| Veil over the world behind a menu | #BCD6EE | #3A2654 |

The same in all worlds: gold #F5B52E with its lip #B97A10, and red #B3122A for few balls. The other 22 worlds get their colours in `style.json` after the yes, with a check of the contrast.

**Where things are**

- Safe area in the pictures: 34 at the top, 24 at the bottom. The app takes the real one of the phone.
- Home: name, best distance, open view, main button with its middle at 80% of the height, then Worlds and Settings side by side. The small round buttons of the plan became wide ones, because their words need a plate.
- Playing: counters and combo end at 135 from the top. The way in the middle stays free. The distance is in the middle of the screen as long as it fits there. Beside three-digit balls a long distance moves to the right. With large text the count grows by at most 15%, and the distance as far as there is room.
- World select: a snowy path from the first world, at the bottom, up into the fog. A locked world is pale and has a lock and the word "Locked". A gold ring and a ball mark the world where the last run ended.
- Paused: 42% veil over the still game. Game over: the same veil, the distance at 72, and smaller if it is long. Settings: 55% veil over the picture of Home, and "Single effects" opens a page of its own (T066), which is not drawn yet.

**Movement**

- Tap: the button gets 8% lower and 4% wider, sinks by 3 and gets 7% darker, in 0.08 s, and springs back in 0.15 s. This is a transform of the same picture.
- Plates slide in from below in 0.25 s. Numbers count up in 0.6 s.
- A gem flies to the ball counter in 0.45 s, on a curve around the middle and beside the combo, with 2 sparkles at a time. The count is already right when it starts.
- Reduced motion turns all of it off.

**Picture or drawn by Flutter**

| Part | How | Size in pixels | Measured |
| --- | --- | --- | --- |
| Main button of a world | Picture, cut into two ends of 252 and a middle. Its shadow is in it | 900 x 408 | 20 to 23 KB |
| Cap for quiet buttons, for large plates, for round buttons | 3 pictures. The first two are cut into ends and a middle | 516 x 120, 1050 x 156, 216 x 120 | 27 to 34 KB together |
| Name of a world | Picture | 990 x 570 | 66 to 74 KB |
| Small picture for World select | Picture | 400 x 400 | About 10 KB, estimated for real pictures. The flat sketches have 3 to 4 KB |
| Picture of Home | Picture, with the effects baked in | 1080 x 2340 | 121 to 197 KB |
| Gem and ball | Pictures, one each for all worlds | 120 x 120 | 7 KB together |
| Plates, pills, switches, choice, path, dots, veil, sparkles, all text | Drawn by Flutter and painted once into a picture where they are above the game | | 0 |

- As WebP with quality 82, this is about 0.14 MB for each world beside its picture of Home, so **about 3.4 MB for 24 worlds**. The pictures of Home stay under the 7.2 MB that `docs/assets.md` already plans for them. All assets together then have about 40 MB of the 45 MB.
- Only the parts of the world on the screen are in memory. The largest are the picture of Home with 10 MB and the name with 2.3 MB.
- The limits for calm, dark parts in the picture of Home in `docs/assets.md` are no longer needed, because all text has its own plate. T064b changes that rule.

**Font:** the pictures use Roboto Black from the Flutter SDK (Apache licence 2.0, its file lies beside it), with a line of the same colour and round joins around each letter. Flutter can draw that too. No font of macOS is in any picture. A truly round font would suit better, but has to be downloaded, which the owner must allow. Candidates, licences from memory and **not checked**: Nunito Black and Baloo 2 ExtraBold, both SIL Open Font License 1.1. After a change of font all widths have to be checked again, and the name rendered again.

**Icons** are those of the game, shown with thicker lines to go with the letters: about 20 instead of 14 of their 192 pixels. They have to be made again that way.

**Measured in the finished pictures:** each text against the least favourable pixel behind it, with 4.5 to 1 as the limit.

| Screen | Least contrast | Where |
| --- | --- | --- |
| Home w01 | 5.4 | Play |
| Playing | 9.1 | Combo |
| World select | 6.9 | The note below the title |
| Paused | 5.4 | Resume |
| Game over | 5.4 | Play again |
| Settings | 6.8 | The word Off |
| Home w14 | 7.5 | Play |
| Home w14 with text of 130% | 6.7 | Play |

- Smallest thing to touch: 52 x 52, and 96 x 48 in the choice of three. Smallest text: 13.
- Home and Playing also pass on 720 x 1280 and with text of 130%. Playing passes with 104 balls and 38,124 m. "Clockwork Drop" fits in World select and "Lagoon Lanterns" in Game over.
- Not checked: the other screens with text of 130% or on a small phone, where they have to scroll, the 22 other worlds, and anything on a phone.
- **Names of worlds** in the pictures are the proposals of `docs/style.md`. The names in the app are still the old ones.

## Flow

- Home -> Playing, World select, Settings
- World select -> Playing
- Playing -> Paused, with the pause button, Android back, or when the app is no longer in front
- Paused -> Playing, after a countdown of 3 s, or at once with a new run (Restart)
- Paused -> Home
- Playing -> Continue offer, when no balls are left
- Continue offer -> Playing, when the ad completes
- Continue offer -> Game over, when declined, already used or timed out
- Game over -> Playing, Home or Settings. Settings goes back to where it was opened

Skip the continue offer when ads are off, no ad is loaded, or it was already used in this run.

## Screens

| Screen | Shows | Details |
| --- | --- | --- |
| Home | Logo, Play, best depth, World select, Settings | The logo is our own drawn lettering, now `lib/app/screens/game_name.dart`. Light runs over it every 7 s, but not with reduced motion. The world moves slowly behind the menu. Best depth is shown after the first finished run. World select comes with its own task |
| Playing | Ball count, depth, streak dots, power-up button, pause | Ball count top centre. Power-up button bottom right, only while a power-up is held or works |
| Paused | Resume, Restart, Home, switches for music, sound and vibration | Resume starts a 3-second countdown. Restart and Home give up the run, which then counts for nothing |
| Continue offer | Watch an ad for 15 balls, No thanks | Both buttons visible at once. Closes after 6 s |
| Game over | Depth, best depth, world reached, Play again, Home, Settings | Play again is the largest button, works within 1 s. A new best depth, in whole metres, says so and lights the well in the accent colour. A run that broke down is never one |
| World select | 24 worlds in a scrolling list, locked or unlocked | Shows each world's start depth and says the run does not count for best depth |
| Settings | Music, sound, vibration, reduced motion, privacy, credits | Changes apply at once and are saved. Privacy and credits open their own page. Privacy says what the game keeps, also for analytics (`docs/release.md`), and that nothing is sent. Credits list the licence of each package |

Home does not wait for the level files. They load right after it appears, and if Play is tapped before they are there, the run starts as soon as they are. Until then Home stays, more taps on Play do nothing, and a run is not started if the player has gone to Settings.

A first-time player reaches the first throw in one tap. There are no tutorial text screens.

## Look of the screens

The look is "Light in the dark" (`docs/style-old.md`): thin glowing shapes on dark fills, in the colours and shapes of the world last reached. The colours come from `openWorlds.screens` in `style.json`, and `open_screen` in `tools/assets/lib/looks.py` shows how. The app has a copy of them in `lib/app/screens/screen_look_data.dart`, and a test fails if it differs from `style.json`.

- **World last reached:** the world in which the last finished run ended, also if an earlier run got deeper. It is in the save as `worldReached`; before the first run, and in a save without it, it is 1. Home, Settings and its pages use it. The counters use the world that the run is in. Game over uses the world where its run ended and shows its name. A run that broke down does not change the saved world.
- **Picture of Home:** `assets/home/wNN_home_01.webp`. A world has one only if it is in `ScreenLook.worldsWithHomePicture`. Without one, or if it cannot be loaded, the app draws the first landmark flat, in the colours of the style file.
- **Endless:** each room has the colours of its own world, with the button and letters of the kit that gives its ground. The counters and the pause panel change with each room. Home and Settings have the look of the room where the last run ended: the save keeps the seed and the room as `endlessReached`. In an older save without it they have the look of world 24. Game over names the world of the room where the run ended by its light and its kit, such as "Azure Dunes" (`endlessWorldName` in the translation file). If the seed or the room is not known, it says "Endless".

**Five parts build every screen.** Only colours and the outline of the main button change from world to world.

| Part | What it is | Size |
| --- | --- | --- |
| Main button | The outline of the world, a dark fill, a glowing line of 2.5 dp and its extra strokes. One on each screen | At least 72 dp high and 200 dp wide, or 136 x 136 dp for a round one |
| Quiet button | A pill with a dark fill and a thin line without glow | At least 48 dp high and 120 dp wide |
| Panel | A dark fill with cut corners and a thin line, for lists and results | As wide as the screen, less 16 dp on each side |
| Switch and round button | A circle or short pill with a dark fill. On: filled with `line`, dark mark. Off: only the line. The state is also written as text | 48 x 48 dp to touch |
| Name | SMASHWELL as thin glowing strokes, with the letter style of the world | On one line, 80% of the width |

**Text can always be read:**

- Every text lies on a dark fill, also SETTINGS, the best depth and the counters. No text lies straight on the world. Only the name may, and the picture of Home is at most 0.35 light (OKLCH) behind it. Only stars, 0.2% of the pixels there, may reach 0.5.
- The fill is 84% clear of what is behind it on screens and 82% above the game. The contrast is at least 4.5 to 1 even with pure white behind the fill. The loader measures it for every world.
- All words and numbers are real text in the bold font, at 100% to 130% of the system size. Only the name is drawn.
- A button grows with its text. The outline stretches, but its ends keep their shape. If the text is wider than 62% of the outline, the button gets wider first, then the text goes on two lines, and never gets smaller than 16 dp.
- The glow lies outside the line, never behind text. It is painted once into a picture. There is no blur while a screen is shown.
- Colour is never the only sign. The main button is also the largest and lowest one, and a locked world also has a lock and a word.

**Screen by screen:**

| Screen | Look |
| --- | --- |
| Home | The first landmark of the world stands in its open place, with the ball in front. From top to bottom: name, best depth on a small fill, the open view, Play, then World select and Settings side by side as quiet buttons. Play has its middle at 75% to 80% of the height, in reach of a thumb |
| Playing | Ball count and depth share one dark fill at the top: the count at 44 dp in `text`, the depth at 20 dp in `number`. Streak dots lie on its lower edge while there is a streak: one for each gem up to the next level, filled for those broken, with "×2" to "×4" in front from the first level on. At the highest level all stay filled. Pause is a round button at the top right, 48 dp. The power-up one is at the bottom right, 72 dp: it glows while one is held, and while one works a ring in `secondLine` runs out around it, with the seconds as a number. Its drawing is the outline of the model: a feather, a ball with 8 spikes for Burst, or a drop for Rain. Nothing else is on the picture |
| Paused | The game stays visible under 60% of the haze colour. One panel with Resume as the main button, then Restart and Home side by side, then the switches in a row. The countdown is a large number on a dark circle above the middle, without haze, so that the player sees what is ahead |
| Continue offer | The same panel. Both buttons have the same size, and a thin line around the panel runs out in 6 s |
| Game over | The depth in large numbers on a panel, then best depth and world reached, Play again as the main button, Home and Settings side by side as quiet ones. A new best depth lets the name of the world and the line of the panel glow in `secondLine`. The name of an endless world has the colour of its light instead, with and without a new best depth, because it says that colour; if the light has less than 4.5 to 1 of contrast on the panel, it has `text`. The glow of the name is only for panels over the haze: with pure white straight behind the panel, its contrast is too low |
| Settings | One panel per group, one row of at least 56 dp per setting, with the name at the left and the switch at the right. The whole row can be touched. The background is the picture of Home under 70% of the haze colour |
| World select | A scrolling list of rows, 96 dp high. Each row has a cut of that world's Home picture at the left, and the name and start depth on a dark fill in that world's colours. A locked world shows its outline in grey, a lock and "Locked", and its picture at 25% brightness |

- **Background:** each world has one picture of Home, made by a script. It moves by at most 12 dp, slowly, with a few points of light above it. Reduced motion keeps both still. So Home stays cheap while the first run is prepared.
- While playing, only the ball count is large, and nothing sits in the middle of the screen.
- A change of a number is shown by a short movement, under 0.2 s, which reduced motion turns off.
- Drawings with many parts are painted once into a picture. So are the numbers above the running game, again only when they change.
- Nothing looks like a default Android control.

## Display rules

- Portrait only. Text and buttons stay inside the safe area.
- Touch targets are at least 48 dp. A tap on a button never throws a ball.
- Buttons, rows and switches play the menu sounds of `docs/audio.md`. Those of a run do not.
- When Home, Paused, Settings or a page of Settings appears, it takes no touches until no finger was down for 0.4 s, so a double tap does one thing. Taps from a screen reader always work.
- Touches in the first 0.4 s after a run appears do nothing, so the second tap of a double tap on Play, Play again or Restart throws no ball. Later taps throw, however fast they come.
- Touches in the countdown do nothing. A touch up to 8 dp beside the pause button or 16 dp beside the power-up button does nothing either.
- A press that began less than 0.4 s after a power-up was collected does not use it, because the player may be tapping where the button appears.
- A pause drops every touch that is down on the run. Such a finger uses no power-up and throws no ball when it lifts, also after the countdown.
- A tap throws when the finger goes down. In Android's gesture areas at the screen edges it throws when the finger lifts, and not at all after 0.5 s or a swipe, so a back swipe costs no ball.
- A new ball is hidden for its first 0.75 m and fully visible at 2.5 m, about 0.08 s after the tap, so it does not flash in front of the camera. The ball count changes at once.
- When a run ends, the well stays in view for 0.8 s before game over. Taps then do nothing, and the run cannot be paused.
- The ball count turns red and pulses at 5 or fewer.
- Gem types differ by shape as well as colour.
- Text contrast is at least 4.5:1, measured with white behind the dark fill. With few balls left, the count turns red and the ball gets a red ring.
- Layout survives a system font size of 130%.
- Reduced motion turns off shake, pulsing, glints and the flash of explosions and slows rotating backgrounds. It is on if the player or the phone asks for it. If the phone does, the switch in Settings is on and fixed, and says why.
- Best depth is the deepest run that ended by the rules on this phone. A run that broke down, was given up or began in a later world does not count.
- All text is in `lib/l10n/app_en.arb`. No player-facing text in code.
- The Android back button pauses during play and in the countdown, and goes back elsewhere: from Paused to the countdown, from game over to Home. In the first 0.4 s of Paused, and while it is pressed again and again, it does nothing. Only from Home does it leave the app.
