# Asset pipeline

Agents make every asset by writing and running Blender Python scripts. No person makes, edits or approves one. Exceptions: the text font (open licence) and store screenshots (captured from the running game).

## Asset list

| Asset | Count | Name | Output |
| --- | --- | --- | --- |
| Shaft wall sections | 48 (4 per world) | `w07_wall_03.glb` | GLB |
| Background props | 36 (3 per world) | `w07_prop_02.glb` | GLB |
| Wall textures | 12 (1 per world) | `w07_tex_01.png` | PNG, 512 px |
| Whole panes | 8 types | `glass_gap_whole.glb` | GLB |
| Broken panes | 32 (4 per type) | `glass_gap_break_02.glb` + `.json` | GLB, JSON |
| Door, button, rods | 3 | `mech_door_01.glb` | GLB |
| Gems, whole and broken | 6 | `gem_jade_whole.glb` | GLB |
| Ball and power-ups | 4 | `item_ball_01.glb` | GLB |
| Menu and button icons | 20 | `ui_pause_01.png` | PNG, clear background |
| App icon, feature graphic | 2 | `store_icon.png` | PNG, 512 x 512 and 1024 x 500 |
| Sound effects | 30 | `sfx_break_04.ogg` | OGG |
| Music loops | 13 | `music_w07.ogg` | OGG |

Pane types: flat, gap, rotating, thick, frosted, iris, linked, heart.

Each broken pane has a JSON file listing every shard's ID, centre, outline, neighbours and whether it touches the rim. The game rules use it.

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

For sounds, `preview_sound.py` draws waveform and spectrogram sheets instead of `preview.py`. An event's sounds are compared with each other, so check them together.

`check.py` fails an asset it has no rules for, so add its rules with its script. It also refuses textures, vertex colours and material extensions unless the rules name them. Run `tools/assets/test_check.py` after changing `check.py`, and `tools/assets/lib/test_blender_tools.py` after changing the shared Blender steps. `preview.py` shows the asset 10 m below the camera; change this with `--distance`. It draws see-through assets with the game's formula from `shaders/smashwell/`: solid white bevels and sides, and pale flat faces. Change both together. `tools/assets/test_preview.py` checks that they match, so run it after changing either.

A broken pane passes only if its GLB and JSON agree: the same shards, centres and outlines, with z = -Blender y. Each shard's origin is the area centre of its outline, halfway through the glass.

## Automatic checks

| Check | Limit |
| --- | --- |
| Wall section | 1,500 triangles |
| Prop | 800 triangles |
| Whole pane | 200 triangles |
| Broken pane | 12 to 24 shards, 40 triangles each |
| Gem or ball | 320 triangles |
| Shape | No holes, no inside-out faces, size in metres, centre point set, transforms applied |
| Shard fit | Shards fill at least 98% of the whole pane |
| Shard data | Every shard has a path to the rim before breaking |
| Sound effect | Under 1.5 s, no clipping, within 2 dB of the group's loudness |
| Music | Whole number of beats, no click at the loop point |
| All assets | 45 MB in total |

## Rules

- Record the Blender version in `manifest.json` and stop if a different one is used.
- Every random choice uses the manifest seed. The same seed gives the same asset.
- Blender's Z axis is up. Export GLB with +Y up and check one asset's direction in the game first.
- Join parts and use one material per asset where possible, to keep drawing fast.
- Sound tools are in `docs/audio.md`.
- No downloaded models, textures, samples or music.
- `build_all.sh` works on a clean machine with one command and ends with a report of passed, failed and fallback assets.
