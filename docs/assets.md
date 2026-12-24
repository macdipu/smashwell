# Asset pipeline

Agents make every asset by writing and running Blender Python scripts. No person makes, edits or approves one. Exceptions: the text font (open licence) and store screenshots (captured from the running game).

## Asset list

| Asset | Count | Name | Output |
| --- | --- | --- | --- |
| Shaft wall sections | 48 (4 per world) | `w07_wall_03.glb` + `.json` | GLB, JSON |
| Background props | 36 (3 per world) | `w07_prop_02.glb` | GLB |
| Wall textures | 12 (1 per world) | `w07_tex_01.png` | PNG, 512 px |
| Whole panes | 8 types | `glass_gap_whole.glb` | GLB |
| Broken panes | 32 (4 per type) | `glass_gap_break_02.glb` + `.json` | GLB, JSON |
| Door, button, rods | 3 | `mech_door_01.glb` | GLB |
| Gems, whole and broken | 6 | `gem_jade_whole.glb` | GLB |
| Ball and power-ups | 4 | `item_ball_01.glb` | GLB |
| Menu and button icons | 20 | `ui_pause_01.png` | PNG, clear background |
| App icon, feature graphic | 2 | `store_icon.png` | PNG, 512 x 512 and 1024 x 500, and two icon layers of 432 x 432 |
| Sound effects | 30 | `sfx_break_04.ogg` | OGG |
| Music loops | 13 | `music_w07.ogg` | OGG |

Pane types: flat, gap, rotating, thick, frosted, iris, linked, heart.

Each broken pane has a JSON file listing every shard's ID, centre, outline, neighbours and whether it touches the rim. The game rules use it.

Each wall section has a JSON file with the places where props can stand.

## Walls and props

`tools/assets/lib/walls.py` holds the shape, and `check.py` measures these rules on the finished file.

- **Outside the shaft:** no part of a wall is nearer to the middle than the shaft radius, because balls bounce off a plain cylinder there. Blocks and niches only go outwards.
- **Behind a pane's rim:** a pane can be at any height. At every height at least 50% of the rim has the wall within 0.15 m, at most 20% is over 0.2 m away, and one deep place is at most 1.65 m wide.
- **Joining:** sections go in any order, but not the same one twice in a row. Section n from the top is turned by `n x 60 + k x 120` degrees around +y, for any whole k. Any other turn leaves gaps. Never turn one upside down.
- **Light:** blocks look rounded because `make_wall.py` sets their normals. Along every triangle edge of a block the normals must open outwards, or the light shows a dent.
- **Only what is seen:** the file has no outside and no flat ends. `check.py` adds them back to look for holes.
- **Shape:** blocks of 4 x 5 cells or more have a raised panel, and niches are arches, so that no large block is bare.
- **Baked shadow:** `tools/assets/lib/shadow.py` works out how open each corner is, and the scripts for walls and props keep it in the vertex colour `COLOR_0`: linear grey, 1 where it is open and near 0 in the deepest places. The game multiplies the light by the red channel. At the ends of a section the shade depends only on the depth, so that every section joins.
- **Texture:** it repeats 6 times around and 2 times up a section, so it needs a repeating sampler. Multiply the wall's light by it, not the finished colour, or the far end no longer fades to the dark colour.
- **Props** stand only at the `propSpots` of a wall's JSON, behind the shaft radius. They have the wall's colour and finish, so that they never look like something to hit. A prop fits in a box of 1.2 x 0.76 x 0.32 m.

A place has `x`, `y` and `z` in metres from the centre of its section, where the middle of the prop's base goes, and `turn`, the prop's turn around +y in radians. If a section is turned by `t`, turn the place by `t` around +y and add `t` to `turn`. `width` and `height` are the size of the niche.

### How to add a world

Every world with its own walls and props is one module, `tools/assets/lib/worlds/wNN.py`. `make_wall.py`, `make_prop.py` and `check.py` find it by its name, so none of them needs a change.

| File in `tools/assets/lib` | Holds |
| --- | --- |
| `walls.py` | What all walls share: the rules, the mesh, closing a section, the shades at its ends, places for props, and the measurements of `check.py` |
| `blocks.py` | Builder of rounded blocks on a grid, with panels and arched niches (w01) |
| `stones.py` | Builder of stones with uneven outlines and no grid, with missing stones as niches (w02) |
| `growth.py` | Moss, ivy and tufts of leaves on a wall of `stones.py` |
| `props.py` | Parts of props: `stone`, `ring`, `tube`, `turned` for round shapes, `blade` for leaves |
| `worlds/wNN.py` | The recipes of one world |

1. Copy the module that is closest. It needs these names: `WALLS`, a recipe for each of the 4 variants; `wall(variant, seed, size)`, a finished `walls.Section`; `ends(size)`, the simplest section with the ends that all sections of the world have; `END_SHADES`, the shades there by depth; and `PROPS`, a function for each of the 3 props.
2. Choose a builder. A new outline needs new numbers in a recipe, and a new kind of shape needs a builder of its own. Give a builder shapes that differ in rhythm and outline, not the same ones with noise. A builder puts triangles in a `walls.Mesh` and ends with `walls.close()`.
3. Fix the ends first. Whatever crosses an end must have the same places, normals and shades there in every section, three times around, and the lower end is the upper one turned by 60 degrees. Only sections of the same world join.
4. Let normals open outwards. In `stones.py` a normal is the slope of a shape that is round everywhere, so it cannot show a dent.
5. A corner's `least` and `most` limit its baked shade. Equal values fix it, and such triangles neither give nor get shadow: use that for small parts such as leaves. A lower `most` for the large shapes lets the small ones stand out, because the shade also mixes the dark and the main colour.
6. Build, check and look, also without colour beside another world. Then hand over to `asset-checker`.

