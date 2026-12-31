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

Pane types: flat, gap, rotating, thick, frosted, iris, linked, heart. What is special about each is under "Opening of a gap pane" and the two parts after it.

Each broken pane has a JSON file listing every shard's ID, centre, outline, neighbours and whether it touches the rim. The game rules use it.

The kit of a world also has a list of facts for the renderer, such as `w07_kit.json`. `manifest.json` only names the kits that have a script, so far w02.

## Kit of an open world

**Changing in stage R.** Kits for the forward view need other shapes and budgets, which T061 settles. What each world has is in `docs/style.md`. This section describes the kit of w02 as it is.

What each world has is in `docs/style-old.md`. The renderer shows a kit in layers, from far to near. The surroundings may use 30,000 triangles and 70 draw calls. The prototype of T026c reached 67 draw calls with 10 frames, halos and points, and no light around the frames. Halos cannot be batched.

| Part | Triangles at most | In view | Size and place |
| --- | --- | --- | --- |
| Far ground | 1,900 | 1 | A disc 660 m wide, finer in the middle, 330 to 150 m below the camera |
| Landmark | 1,500 | 10 | 12 to 24 m high. If it goes on through the world, such as a stem, it is a piece of exactly 24 m that joins itself |
| Prop | 280 | 26 | 1 to 6 m wide |
| Frame | 300 | 10 | From 3.005 m to 3.505 m from the middle, 0.12 m below the pane |
| Halos | 20 | 8 | Made by the renderer, no file |
| Points | 10 | 64, in at most 14 pieces | Made by the renderer, no file |
| Together | 27,980 | 69 draw calls | Under 30,000 and 70 |

- **Free middle:** only frames may be nearer to the middle than 3.3 m, and never nearer than 3.005 m. A frame never covers the bright edge of its pane.
- **One frame for every pane.** The opening of a gap pane has a radius of 0.3 and its middle 0.55 from the axis, as shares of the shaft radius. That leaves 0.45 m of glass to the rim, so no frame reaches into it. The renderer adds a thin glowing ring at the opening. Nothing else in a kit may look like it: no closed thin glowing ring between 1 and 3 m wide. Rims of that size have gaps.
- **What holds a frame** may reach further out than the frame. It goes on to at least 4 m, and where it leaves the frame it covers at most 10% of the way around. A leaf that ends at 3.55 m holds nothing and is too wide. Up to 3.505 m the frame covers at least a quarter of the way around. At all distances together it covers at most two thirds, so that rims behind each other do not become a tube.
- **One object, one material,** at most three colours of its own and one glowing colour. No textures.
- **Seen from above:** leave out faces that the camera never sees. A landmark is seen from above and from the side as it goes past.
- **Baked light:** `COLOR_0` holds the shadow in red, as before. Which colour a corner has, and how much light of a glowing thing falls on it, need two more channels. Their layout: green is the light received, blue the colour slot (0, 1/3, 2/3 for the own colours, 1 for the glowing one), alpha 1. Faces of different slots share no corner.
- **Glowing parts** are their own faces, never a gradient over a dark face, so that their brightness can be limited. "What glows, and how large" in `docs/style-old.md` lists them for each world. A part up to 0.6 m wide is small and may be bright, a wider one is large and stays at 0.50. On a frame the limit is 0.15 m, on the far ground 7.5 m. Never let a small part grow past its limit: split it, with dark between.
- **Picture of Home:** Blender renders the first landmark in the open place, without buttons, name or ball count. It is at most 300 KB. The calm part for the name is from 8% to 22% of the height, the one for buttons from 70% to 92%. Both are at most 0.35 light in OKLCH. Behind the buttons this holds for every pixel. Behind the name 0.2% of the pixels may be stars, up to 0.5. Nothing important is in the outer 12% at the left and right, because narrow phones cut it off.
- **Limits that `check.py` adds:** the far ground is at most 20 m from its lowest to its highest point. The radius of a halo is at most 8 m. At most 5% of the area of a model may face down so steeply that no camera angle shows it.
- **Checked by eye only:** that nothing important is in the outer 12% of Home, and that no single closed glowing shape in play is 0.6 to 1.2 m wide, because it would look like a gem.
- **Two files say the rest.** `openWorlds.worlds.<world>.kitColours` in `style.json` holds the own colours for the slots 0, 1 and 2: `ground` for the far ground and `near` for everything else. A GLB only has the first of them, as the colour of its material. The glowing slot has the main light of the world. `w02_kit.json` has the number of `landmarks` and `props`, the landmarks that go on through the world (`goesOn`), and `halos`: for each model where a soft light belongs, with `x`, `y`, `z` and `radius` in metres.

