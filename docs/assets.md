# Asset pipeline

Agents make every asset by writing and running Blender Python scripts. No person makes, edits or approves one. Exceptions: the text font (open licence) and store screenshots (captured from the running game).

## Asset list

| Asset | Count | Name | Output |
| --- | --- | --- | --- |
| Far ground | 24 | `w07_ground_01.glb` | GLB |
| Landmarks | 2 or 3 per world | `w07_mark_02.glb` | GLB |
| Frame of a pane | 24 | `w07_frame_01.glb` | GLB |
| Props of an open world | 3 to 5 per world | `w07_thing_04.glb` | GLB |
| Picture of Home | 24 | `w07_home_01.webp` | WebP, 1080 x 2340 |
| Old: shaft wall sections | 4, only world 1 | `w01_wall_03.glb` + `.json` | GLB, JSON |
| Old: props in niches | 3, only world 1 | `w01_prop_02.glb` | GLB |
| Wall textures | 12 (worlds 1 to 12, not used by the game) | `w07_tex_01.png` | PNG, 512 px |
| Whole panes | 8 types | `glass_gap_whole.glb` | GLB |
| Broken panes | 32 (4 per type) | `glass_gap_break_02.glb` + `.json` | GLB, JSON |
| Door, button, rods | 3 | `mech_door_01.glb` | GLB |
| Gems, whole and broken | 6 | `gem_jade_whole.glb` | GLB |
| Ball and power-ups | 4 | `item_ball_01.glb` | GLB |
| Menu and button icons | 20 | `ui_pause_01.png` | PNG, clear background |
| App icon, feature graphic | 2 | `store_icon.png` | PNG, 512 x 512 and 1024 x 500, and two icon layers of 432 x 432 |
| Sound effects | 30 | `sfx_break_04.ogg` | OGG |
| Music loops | 25 (24 worlds and Endless) | `music_w07.ogg` | OGG |

Pane types: flat, gap, rotating, thick, frosted, iris, linked, heart.

Each broken pane has a JSON file listing every shard's ID, centre, outline, neighbours and whether it touches the rim. The game rules use it.

`manifest.json` has every part of every kit. World 1 also keeps its old walls and props, because the game still draws them.

## Kit of an open world

What each world has is in `docs/style.md`. The renderer shows a kit in layers, from far to near. The surroundings may use 30,000 triangles and 70 draw calls. The prototype of T026c reached 67 draw calls with 10 frames, halos and points, and no light around the frames. Halos cannot be batched.

| Part | Triangles at most | In view | Size and place |
| --- | --- | --- | --- |
| Far ground | 1,900 | 1 | A disc 660 m wide, finer in the middle, 330 to 150 m below the camera |
| Landmark | 1,500 | 10 | 12 to 24 m high. If it goes on through the world, such as a stem, it is a piece of exactly 24 m that joins itself |
| Prop | 280 | 26 | 1 to 6 m wide |
| Frame | 300 | 10 | From 3.005 m outwards, at most 0.5 m wide, 0.12 m below the pane |
| Halos | 20 | 8 | Made by the renderer, no file |
| Points | 10 | 64, in at most 14 pieces | Made by the renderer, no file |
| Together | 27,980 | 69 draw calls | Under 30,000 and 70 |

