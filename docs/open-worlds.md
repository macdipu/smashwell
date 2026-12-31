# Real open worlds

The owner's plan of 2026-12-31. It replaces "Light in the dark" as the look of the game. Tasks: "Stage R" in `TASKS.md`.

**Goal:** the player flies forward through open places with sky, a horizon and weather. Forward, not down: the owner said so on 2026-12-31. No world looks like a pipe, and no two look alike.

**Status:** planned. Nothing of it is built. Until T060 has rewritten `docs/style.md`, this file wins where the two disagree about look, light, places or weather. Contrast limits, sizes and the free middle in `docs/style.md` and `docs/assets.md` still hold.

## What must not change

Gameplay, controls, physics and scoring. Nothing in `packages/smashwell_core`, `balance.json` or `assets/levels/` changes for the look. Weather is only a picture: it never pushes a ball. The wind zones of the rules stay what they are, and must still be told apart from weather.

## Why it looks like a pipe today

- Only w02 has an open place. All others draw the walled well (`KitLibrary.made` is `{2}`).
- The camera looks straight down the fall line, and the ground lies flat across it. So there is never a horizon, and frames and rims become rings inside each other.

## The turned world

The line of play, straight down until now, points forward over the land.

- **Turn the scenery, not the play.** Glass, gems, balls, the camera and `slopeAt` stay in scene space as they are (`y = -depth`, top of the screen is -z). Only ground, landmarks, sky and weather get another "up", turned towards the top of the screen. So a tap still gives the same throw.
- **Slope:** the angle of the flight line below the horizon. 0 to 10 degrees, 5 by default, so it reads as flying forward. The vertical field of view is 75 degrees and stays, because aiming and the fairness check use it. So the sky takes the top 50% of the picture at 0 degrees, 44% at 5 and 39% at 10. Peaks and trees reach into it.
- **Far panes and gems** now stand in front of the horizon, in the middle of the picture. Haze keeps that place calm, and T060 checks the contrast there, against the sky as well as the land.
- **In the rules the way is still called depth**, and nothing there is renamed. What the player reads becomes distance: "Depth" and "Best depth" turn into words for distance in the translation file (T064). The numbers stay the same.
- The slope is fixed within a world. Between worlds, haze or cloud covers the change. No loading screen (F7).
- **Panes** stand across the path like gates, held by something of the place: posts, ropes, branches, rock. Never by round frames that line up into a tube.
- **Free middle:** as now, nothing nearer to the axis than 3.3 m, except what holds a pane.
- **Moving scenery:** pieces come from the haze, pass at the sides and below, and repeat without a visible order. The land follows the path, so its distance below stays about the same.
- **Shards and gem pieces** fall towards the new "down", the bottom of the picture. They are only a picture, so this changes no rule. Balls keep the path of the rules, where gravity makes them a little faster along the flight line.

## The 24 worlds

First proposal. T060 checks and settles it. Keys, depths and obstacles stay as in `docs/levels.md`. The names in the game stay until T060 proposes new ones and the owner agrees: "Dawn Well", for one, no longer fits.

| Key | Place | Hour and weather | View |
| --- | --- | --- | --- |
| w01 | Snow village in a mountain valley | Clear morning, blue sky | Forward through the valley, over roofs |
| w02 | Giant mushroom forest | Night, mist | Between the stems |
| w03 | Stilt village on a lake | Warm evening, still air | Low over the water |
| w04 | Sea cliffs | Low sun, wind and spray | Along the cliff |
| w05 | Lava plain with volcanoes | Dark day, falling ash | Past volcanoes, along a lava river |
| w06 | Asteroid field | Starlight, no weather | Between large rocks, a planet as horizon |
| w07 | Ice lake with ice needles | Blizzard that opens up at times | Low over the ice |
| w08 | Yard of great machines | Dusk, smog | Between wheel towers |
| w09 | Mirror lake with stone gates | Still dawn, thin mist | Low over the water, through gates |
| w10 | Mountain pass | Thunderstorm | Through a narrow pass |
| w11 | Coral reef | Under water, sunbeams | Along a reef wall |
| w12 | Crystal plain | Eclipse | Towards one giant crystal heart |
| w13 | Terraced baths | Blue hour, steam | Over the terraces |
| w14 | Paper town | Festival night, lanterns in the air | Over folded roofs |
| w15 | Willow marsh | Light rain | Under hanging branches |
| w16 | City of cloth theatres | Sunset, light breeze | Between tents and banners |
| w17 | Honey meadow | Golden afternoon, pollen | Low over flowers |
| w18 | Fossil canyon | Hot noon, shimmering air | Through the canyon |
| w19 | High dunes | Sandstorm | Along a crest |
| w20 | Snow hills | Northern lights, light snow | Over a frozen river |
| w21 | City of aerials | Night, rain | Between towers |
| w22 | Flower gardens | Spring morning, petals | Over hedges and ponds |
| w23 | Town of books | Midnight, fog | Through an alley of shelves |
| w24 | Palace in the clouds | Sunrise above the clouds | Around towers |