### Adding a world

A kit needs one module, colours, and entries in the manifest. The scripts and rules stay as they are.

1. Read the world's row in `docs/style-old.md` and its entry in `style.json`: landmarks, props, frame, `glowParts`.
2. Add `kitColours` to its entry in `style.json`, three colours for `ground` and three for `near`. The loader stops if a gem, power-up, the ball or glass does not stand out in front of one of them.
3. Add a line to `KITS` in `tools/assets/lib/kits/__init__.py` with the numbers of landmarks and props. The names, the rules in `check.py` and the entries that the manifest needs all follow from it.
4. Write `tools/assets/lib/kits/<world>.py`, like `w02.py`. It has:
   - `PARTS`: a function for each model, which draws on a `Shape` of `lib/kit_shapes.py` in the coordinates of the game
   - `SHADOW_M`: how far the parts of a model shade each other, where 0.75 m is not right
   - `GOES_ON` and `HALOS`, as in the JSON
   - `home(scene)`: the picture of Home, with the `Scene` of `lib/kit_home.py`
5. Add the entries to `manifest.json`: script `make_kit.py`, `--world` and `--part`, and seeds of their own, 20 and the number of the world and 01 to 13, such as 20201 for the ground of w02. Correct the count in `test_asset_config.py`.
6. Build, check, and look at every picture. `--part all` makes the whole kit:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/make_kit.py -- --world w02 --part all --out build/assets
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/check.py -- w02_ground_01 w02_mark_01 w02_home_01 w02_kit
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_kit.py -- --world w02
```

`preview_kit.py` draws each model from three sides, Home, and three moments of a fall. `--compare` puts the kit of another folder beside it, `--parts` picks some. Its light is only like that of the game, so judge the finished look in the engine.

What to know when drawing:

- `Shape.build` leaves out faces that point down, bakes the shadow, adds the light of every `shape.glow`, and stops on a broken surface. Spots on a cap throw no shadow.
- A stem that goes on needs `flat_ends=True`, the same radius, place, light and shade at both ends, and `shape.same` for the normals.
- Put triangles where the outline is: a cap has more points on its rim than in its middle.
- Nothing in the picture of Home may be bright where the name and buttons go. Keep fireflies out of both, with `scene.down`. Stars may only be behind the name.

## Land of the turned world

What the forward view flies over, one land for each world. Only w01, the snow village, is made so far. The budgets come from "The turned world" in `docs/architecture.md`. It replaces the closed walls and, later, the kits of open worlds.

| Part | Files of w01 | Triangles at most | Size and place |
| --- | --- | --- | --- |
| Ground | `w01_ground_01` to `03` | 1,200 each, 5 in view | 80 m long, 220 m wide. The middle at usual height is 0, which is 12 m below the flight. Both ends are the same line, also after half a turn, with the same light |
| Backdrop | `w01_far_01`, `02` | 600 each, 1,000 together | Seen from the camera, which is at 0. At least 38 degrees to each side. Its lower edge is at most 2.8 degrees up, where all is haze |
| Piece | `w01_piece_01` to `08` | 300 each, 10,000 with all copies | Foot at 0, a little of it below. At most 22 m high and 32 copies |
| Holder | `w01_hold_01` to `03` | 125 each | Middle of the pane at 0. Touches its rim at 2 to 4 places, stays out of it, and has a foot of snow 12 m below. Goes 17 m down |
| Facts | `w01_place.json` | | Says how the game puts all this together |

- **Axes:** y up, the way ahead along -z, in metres. All models of a land have at most 330 KB together.
- **Free middle:** no ground and no piece comes nearer than 4 m to the flight, wherever the game puts it.
- **Own strips:** the game does not know what stands on a ground. So its fence, lamp, stump and young firs stay within 4 m of the middle, the masts stand between that and 5.7 m, and no foot of a piece is nearer than 5.7 m. Footprints lie on the snow and may go anywhere. Over 5,200 m no two pieces touch and none hovers: `check.py` tries every place.
- **Nothing pops up:** `(copies - 2) * metresApart - 10` is at least 240 m, where the haze ends.
- **`COLOR_0`:** red is the baked shade, 0.2 to 1. Blue is the colour slot: 0, 1/3 and 2/3 for lit colours, 1 for one that is shown as it is, such as ice or a lit window. Alpha is 1. Green is how far a corner may sway: 1 at the free end of a flag or scarf, 0.5 on the bell, 0 elsewhere. The shader does not read green yet.
- **Flat shades** come from corner normals. `glb.pack_colours` keeps the colours in bytes, which saves 4 bytes a corner.
- **Colours** are those of the world in `daylight` of `style.json`, in tones that it allows. Another colour is only for things less than 1 m wide, such as a scarf.

`w01_place.json` has the number of `grounds` and `holders`, `light` (`sunlight` and `shade`), `paints` (four colours for `ground`, `hold` and each other model), `backdrops` (`leastHaze`, `sway`) and `pieces` (the fields of `TurnedPiece`). The game reads all of it. Its sky, haze, sun and slope are in `turned_style.dart`, and a test compares them with `style.json`. `lib/land_facts.py` writes it from `style.json` and `lib/lands/w01.py`, so change it there.

To add a world, add a line to `LANDS` in `lib/lands/__init__.py`, write `lib/lands/<world>.py` like `w01.py`, add the entries to `manifest.json`, and correct the count in `test_asset_config.py`. Then build, check and look:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/make_land.py -- --world w01 --part all --out build/assets
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/check.py -- w01_ground_01 w01_piece_01 w01_hold_01 w01_place
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_land.py -- --world w01 --at 330 3600 3300 --sheet
```