- **Free middle:** only frames may be nearer to the middle than 3.3 m, and never nearer than 3.005 m. A frame never covers the bright edge of its pane.
- **One frame for every pane.** The opening of a gap pane has a radius of 0.3 and its middle 0.55 from the axis, as shares of the shaft radius. That leaves 0.45 m of glass to the rim, so no frame reaches into it. The renderer adds a thin glowing ring at the opening. Nothing else in a kit may look like it: no closed thin glowing ring between 1 and 3 m wide. Rims of that size have gaps.
- **What holds a frame** may reach further out than the frame. It covers at most two thirds of the way around, so that rims behind each other do not become a tube.
- **One object, one material,** at most three colours of its own and one glowing colour. No textures.
- **Seen from above:** leave out faces that the camera never sees. A landmark is seen from above and from the side as it goes past.
- **Baked light:** `COLOR_0` holds the shadow in red, as before. Which colour a corner has, and how much light of a glowing thing falls on it, need two more channels. Their layout: green is the light received, blue the colour slot (0, 1/3, 2/3 for the own colours, 1 for the glowing one), alpha 1. Faces of different slots share no corner.
- **Glowing parts** are their own faces, never a gradient over a dark face, so that their brightness can be limited. "What glows, and how large" in `docs/style.md` lists them for each world. A part up to 0.6 m wide is small and may be bright, a wider one is large and stays at 0.50. On a frame the limit is 0.15 m, on the far ground 7.5 m. Never let a small part grow past its limit: split it, with dark between.
- **Picture of Home:** Blender renders the first landmark in the open place, without buttons, name or ball count. It is at most 300 KB. The calm part for the name is from 8% to 22% of the height, the one for buttons from 70% to 92%. Both are at most 0.35 light in OKLCH. Nothing important is in the outer 12% at the left and right, because narrow phones cut it off.

### Files and axes

- **Origin and axes:** GLB has y up, metres. Blender's y is GLB's -z. A landmark or prop has its origin at its foot, the ground and the frame at the axis of the shaft. For a frame y = 0 is the pane, so it needs no offset.
- **Landmarks:** local +x points away from the shaft. The origin stands at least 7.4 m from the axis, so that nothing comes nearer than 3.3 m. `MARK_FROM_M` in `asset_config.py` holds the number.
- **Landmarks that go on** are listed in `GOES_ON` of the world's module. Stack them 24 m apart, straight, with the same turn.
- **Props:** any turn. The origin stands at least 3.3 m plus the prop's reach from the axis.
- **Hangers** of a frame may rise beside the pane, further out than 3.505 m.
- **Slots:** 0 is the main colour, 1/3 plants, 2/3 pale things (in a ground: water), 1 glows. `kit_colours` in `looks.py` gives the three own colours from the five colours of any world, so one model works in every world and in endless ones.
- **Received light** mixes the own colour towards the large form of the light, at most 0.8. Large glowing areas are made this way. Glowing faces have the small form.
- **Halos:** `HALOS` in the module lists places and radii for each piece, in Blender's axes.

### Adding a world

Each world is one file, so several can be made at the same time.