- Neighbours must differ in place, hour, weather and view.
- w01 and w20 both have snow, and w07 has ice. They must differ clearly in light and shape.
- **Weather** is one system. A world only sets numbers: kind, amount, direction, colour, haze. Kinds: snow, rain, ash, sand, spray, pollen, petals, bubbles, mist, clouds, lightning.
- Reduced motion lowers moving weather and stops lightning flashes. No flashing faster than 3 times a second in any setting.
- **Endless** takes place, weather and light from the seed, as it does now with kits and colours. The same seed and room must give the same world.

## The 12 effects

The engine is Flutter with flame_3d 0.3.2 on Flutter GPU, for Android 10 and newer. The sources of the installed package show one colour pass with depth, one draw call for each part, and no built-in shadows, reflections or post effects. Its GLB parser reads the names of normal and occlusion textures, but its material does not use them. Read the source again before each effect.

They come one at a time, in this order, after gate R1. "Proper" means a real version in our own shader. "Fake" means a cheap picture of it.

| # | Task | Effect | How | Here it is for |
| --- | --- | --- | --- | --- |
| 1 | T070 | Procedural noise | Proper | Snow, rock, sand, wood, ground |
| 2 | T071 | Normal maps | Proper. Generated small textures laid on from three sides, as models have no tangents | Planks, rock, bark, dents in snow |
| 3 | T072 | Roughness maps | Proper | Ice, wet stone and glass shine; cloth, wood and moss do not |
| 4 | T073 | Ambient occlusion | Proper, baked in Blender. Red of `COLOR_0` has it already | Corners, under eaves and trees |
| 5 | T074 | HDRI sky | Fake: a small sky picture from our scripts for each world, for light and reflections | All worlds. Warm evening only where the hour says so |
| 6 | T075 | Soft shadows | Fake: baked for scenery, soft spots under moving things | Houses, trees, panes on the land |
| 7 | T076 | Planar reflections | Fake: mirrored sky and a few large mirrored shapes | w03, w07, w09 and other water or ice |
| 8 | T077 | Subsurface scattering | Fake: light that wraps around, and thin parts that let light through | Snow, mushrooms, leaves, cloth, paper, honey |
| 9 | T078 | Particles | Proper, in one batch with a fixed pool | Glass dust at breaks, and the weather kit |
| 10 | T079 | Volumetric light | Fake: see-through cones that only add light | Lamps, sunbeams, reef |
| 11 | T080 | Motion blur | Fake: subtle streaks at the edges. Off with reduced motion | Speed in later worlds |
| 12 | T081 | Colour grading | Proper, at the end of our own shader, without a pass | One look for each world |

**Skip:** real shadow maps, real mirrored renders, ray-marched light and blur of the whole picture. Each needs passes of its own, too heavy for the low phone (Snapdragon 680).

For each effect:

- It has a switch and a value for low, medium and high in Settings (T066). Low must hold 60 fps on the low phone.
- Report: how to compare before and after, two pictures from the same seed and moment, the cost in draw calls, triangles and memory, and in ms on a phone. An emulator or PC number must say that it is one.
- Then **stop and wait for the owner's yes** before the next effect.
- Do not add things a world does not have, only to show an effect.

## Limits

- 60 fps on the low phone and never below 45, 60,000 triangles, 200 draw calls, 300 MB memory, 60 MB download.
- The fullest Calm room of w02 already uses 192 draw calls and 55,168 triangles. So scenery, weather and effects need a budget of their own, which T061 proposes from measurements.
- If it is too slow, effects go first, then props, never what the rules need to show.
- Stylised, not photo detail.
- The owner's reference picture shows a snowy valley with wooden houses, firs and high peaks under a blue sky. It comes from another game, so it is for the mood only. Do not copy its layout, houses or colours, and do not put it into the repository.
- Every texture, sky and model comes from a script in `tools/assets/`. Nothing is downloaded, so there are no outside licences to list.

## Risks

- **Pale glass on bright snow.** T060 must show in a picture that glass, gems and balls pass their contrast limits in w01 by day. If not: later sun, blue shadows, or a darker line on glass edges.
- **Rain, fog and snow in front of gems.** Weather stays out of the play zone near the camera, or is thin enough to pass the same limits.
- **The rim.** Six panes in a row may still read as a tube. Judge it in moving pictures, not in one still.

## Answers the owner can still change

The owner said to go on with the plan on 2026-12-31 without answering these one by one. The defaults hold until gate R1.

| Question | Default |
| --- | --- |
| Is flying forward right, although it changes how the game feels? | Yes, the owner asked for it. Judged on the phone at gate R1 |
| Does the name Smashwell still fit without a well? | It stays. It was not cleared anyway (Q8 in `docs/decisions.md`) |
| Does this replace "Light in the dark"? | Yes. Some night worlds stay |
| Warm evening light everywhere (effect 5)? | Only in evening worlds, because each world has its own weather |
| Is the snow village world 1? | Yes |