`preview_land.py` puts the land together as the game does, with the same places, copies, light and haze, and prints the draw calls and triangles. `--measure` measures how clear glass, gems and balls are, as `preview_valley.py` does, which takes some minutes for each moment. `--scale 25 --samples 8` is a quick look. `lib/land_place.py` is a copy of `turned_place.dart`: change both together. `test_land.py` compares it with numbers from the game.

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

## Menu icons

`make_icon.py` makes the 20 icons `ui_*_01.png`, or all at once with `--type all`. The drawings are in `lib/icons.py`, on a square of 24 x 24 units.

- **Size:** 192 x 192 px with 16 px of clear margin, so an icon is sharp up to 48 dp on the densest phones (4 px per dp). The three sizes are `uiIcon...Px` in `style.json`.
- **One family:** every line is 14 px wide with round ends, 1.75 dp when the icon is 24 dp. Closed shapes have a fill of 28%, like the marks of the power-ups in the app.
- **The app gives the colour.** A file is white with only opacity in it. Draw it in `text` on a dark button, in `fill` on a part filled with `line`, and in `quietLine` when it is off. Draw it at least 24 dp large and with `FilterQuality.medium`, or the lines get rough when the picture is made smaller.
- **No glow in the file.** It would look like dirt when the icon is dark on a bright part. Where a button glows, the app paints the glow, as it does for lines and the name.
- **No icon for off:** the switch and the word beside it show the state. The slash of `motion` does not mean off: it is part of the sign for "Reduced motion", less movement. It stays the same whether the switch is on or off, and always stands beside those words.
- **Feather, Burst and Rain** are worked out from the models in `lib/items.py`, seen from above.