1. Write `tools/assets/lib/kits/w07.py`, with `w02.py` as the example. It needs `GROUND`, `LANDMARKS`, `FRAME`, `PROPS`, `HOME`, `GOES_ON` and `HALOS`. A builder takes a random generator and gives `Shape.finish()`; `HOME` takes the job and uses `lib/home.py`. The order follows `style.json`.
2. The manifest already has its entries and seeds. Colours need no work.
3. Build, check and look. `--sheet` draws each piece alone, `--second` in the second light, `--no-play` without gems and panes:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/make_kit.py -- --world w02 --all --out build/assets
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/check.py -- w02_ground_01 w02_mark_01 w02_frame_01 w02_thing_01 w02_home_01
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_kit.py -- --world w02 --dir build/assets --out build/previews
```

`preview_kit.py` shows a kit as the game will at three depths, with fog, light, limits for halos, gems, panes and ball. No shader of the game draws a kit yet, so it copies the prototype's formula. Change both together. The rules are in `lib/kit_rules.py` and hold for every world. Run `test_check_kit.py` after changing them.

## Old walls and props, world 1 only

These rules hold for the closed well that the game still draws, until open kits replace it.

`tools/assets/lib/walls.py` holds the shape, and `check.py` measures these rules on the finished file.

- **Outside the shaft:** no part of a wall is nearer to the middle than the shaft radius, because balls bounce off a plain cylinder there. Blocks and niches only go outwards.
- **Behind a pane's rim:** a pane can be at any height. At every height at least 50% of the rim has the wall within 0.15 m, at most 20% is over 0.2 m away, and one deep place is at most 1.65 m wide.
- **Joining:** sections go in any order, but not the same one twice in a row. Section n from the top is turned by `n x 60 + k x 120` degrees around +y, for any whole k. Any other turn leaves gaps. Never turn one upside down.
- **Light:** blocks look rounded because `make_wall.py` sets their normals. Along every triangle edge of a block the normals must open outwards, or the light shows a dent.
- **Only what is seen:** the file has no outside and no flat ends, 168 triangles a section. `check.py` adds them back to look for holes.
- **Shape:** blocks of 4 x 5 cells or more have a raised panel, and niches are arches, so that no large block is bare.
- **Baked shadow:** `tools/assets/lib/shadow.py` works out how open each corner is, and the scripts for walls and props keep it in the vertex colour `COLOR_0`: linear grey, 1 where it is open and near 0 in the deepest places. The game multiplies the light by the red channel. At the ends of a section the shade depends only on the depth, so that every section joins.
- **Texture:** it repeats 6 times around and 2 times up a section, so it needs a repeating sampler. Multiply the wall's light by it, not the finished colour, or the far end no longer fades to the dark colour.
- **Props** stand only at the `propSpots` of a wall's JSON, behind the shaft radius. They have the wall's colour and finish, so that they never look like something to hit. A prop fits in a box of 1.2 x 0.76 x 0.32 m.

A place has `x`, `y` and `z` in metres from the centre of its section, where the middle of the prop's base goes, and `turn`, the prop's turn around +y in radians. If a section is turned by `t`, turn the place by `t` around +y and add `t` to `turn`. `width` and `height` are the size of the niche.

## App icon

`make_store.py` writes the whole icon, `store_icon.png`, and two layers for an Android adaptive icon: `store_icon_foreground.png`, clear outside the middle circle of 264 px, and `store_icon_background.png`. Judge it at 48, 96 and 192 px with `preview_icon.py`, which cuts out the shapes that phones use:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_icon.py -- --dir build/assets --out build/previews
```

## Folders

```
tools/assets/
  style.json       colours, shapes, sizes
  manifest.json    every asset: script, args, seed, status
  lib/             shared helpers
  make_*.py        one script per asset group
  check.py         automatic checks
  preview.py       preview renders
  build_all.sh     rebuilds everything
  fallback/        scripts for plain versions
build/assets/      output being tested, not committed
build/previews/    preview images, not committed
assets/models/ assets/textures/ assets/ui/ assets/audio/   approved files
```

Scripts read both JSON files through `tools/assets/lib/asset_config.py`, which stops with the file and field name on a bad value. Status is `planned`, `built`, `rejected`, `approved` or `fallback`. Check both files after every edit:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/lib/asset_config.py
```

Run `tools/assets/lib/test_asset_config.py` and `test_looks.py` the same way after changing the loader, `looks.py`, `style.json` or `docs/style.md`. `python3 tools/assets/lib/looks.py --seeds 10000` tests that many endless runs.

## Steps for one asset

1. Read `style.json` and the asset's entry in `manifest.json`.
2. Write or edit the script and run Blender without a window.
3. Run `check.py`. Fix failures before going on.
4. Render previews: 4 angles, plus one from the game camera.
5. `asset-checker` passes it or rejects it with a reason.
6. If rejected, go back to step 2, up to 3 times.
7. After 3 rejections, use the plain fallback, set its status to `fallback`, and continue.
8. `packager` copies the approved file into `assets/` and records the result.

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/make_pane.py -- --type flat --state break --pattern 1 --out build/assets
```

`check.py` and `preview.py` run the same way and take asset names after `--`:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/check.py -- gem_amber_whole item_ball_01
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview.py -- gem_amber_whole item_ball_01 --world w01
```

`preview_open.py` draws all 24 open worlds and 24 endless ones side by side: ground patterns, colours of play, glass, gems, power-ups, ball and buttons. It shows the plan, not models:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_open.py -- --out build/previews
```