```bash
for v in 1 2 3 4; do blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/make_wall.py -- --world w02 --variant $v; done
for p in 1 2 3; do blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/make_prop.py -- --world w02 --prop $p; done
```

After a change to a shared file, rebuild the worlds that use it and compare the files with `assets/models`: they must be the same byte for byte.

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

Run `tools/assets/lib/test_asset_config.py` the same way after changing the loader, `style.json` or `docs/style.md`.

## Steps for one asset

1. Read `style.json` and the asset's entry in `manifest.json`.
2. Write or edit the script and run Blender without a window.
3. Run `check.py`. Fix failures before going on.
4. Render previews: 4 angles, plus one inside the shaft at game camera distance.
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

The shaft view of `preview.py` hides a wall behind its own plain tube. Judge walls and props with `preview_well.py`, which stacks 12 mixed sections and copies the game's wall formula and baked shadow, so change it with the shader. `--no-shadow` leaves the shadow out:

```bash
blender --background --factory-startup --python-exit-code 1 \
  --python tools/assets/preview_well.py -- --world w01 --mix 2 --panes 10 20 30
```

For sounds, `preview_sound.py` draws waveform and spectrogram sheets instead of `preview.py`. An event's sounds are compared with each other, so check them together.

`check.py` fails an asset it has no rules for, so add its rules with its script. It also refuses textures, vertex colours and material extensions unless the rules name them. Run `tools/assets/test_check.py` after changing `check.py`, and `tools/assets/lib/test_blender_tools.py` after changing the shared Blender steps. `preview.py` shows the asset 10 m below the camera; change this with `--distance`. It draws see-through assets with the game's formula from `shaders/smashwell/`: bevels and sides as bands of thick glass, and pale flat faces. Change both together. `tools/assets/test_preview.py` checks that they match, so run it after changing either.

A broken pane passes only if its GLB and JSON agree: the same shards, centres and outlines, with z = -Blender y. Each shard's origin is the area centre of its outline, halfway through the glass.

## Rim of a pane

- **Two rims:** the rim has 24 sides in the JSON and 72 in the models. The rules use the JSON, so it must not change with the look. Every corner of the 24 is also one of the 72.
- **Why 72:** at 10 m on a 1080 x 2340 screen, the middle of a side is 3.9 pixels inside the true circle with 24 sides, 1.0 with 48 and 0.4 with 72. At 5 m it is 7.8, 2.0 and 0.9. Under half a pixel cannot be seen.
- **Same rim, whole or broken:** both have the 72 sides, so the edge does not move at a hit.
- **What may differ from the JSON:** a shard's bottom face has exactly the outline in the JSON. From the foot of the bevel up, its rim edges bulge out by at most 0.026 m, never past the circle. A crack runs on in its own direction to the rounder rim, so neighbours still meet. `check.py` refuses a bulge anywhere else, and any gap.
- **Whole panes are open below:** the file has only the bevel and the flat top, because the game always sees a whole pane from above. The preview from below is therefore empty. `check.py` adds the side and bottom to look for holes. Shards tumble, so they are closed.

## Automatic checks

| Check | Limit |
| --- | --- |
| Wall section | 2,800 triangles, with no outside or flat ends |
| Prop | 768 triangles |
| Whole pane | 220 triangles, with no side or bottom |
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

**Triangles in one frame**, with every pool of `lib/render/well` full and the largest models of world 1. The limit in `docs/architecture.md` is 60,000.

| Part | Triangles |
| --- | --- |
| 10 wall sections, 2,762 and 2,672 by turns | 27,170 |
| 24 balls of 432 | 10,368 |
| 6 props of 768 | 4,608 |
| 4 power-ups of 768, the stand-in ring | 3,072 |
| 20 gems of 62, each with a copy for its rim | 2,480 |
| 60 flying shards, the largest of 3 panes of pattern 3 | 2,628 |
| 16 whole panes of 214 | 3,424 |
| 24 glints of 8 | 192 |
| Together | 53,942 |

The shard row counts real shards, 14 to 74 triangles each. A shard flies for 1.5 s, and 60 come from at least 3 panes. If all 60 were of the largest kind, it would be 55,754.

A broken pane has 620 to 928 triangles instead of 214. It counts in full while any shard is in place, because the renderer sends the whole pane and only shrinks the missing shards to nothing. So each adds up to 714: 8 of the largest fit, with 59,654, and 9 do not, with 60,368. If all 16 panes were broken it would be 65,366. Every pool full at once is unlikely: a run on the emulator reached 36,908.

**Power-up models must stay under 320 triangles.** With that the total is 52,150, which leaves room for 10 broken panes.

## Rules

- Record the Blender version in `manifest.json` and stop if a different one is used.
- Every random choice uses the manifest seed. The same seed gives the same asset.
- Blender's Z axis is up. Export GLB with +Y up and check one asset's direction in the game first.
- Join parts and use one material per asset where possible, to keep drawing fast.
- Sound tools are in `docs/audio.md`.
- No downloaded models, textures, samples or music.
- `build_all.sh` works on a clean machine with one command and ends with a report of passed, failed and fallback assets.