Look at all of them together at 24, 48 and 96 px, on the darkest and brightest colours of the 24 worlds and on the weakest pair:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_ui.py -- --dir build/assets --out build/previews
```

With `--blind 1` it writes `blind/sheet.png` instead, with numbers for names and in mixed order, and the answers in `key/key.txt`. Give only the sheet to whoever has to say what the icons mean.

**Plain versions** are made by `fallback/make_icon.py`, with the same arguments, files and rules. They have lines only.

| Icon | Shows | Plain version |
| --- | --- | --- |
| play | Triangle | The same without fill |
| pause | Two bars | The same without fill |
| restart | Round arrow | Two arrows in a circle |
| home | House with a door | House without a door |
| worlds | Planet with a ring | Four circles |
| settings | Three sliders | Cog |
| back | Arrow to the left | Its head alone |
| close | Cross | Smaller cross in a circle |
| lock | Padlock with a keyhole | Padlock without one |
| best | Cup | Crown |
| sound | Speaker with two waves | Speaker with one wave |
| music | Two notes with a beam | One note |
| vibration | Phone that shakes | Phone between two lines |
| motion | Ball that flies, crossed out | The same with one line behind the ball, without fill |
| privacy | Shield with a tick | Eye, crossed out |
| credits | The letter i in a circle | Star above two lines |
| ad | Screen on a foot, with a triangle | The same without a foot |
| feather | The model, with two splits | Without splits or fill |
| burst | The model | Without fill |
| rain | The model | Without fill |

## Folders

```
tools/assets/
  style.json       colours, shapes, sizes
  manifest.json    every asset: script, args, seed, status
  lib/             shared helpers
  lib/kits/        one module for each open world
  lib/lands/       one module for each land of the turned world
  make_*.py        one script per asset group
  check.py         automatic checks
  preview.py       preview renders
  build_all.sh     rebuilds everything
  fallback/        scripts for plain versions
build/assets/      output being tested, not committed
build/previews/    preview images, not committed
assets/models/ assets/textures/ assets/ui/ assets/audio/   approved files
assets/home/       approved pictures of Home. The rest of a kit, with its JSON, is in assets/models/
```

Scripts read both JSON files through `tools/assets/lib/asset_config.py`, which stops with the file and field name on a bad value. Status is `planned`, `built`, `rejected`, `approved` or `fallback`. Check both files after every edit:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/lib/asset_config.py
```

Run `tools/assets/lib/test_asset_config.py`, `test_looks.py` and `test_daylight.py` the same way after changing the loader, `looks.py`, `daylight.py`, `style.json`, `docs/style.md` or `docs/style-old.md`. `python3 tools/assets/lib/daylight.py` prints how clear each thing is in each new world. `python3 tools/assets/lib/looks.py --seeds 10000` tests that many endless runs. After changing `endless`, `openWorlds` or how `looks.py` makes endless worlds, run it with `--write-values`, and `endless_data_test.dart` with `--dart-define=WRITE_ENDLESS=true`. So the game makes the same worlds.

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

`preview_gems.py` draws all gems and power-ups side by side at 10, 20 and 35 m, in the light of the game and in front of the colours of an open world, and each gem breaking:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_gems.py -- --world w02
```

`preview_panes.py` draws any panes side by side as the game's camera sees them at 4, 10 and 20 m. `:0.9` behind a name opens an iris pane by that many metres, and `--hit` takes out the shards that a hit at this x and z releases:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_panes.py -- glass_flat_whole glass_heart_whole --world w12
```

`preview_worlds.py` draws the old plan with closed walls.

For sounds, `preview_sound.py` draws waveform and spectrogram sheets instead of `preview.py`. An event's sounds are compared with each other, so check them together. Music gets a sheet of its own, with the loop point enlarged.

`check.py` fails an asset it has no rules for, so add its rules with its script. It also refuses textures, vertex colours and material extensions unless the rules name them. Run `tools/assets/test_check.py` after changing `check.py`, and `tools/assets/lib/test_blender_tools.py` after changing the shared Blender steps. `preview.py` shows the asset 10 m below the camera; change this with `--distance`. It draws see-through assets with the game's formula from `shaders/smashwell/`: bevels and sides as bands of thick glass, and pale flat faces. Change both together. `tools/assets/test_preview.py` checks that they match, so run it after changing either.

A broken pane passes only if its GLB and JSON agree: the same shards, centres and outlines, with z = -Blender y. Each shard's origin is the area centre of its outline, at the height where the bevel starts.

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

## Rotating, thick and frosted panes

**Rotating**

- **Like a gap pane** in everything but the place of its opening: radius 0.9 m, middle 0.45 m from the middle of the pane, at +x in the files. The pane's own middle is the origin of the file and lies inside the opening. The game turns the pane around it.
- **Four patterns of its own:** the web is made like that of a gap pane. The burst has five daggers that point outwards from the opening, because nothing can meet in the middle. The mosaic and the slabs go around the opening.

**Thick**