The shaft view of `preview.py` hides a wall behind its own plain tube. Judge the old walls and props with `preview_well.py`, which stacks 12 mixed sections and copies the game's wall formula and baked shadow, so change it with the shader. `--no-shadow` leaves the shadow out:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_well.py -- --world w01 --mix 2 --panes 10 20 30
```

`preview_worlds.py` draws the old plan with closed walls.

For sounds, `preview_sound.py` draws waveform and spectrogram sheets instead of `preview.py`. An event's sounds are compared with each other, so check them together.

`check.py` fails an asset it has no rules for, so add its rules with its script. It also refuses textures, vertex colours and material extensions unless the rules name them. Run `tools/assets/test_check.py` after changing `check.py`, and `tools/assets/lib/test_blender_tools.py` after changing the shared Blender steps. `preview.py` shows the asset 10 m below the camera; change this with `--distance`. It draws see-through assets with the game's formula from `shaders/smashwell/`: bevels and sides as bands of thick glass, and pale flat faces. Change both together. `tools/assets/test_preview.py` checks that they match, so run it after changing either.

A broken pane passes only if its GLB and JSON agree: the same shards, centres and outlines, with z = -Blender y. Each shard's origin is the area centre of its outline, halfway through the glass.

## Rim of a pane

- **Two rims:** the rim has 24 sides in the JSON and 72 in the models. The rules use the JSON, so it must not change with the look. Every corner of the 24 is also one of the 72.
- **Why 72:** at 10 m on a 1080 x 2340 screen, the middle of a side is 3.9 pixels inside the true circle with 24 sides, 1.0 with 48 and 0.4 with 72. At 5 m it is 7.8, 2.0 and 0.9. Under half a pixel cannot be seen.
- **Same rim, whole or broken:** both have the 72 sides, so the edge does not move at a hit.
- **What may differ from the JSON:** a shard's bottom face has exactly the outline in the JSON. From the foot of the bevel up, its rim edges bulge out by at most 0.026 m, never past the circle. A crack runs on in its own direction to the rounder rim, so neighbours still meet. `check.py` refuses a bulge anywhere else, and any gap.
- **Whole panes are open below:** the file has only the bevel and the flat top, because the game always sees a whole pane from above. The preview from below is therefore empty. `check.py` adds the side and bottom to look for holes. Shards tumble, so they are closed.

## Opening of a gap pane

- **One set of models:** the opening is a circle of 0.9 m radius with its middle 1.65 m from the axis, always at +x (z = 0) in the files. The game turns the whole pane around the axis to put the opening elsewhere. A whole pane and its 4 patterns share it, and the pattern gets no turn of its own.
- **Camera:** the opening ends 0.75 m from the axis, and the camera is 0.6 m wide each way. So its path is all glass and must be broken.
- **Two openings, like the rim:** shards must be convex in the JSON, so the opening there is a polygon of 9 or 10 sides with a crack at each corner. The models have a circle of 40 sides, 0.4 pixels off at 10 m. The two are at most 0.04 m apart. The JSON has no field for the opening: it is where no shard is.
- **Its side is drawn:** the camera sees it, so a whole gap pane has it, straight down from the bevel. At the opening the bottom of a shard is round too.
- **`touchesRim`** means the outer rim only. The opening holds nothing.

## Automatic checks

| Check | Limit |
| --- | --- |
| Open kit | The limits in "Kit of an open world". Also: no face that is never seen, no view of the back of a face, glowing faces with a dark one near, no closed glowing ring of 1 to 3 m, both ends of a landmark that goes on alike |
| Picture of Home | Size, 300 KB, light behind name and buttons on squares of 12 pixels, brightest things not at the sides |
| Old wall section | 2,800 triangles, with no outside or flat ends |
| Old prop | 768 triangles |
| Whole pane | 220 triangles, with no side or bottom |
| Whole gap pane | 420 triangles, with the side of its opening |
| Broken pane | 12 to 24 shards, 76 triangles each, at most 7 corners in the JSON |
| Gem | 80 triangles, at least 20 facets seen from above, none over 20% of the view, neighbours differ in brightness by 0.1 on average at every turn |
| Ball | 432 triangles |
| Baked shadow | On every wall and prop. On a prop it changes by at most 0.3 inside a triangle. A wall keeps at least 60% of its light, and its joints average at most 0.4 |
| App icon | 1 MB, foreground inside the circle, light and dark parts far apart at 48 px |
| Shape | No holes, no inside-out faces, size in metres, centre point set, transforms applied |
| Shard fit | Shards fill at least 98% of the whole pane |
| Shard data | Every shard has a path to the rim before breaking |
| Sound effect | Under 1.5 s, no clipping, within 2 dB of the group's loudness |
| Music | Whole number of beats, no click at the loop point |
| All assets | 45 MB in total |

**Triangles in one frame** of an open world, with every pool of `lib/render/well` full and the surroundings at their limit. The limit in `docs/architecture.md` is 60,000. The closed well of today has 53,942: walls of 27,170 and props of 4,608 instead of the first row.

| Part | Triangles |
| --- | --- |
| Surroundings, all layers | 30,000 |
| 24 balls of 432 | 10,368 |
| 4 power-ups of 768, the stand-in ring | 3,072 |
| 20 gems of 62, each with a copy for its rim | 2,480 |
| 60 flying shards, the largest of 3 panes of pattern 3 | 2,628 |
| 16 whole panes of 214 | 3,424 |
| 24 glints of 8 | 192 |
| Together | 52,164 |

The shard row counts real shards, 14 to 74 triangles each. A shard flies for 1.5 s, and 60 come from at least 3 panes. If all 60 were of the largest kind, it would be 53,976.

A broken pane has 620 to 928 triangles instead of 214. It counts in full while any shard is in place, because the renderer sends the whole pane and only shrinks the missing shards to nothing. So each adds up to 714: 10 of the largest fit, with 59,304, and 11 do not, with 60,018. If all 16 panes were broken it would be 63,588. Every pool full at once is unlikely: a run in the closed well on the emulator reached 36,908.

**Gap panes.** A whole one has 416 triangles, 202 more than a flat one, and a broken one 956 to 1,130. If all 16 panes are gap panes the total is 56,002, counting 3,234 for 60 flying shards of pattern 3. With power-ups under 320 triangles it is 54,210, and 8 broken ones fit, each adding up to 714.

**Power-up models must stay under 320 triangles.** With that the total is at most 50,372, which leaves room for 13 broken flat panes.

**Size of all assets.** Only the kit of w02 is made. The size of the kits is worked out from the most triangles they may have, at 41 bytes each, as in the walls of world 1. Thick panes and music are estimates too.

| Part | Files | MB |
| --- | --- | --- |
| Open kits, about 330 KB each | 24 | 8.0 |
| Pictures of Home, at most 300 KB each | 24 | 7.2 |
| Broken panes, 61 KB each with JSON | 32 | 2.0 |
| Whole panes, gems, ball, power-ups, mechanical | 21 | 0.4 |
| Music, 60 s at 96 kbit/s | 25 | 18.0 |
| Sound effects | 30 | 0.3 |
| Menu icons, about 8 KB each | 20 | 0.2 |
| Shaders and settings | | 0.2 |
| Together | | 36.3 |

The limit is 45 MB. At 128 kbit/s music would take 24 MB, and all assets 42 MB. The 12 wall textures would add 0.2 MB.

## Rules

- Record the Blender version in `manifest.json` and stop if a different one is used.
- Every random choice uses the manifest seed. The same seed gives the same asset.
- Blender's Z axis is up. Export GLB with +Y up and check one asset's direction in the game first.
- Join parts and use one material per asset where possible, to keep drawing fast.
- Sound tools are in `docs/audio.md`.
- No downloaded models, textures, samples or music.
- `build_all.sh` works on a clean machine with one command and ends with a report of passed, failed and fallback assets.