- **Bevel at height 0:** in every pane file the bevel starts at height 0, because the shader finds the lines of an edge by the height of its corners. Flat glass is then halfway around 0. Thick glass runs from -0.12 to +0.03 m, so its origin is 0.045 m above its middle. Shards spin around that point, which is not seen.
- **Bevel of 0.03 m,** 5 mm more than on flat glass.
- **Cracked:** there is no model for it. The renderer shows all shards of the pattern in place, so the cracks are the white edges between them.

**Frosted**

- **The same shape as a flat pane.** Its look comes from the colour and opacity in `style.json`. Its four patterns have seeds of their own, so it does not break like flat glass.

`packages/smashwell_core/test/rotating_files_test.dart` plays the rules with the shard files of rotating panes, and `iris_linked_heart_files_test.dart` with those of the three types below. Until they are in `assets/`, they are skipped without `GLASS_FOLDER`. The folder needs the flat and gap files too, to compare with:

```bash
cd packages/smashwell_core
GLASS_FOLDER=../../build/assets bash ../../tools/dart.sh test test/rotating_files_test.dart
```

## Iris, linked and Heart panes

The numbers of the iris come from `irisPane` in the balance. Angles here go from +x towards +z, in the coordinates of the game and the JSON. In Blender z is -y.

**Iris, closed**

- **A full pane** of 3 m radius, as thick as flat glass: 0.05 m. The files hold it closed.
- **8 blades:** straight cuts run from the middle to the rim at 0, 45, 90 degrees and so on. Blade k lies between k x 45 and (k + 1) x 45 degrees, with k from 0 to 7. So the first cut is at +x, and blade 0 is on the +z side of it. All these cuts end at corners of the 24 sides of the rim.
- **Every shard lies inside one blade,** to within 0.0001 m. With 12 to 24 shards that is 2 or 3 for each blade, or 1 for some. The game refuses a file with a shard across a cut.
- **What the game cannot notice:** if the blades are centred on +x, so 22.5 degrees off, and each also has a cut along its middle line, every shard still lies inside one of the right blades. The JSON has no field for blades, so such a file looks the same as a right one, and the game would cut it between the wrong shards. The script or `check.py` must therefore test that the blades of the whole model lie at the angles above.
- **`neighbours`** are those of the closed pane, also across the cuts between blades. The rules use them for what falls, however far the pane is open.

**Iris, moving**

- **Each blade slides without turning.** With `opening` as in `PaneState.opening`, from 0 to 0.9 m, blade k is `opening / cos(22.5 degrees)` away from its closed place, in the direction k x 45 + 22.5 + 90 degrees. That is at a right angle to its middle line, on the +z side of it for blade 0. At most it is 0.974 m.

| Blade | Middle line | Slides towards | x and z of the way at 0.9 m |
| --- | --- | --- | --- |
| 0 | 22.5 | 112.5 | -0.373, 0.900 |
| 1 | 67.5 | 157.5 | -0.900, 0.373 |
| 2 | 112.5 | 202.5 | -0.900, -0.373 |
| 3 | 157.5 | 247.5 | -0.373, -0.900 |
| 4 | 202.5 | 292.5 | 0.373, -0.900 |
| 5 | 247.5 | 337.5 | 0.900, -0.373 |
| 6 | 292.5 | 22.5 | 0.900, 0.373 |
| 7 | 337.5 | 67.5 | 0.373, 0.900 |

- **What opens** is a regular polygon with 8 sides, `opening` from its middle to each side. Neighbours keep touching along their common line and never overlap.
- **The whole model** has one object for each blade, `blade_0` to `blade_7`, because each moves by itself. The sides along the cuts are drawn, because the camera sees them when the pane is open.
- **Where the blades are in the file:** all have the middle of the pane as their origin, and none has a place of its own. So move a blade by the way in the table and nothing else. Each has a bevel on every side. Closed, the cuts are 8 white lines that meet in the middle, which no other whole pane has. The side at the rim is left out: it turns away from the axis, also when the pane is open.
- **Four patterns of its own:** each blade breaks by itself, so no crack goes from one blade to the next and the breaks look right however far the pane is open. The web has two rings, the burst splits every blade from its tip to the rim, the mosaic has slanted cracks, and in the slabs all cracks are side by side. The 8 cuts are in all of them, as cracks.
- **`check.py`** works out every corner of each blade from the angles above and refuses any other place, number or order. It refuses a shard that reaches over a cut.
- **At the rim** one end of an open blade reaches up to 0.49 m past the shaft, where frames start at 3.005 m. At its other end up to 0.22 m has no glass.
- **Broken:** the shards that are left stay as far out as their blade was. The game turns the pane around the axis after the slide, by the turn from the seed.

**Linked**

- **The shape, thickness, colour and opacity of flat glass:** 0.05 m. Only the four patterns differ, by their seeds. What tells the player that panes are linked is the glowing line between them, which the renderer draws. The panes of a group are drawn one by one, and nothing in the files ties them together. The first hit on any of them releases all shards of all of them.

**Heart**

- **0.24 m thick:** four layers of 0.06 m, one for each hit. It is a full pane without an opening.
- **It keeps its thickness** until the fourth hit, however many layers are cracked. The rules take the thickness from the JSON and measure it from the middle of the glass, half to each side. As with thick glass the bevel starts at height 0, so the origin of the file is above that middle: glass runs from -0.18 to +0.06 m, and the origin is 0.06 m above its middle.
- **How it is recognised:** from straight above nobody sees 0.24 m of thickness. Two things show it instead. Its bevel is the whole top layer, 0.06 m wide and high, so its rim and cracks are twice as wide as those of thick glass. And it has the warm light of the heart below world 12, not the blue of other glass.
- **What the files cannot show:** the four layers, and how many of them are cracked. The shader makes no line at a height in the side of a shard, and one set of shards has to serve for every hit. The renderer has to show the count.
- **Shards** go through all four layers. What is near the fourth hit falls, as with thick glass.

## Door, button and rods

The rules decide these shapes, so `lib/mech.py` takes every size from `sharedSizes` and the balance. Colours are under `mechanical` in `style.json`: steel for the door and the rods, the darker one for the door, and nearly white for the sign in the button. Each file has several objects, in this order, with these origins:

| File | Objects | Origin of each | The game moves it like this |
| --- | --- | --- | --- |
| `mech_door_01` | `half_left` (-x), `half_right` (+x) | On the axis, in the middle of the thickness | To `x` = -`slide` and +`slide`, at the depth of the door. No turn |
| `mech_button_01` | `glass`, `sign` | The middle of the ball | To `buttonX`, `buttonDepth`, `buttonZ`. No turn |
| `mech_rods_01` | `rod_0`, `rod_1`, `rod_2` | At its hinge, 3 m from the axis, for `turn` 0 | To its hinge for this `turn`, then around +y by -(`turn` + `swing`) |

- **Rods:** `moveTo` adds the place from the file, so take `originOf` off first, as `flying_shards.dart` does. The hinge of rod i is at 3 m in the direction `turn` + i x 120 degrees, from +x towards +z.
- **Door:** 6 m wide and 0.2 m thick, with the 72 sides of a pane. The halves touch along z with nothing between them. The beams end at the full thickness. The panels lie up to 0.13 m deeper and rise to 0.03 m below it in their middle, so that their sides differ in light. A ball bounces off up to 0.13 m above a panel. The groove along the seam goes down to the middle of the thickness.
- **The glass of the button** is the ball of 0.6 m that the rules hit. Draw it with `SceneFinish.glass`, the colour of flat glass and `edgeStrength` 0. With edges on, every slanted face counts as an edge and the ball turns white. `preview.py` does the same with `edges=False`.
- **The sign** is matte: two arrows for the way the halves go, and an open ring at the widest place of the ball. It is solid, so it is drawn before the glass.
- **After a hit** hide both objects of the button, because a ball then flies through. Glints are enough: there are no shards.
- **Broken rods** have no model. Let the three whole rods drop from their hinges and fade like shards. The halves of a door that the camera bursts through can fly apart the same way.
- **Flying apart** needs its own way in: `FlyingShards.release` takes a `PaneState`, which doors and rods do not have. A part turns around its own origin. That is the hinge for a rod, and the straight edge for a half, so a half swings around the seam instead of spinning around its middle. Turn it little, or move it to make up for that.
- **Halves slide far out:** when `slide` ends at 3 m, a half reaches from 3 to 6 m from the axis. On its way it goes through frames, which start at 3.005 m, and landmarks and props, which start at 3.3 m. Fade it out past the edge of the play zone, or keep that place free.
- **Pools and draw calls:** 2 for a door, 2 for a button and 3 for a set of rods. Three doors with buttons and four sets of rods in view are 24.

`preview_play.py` draws all of this as the camera sees it at 4, 10 and 20 m, with the power-ups beside it:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_play.py -- --worlds w05 w19
```

## Gems and power-ups

- **Outline first:** 30 m away only the outline tells gems apart. Amber is a square, jade a pointed diamond of 0.9 x 0.59 m and star has five arms.
- **Furthest point at 0.45 m**, the size that the rules hit. Other parts are nearer to the middle, so a ball can hit up to 0.18 m beside the jade that is seen, 0.24 m in a notch of the star and 0.39 m beside the narrow side of the Feather.
- **A broken gem** has 8 objects, `shard_00` to `shard_07`, like the shards of a pane. In place they are exactly the whole gem, at the same turn. Each has its centre point at the centre of its volume, so at a height of its own, unlike shards of glass. It has no JSON, because a gem breaks as a whole in the rules. The game does not draw broken gems yet.
- **Power-ups** have their furthest point at `powerUpRadiusM` in `sharedSizes`, the size that the rules hit.
- **The Feather** lies flat, facing the camera, with a bent quill and a wide and a narrow side, so that it does not look like a leaf.
- **Burst** is a round core with 12 spikes. From above at least 6 stand out all around, while the star gem has five arms and no core. Seen from straight above, no spike is within 60 degrees of pointing at the camera, also when the game rocks it by 0.6 radians, because it would look like a hole in the core. So all spikes are around the core or below it.
- **Rain** is a smooth drop that lies flat, with its tip up the screen (-z). Jade has two points and facets. Its round end is 0.26 m from the middle, so a ball can hit up to 0.19 m beside it there, and 0.22 m beside its sides.

## Automatic checks

| Check | Limit |
| --- | --- |
| Open kit | The limits in "Kit of an open world", and 330 KB for the models of a world. A landmark that goes on ends as it begins, also in its light. The calm parts of Home are measured. Rules: `lib/kit_rules.py`, tests: `test_kits.py` |
| Land of the turned world | The limits in "Land of the turned world". The places of all pieces over 5,200 m are tried. Rules: `lib/land_rules.py`, tests: `test_land.py` |
| Old wall section | 2,800 triangles, with no outside or flat ends |
| Old prop | 768 triangles |
| Whole pane | 220 triangles, with no side or bottom |
| Whole gap or rotating pane | 420 triangles, with the side of its opening |
| Whole iris pane | 300 triangles, 8 blades at their angles, with the sides along the cuts |
| Broken pane | 12 to 24 shards, 76 triangles each, at most 7 corners in the JSON |
| Gem | 80 triangles, at least 20 facets seen from above, none over 20% of the view, neighbours differ in brightness by 0.1 on average at every turn |
| Broken gem | 8 pieces of 6% to 22% of the gem, 32 triangles each. Together they are the whole gem, with no gap |
| Feather | Under 320 triangles, arching up |
| Burst | Under 320 triangles. Lying flat and rocked by up to 0.6 radians: at least 6 spikes in the outline, no gap over 75 degrees, none within 60 degrees of pointing at the camera |
| Rain | Under 320 triangles, one pointed end up the screen and one round end |
| Door | 800 triangles, two halves that fill the shaft and touch at the seam, each at the full thickness, flat side down. Its colour is far enough from what is in front of it (loader) |
| Button | 800 triangles, the glass a ball of 0.6 m, the sign inside it with its ring at the widest place, arrows to -x and +x, and the right way up |
| Rods | 800 triangles, each with its origin at its hinge, and the length and radius of the rules |
| Ball | 432 triangles |
| Baked shadow | On every wall and prop. On a prop it changes by at most 0.3 inside a triangle. A wall keeps at least 60% of its light, and its joints average at most 0.4 |
| App icon | 1 MB, foreground inside the circle, light and dark parts far apart at 48 px |
| Menu icon | 192 x 192 px and at most 8 KB. White, with a clear margin of 16 px, as large as the others and in the middle. Lines of 14 px, no blots, no glow. Unlike each other icon in the folder at 24 px. A power-up has the outline of its model. Rules: `lib/icon_rules.py`, tests: `test_icons.py` |
| Shape | No holes, no inside-out faces, size in metres, centre point set, transforms applied |
| Shard fit | Shards fill at least 98% of the whole pane |
| Shard data | Every shard has a path to the rim before breaking |
| Sound effect | Under 1.5 s, no clipping, at full level within 10 ms (6 dB), within 2 dB of the group's loudness |
| Music | Exactly 2,880,000 samples, -16 LUFS within 1 dB, peaks at most -1 dBFS also between samples, 760 kB, no click or hole at the loop point, in the scale of the chimes, no 1 to 12 bars that repeat, little above 2 kHz where the glass is, unlike the other loops. Limits: `lib/music.py`, tests: `test_music.py` |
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

**Iris panes** have 280 triangles whole, 35 for each blade, and 668 to 720 broken. That is less than gap panes. A blade is an object of its own, so eight of them must share one draw call, as shards do.

**Linked and Heart panes** have 214 triangles whole. Broken ones have 620 to 892 and 618 to 950, so the largest Heart pattern adds up to 736 instead of 714. There is only one Heart pane in the game.

**Rotating, thick and frosted panes** cost no more than gap and flat ones. A whole rotating pane has 416 triangles and a broken one 898 to 1,112. Whole thick and frosted ones have 214, and broken ones 618 to 900.

**Door, button and rods** have 736, 732 and 792 triangles and are not in the table. With real power-ups, of 288 at most, the table comes to 50,244. The view is 64 m deep. Doors are 4 s apart, so up to three are in view while the fall is slower than 8 m/s, in worlds 4 to 8. Rods have no such rule: segments are at least 8 m deep, so a few sets can be in view. On top of 16 whole panes:

| In view | Triangles | Broken panes that still fit |
| --- | --- | --- |
| 3 doors with buttons | 54,648 | 7 |
| 4 sets of rods | 53,412 | 9 |
| 3 doors with buttons and 4 sets of rods | 57,816 | 3 |
| All 16 are gap panes, 3 doors with buttons | 58,486 | 2 |
| The same and 1 set of rods | 59,278 | 1 |
| The same and 2 sets of rods | 60,070, over the limit | None |

A broken pane adds up to 714. Doors and rods count as panes in the budget of a room, so 16 panes beside them are more than a real room has. Check the fullest rooms once levels with rods exist.

**Power-up models must stay under 320 triangles.** With that the total is at most 50,372, which leaves room for 13 broken flat panes.

**Size of all assets.** The size of open kits is worked out from the most triangles they may have, at 41 bytes each. The first one, w02, has 270 KB and a picture of 100 KB. The music is an estimate too.

| Part | Files | MB |
| --- | --- | --- |
| Open kits, about 330 KB each | 24 | 8.0 |
| Land of the turned world, w01, at most 330 KB | 1 | 0.3 |
| Pictures of Home, at most 300 KB each | 24 | 7.2 |
| Broken panes, 65 KB each with JSON | 32 | 2.1 |
| Whole panes, gems, ball, power-ups, mechanical | 21 | 0.4 |
| Music, 60 s at 96 kbit/s | 25 | 18.0 |
| Sound effects | 30 | 0.3 |
| Menu icons, about 8 KB each | 20 | 0.2 |
| Shaders and settings | | 0.2 |
| Together | | 36.7 |

The limit is 45 MB. At 128 kbit/s music would take 24 MB, and all assets 43 MB. The 12 wall textures would add 0.2 MB.

## Rules

- Record the Blender version in `manifest.json` and stop if a different one is used.
- Every random choice uses the manifest seed. The same seed gives the same asset.
- Blender's Z axis is up. Export GLB with +Y up and check one asset's direction in the game first.
- Join parts and use one material per asset where possible, to keep drawing fast.
- Sound tools are in `docs/audio.md`.
- No downloaded models, textures, samples or music.
- `build_all.sh` works on a clean machine with one command and ends with a report of passed, failed and fallback assets.

## Font

`assets/fonts/Nunito.ttf` (variable weight, 276,932 bytes) is the one file that no script makes. Source: `ofl/nunito/Nunito[wght].ttf` in the Google Fonts repository, taken on 2026-12-31, SHA-256 `bb55a5ca5c2042335b3991af27c4d0705d0ef41cac6164ac737fd8f2a1e85207`. Copyright 2014 The Nunito Project Authors, SIL Open Font License 1.1. The licence in `Nunito-OFL.txt` must be in Credits when the app uses the font (T064b).
