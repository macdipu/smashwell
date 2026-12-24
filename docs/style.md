# Style

This is the art director's file. Every asset script reads its colours and shapes from `tools/assets/style.json`, which is made from the tables below. `preview_worlds.py` draws all worlds side by side.

## Look

- Simple solid shapes with small bevels. No detailed textures, faces, logos or writing.
- One main colour, one dark colour and one accent per world.
- Glass is pale and see-through with bright edges. It must be the clearest thing on screen.
- Walls are darker and duller than glass and gems.
- Fog has the dark colour at 40% of its brightness, so the middle of the well is the darkest place. It starts beyond 30 m for glass, gems and balls. Walls turn towards it from the camera on, so that things stand out in front of them.
- Light falls softly around a wall, from the main colour in the light to the dark colour in the shade. Even the side away from the light has shape. Edges that face the light and the camera shine in white mixed with the accent. Joints and niches show the shadow baked into the model.

## Quality bar

The owner wants the game to look rich and finished (2026-12-24). These are qualities to reach with our own shapes, colours and layouts:

- **Depth:** the well fades through a smooth colour change with distance, from the world's main colour to its dark colour, never to one flat colour.
- **Metal:** balls look like polished metal, with a bright highlight, a dark band and a hint of the world's colours.
- **Glass:** panes catch the light at flat angles and have crisp bright edges. Breaking glass throws small glints as well as shards.
- **Glow:** gems have a soft light at their heart that is visible from far away.
- **Restraint:** large calm surfaces, few colours, and one clear thing to look at.

The owner saw the build of `33f720d` and found it cheap (2026-12-24). A new look must fix these causes:

- **Smooth edges:** no stair steps on edges, and nothing round shows its corners at game distance.
- **Solid walls:** joints, niches and the places under ledges are darker than open surfaces. Blocks have a lit edge and a hint of polish, and near walls are clearly richer than far ones. No large area is one flat tone.
- **Thick glass:** an edge is a band of glass with a bright line, a darker inside and a tint, not a solid white bar. It stays easy to see.
- **Cut gems:** facets differ in brightness and flash as the gem turns. The glow sits inside the crystal and does not hide the facets.
- **Deep well:** the middle of the well is the darkest place, so gems and glass stand out against it.
- **Name:** the name on Home is our own drawn lettering in cut glass, not a font with a shadow. The app icon shows the same glass and ball.

Reflections and glows are cheap formulas in our own shader. Edge smoothing may use multisampling. No other extra render passes, and the limits in `docs/architecture.md` still hold.

## Worlds

| Key | Name | Main | Dark | Accent | Wall shape | Props | Mood |
| --- | --- | --- | --- | --- | --- | --- | --- |
| w01 | Dawn Well | #A9D3EE | #35566E | #FFD9A0 | Smooth rounded blocks | Small clouds, rings, pebbles | Calm morning |
| w02 | Moss Shaft | #7FB069 | #23402B | #F2E8B6 | Uneven stone blocks | Leaves, vines, mushrooms | Quiet garden |
| w03 | Lantern Deep | #8A5A3C | #1F1626 | #FFB347 | Wooden beams | Lanterns, ropes, brackets | Warm dark |
| w04 | Tide Pipe | #3FA7A3 | #0F3D4C | #F6F1D1 | Round pipes | Bubbles, valves, shells | Under water |
| w05 | Ember Core | #C8402F | #1C0F12 | #FFC14D | Cracked rock | Coals, chains, vents | Heat |
| w06 | Star Floor | #7C5CD6 | #170F35 | #F7E27C | Thin floating frames | Stars, rings, crystals | Open space |
| w07 | Frost Vault | #DCEFF8 | #46718A | #7FE3FF | Sharp ice blocks | Icicles, snowflakes, frozen bubbles | Cold and still |
| w08 | Clockwork Drop | #B98B4B | #33251A | #E8E3D5 | Metal plates with rivets | Gears, pendulums, springs | Busy machine |
| w09 | Mirror Hall | #C3CAD3 | #2D3340 | #E68AB8 | Tall flat mirrors | Frames, spheres, prisms | Strange and clean |
| w10 | Storm Throat | #5D6B7A | #14181F | #F4F06B | Twisted panels | Clouds, bolts, torn flags | Danger |
| w11 | Coral Night | #F07C9B | #16204A | #66F2D5 | Branching coral | Coral fans, sea stars, glowing dots | Night glow |
| w12 | Glass Heart | #F1D9A0 | #6B4A1E | #FFFFFF | Ribs around a core | Rings, sparks, petals | Grand finish |
| w13 | Tile Bath | #285CC2 | #12193D | #FFB797 | Overlapping round scales | Water jugs, basins, lily flowers | Cool and bright |
| w14 | Paper Fold | #FFC1CE | #5A3252 | #79E5EB | Zigzag paper folds | Paper birds, paper boats, folded fans | Light and playful |
| w15 | Willow Weave | #7B8034 | #2E2210 | #FFC0AA | Woven bands | Baskets, spindles, balls of yarn | Homely |
| w16 | Velvet Drop | #913474 | #210F2C | #F3D392 | Buttoned diamond cushions | Tassels, cushions, candlesticks | Rich and hushed |
| w17 | Honey Hollow | #E6B700 | #4F2011 | #F6F0CA | Honeycomb cells | Honey pots, honey dippers, straw hives | Sweet and busy |
| w18 | Fossil Bed | #115E77 | #071725 | #F0BC89 | Slabs with coiled fossils | Coiled fossils, old bones, stone eggs | Long ago |
| w19 | Dune Drift | #F87724 | #4B1428 | #A0F0E5 | Wind-worn layers | Cacti, rock arches, sundials | Hot and wide |
| w20 | Northern Veil | #BF51C7 | #0E2043 | #97FBBB | Hanging swags of cloth | Crescent moons, hand bells, wind chimes | Dreamlike |
| w21 | Signal Tower | #584A43 | #140E0C | #FFA571 | Round stepped dishes | Dish aerials, radio valves, horn speakers | Dark and electric |
| w22 | Lilac Arbour | #BEA1E8 | #4C2449 | #D1F492 | Crossed garden lattice | Flower pots, bird houses, watering cans | Soft evening |
| w23 | Quiet Library | #007950 | #072018 | #F6C668 | Shelves of book spines | Stacks of books, inkwells, hourglasses | Hushed and old |
| w24 | Sun Crown | #31CEF7 | #211D50 | #FDDB72 | Sunbursts of rays | Crowns, spyglasses, globes | Royal and open |

Endless worlds get their look from a seed. See "Endless worlds" below.

From w13 on, no world shares a wall shape or a prop with another, and its main colour is at least 0.085 in OKLab from every other one. The loader checks this. w01 to w12 are older and not that far apart: w01 and w09 have main colours only 0.045 apart, w01 and w07 0.10. Their walls, dark colours and accents differ. Rings are in w01, w06 and w12, and clouds in w01 and w10: the notes below keep them apart.

`standOut` in `style.json` holds the smallest distance that glass, gems and the ball must keep from the walls. It is worked out with the game's wall formula at 6, 20 and 40 m, in the light and away from it, without the shine on edges and the baked shadow. Every world must pass.

### Notes for the modeller

All walls follow the rules in `docs/assets.md`. For every world:

- A joint that runs all the way around the shaft at one height is at most 0.145 m deep. Deeper ones only run upright or in steps.
- Shapes that repeat 6, 12, 18 or 24 times around fit the turn of 60 degrees between sections.
- A flat face 1 m wide is 0.04 m further back at its sides than in its middle. Start from the middle.
- Each section has 1 or 2 niches for props, in a frame that suits the wall. A niche hides part of the pattern, never the ends.
- The ends are at most 0.17 m deep, so that where two kits meet, only a dark joint shows.
- Sketches of all walls are in `tools/assets/lib/wall_sketches.py`. They show the idea and pass the rim rule. The triangles are estimates without niches; nothing but w01 is built.

| Key | Wall | Triangles, about | Props |
| --- | --- | --- | --- |
| w01 | Built. Blocks with raised panels, and arched niches | 2,762 at most | Built |
| w02 | About 90 loose stones of 4 to 6 corners, no two alike. Bed joints step, so none runs around the shaft | 2,300 | Hanging vines hang from a small ledge inside the box |
| w03 | Level beams 0.6 m high, 12 upright posts in front of them. Joints between beams 0.15 m deep at most | 1,700 | A rope is a coil on a peg |
| w04 | Upright pipes, 12 wide and 24 thin, with collars. The gaps between pipes are deep but narrow | 2,000 | A bubble is a closed ball: props are not see-through |
| w05 | About 48 flat slabs, each tilted a little, with sharp cracks. Cracks over 0.2 m deep only where they run upright | 1,900 | A vent is a low cone with a hole |
| w06 | Frames cannot float, or holes would show. Read it as thin frames, one inside another, standing 0.1 m out from a plain back wall | 2,400 | The ring is one planet with a ring, not the loose rings of w01 |
| w07 | Tall ice points with flat facets and hard edges, in rows that step | 1,200 | Snowflakes lean on the wall and are 0.06 m thick |
| w08 | About 36 plates, each lapping over the one below by 0.03 m, with 6 rivets of 6 triangles | 2,000 | Pendulums stand still |
| w09 | A mirror cannot reflect. Read it as 12 tall flat faces with thin deep seams, cut at different heights. A flat face 1.57 m wide is 0.1 m deeper at its sides, which the rim rule allows | 700 | Frames are empty |
| w10 | 24 tall panels, each twisted: one upper corner and the lower one across from it stand out | 1,500 | The cloud has a flat base and a high top, unlike the round ones of w01 |
| w11 | Coral as flat relief on a back wall 0.14 m deep, never free branches. 24 stems of at most 8 twigs | 2,600 | A fan is a plate with slits. Dots are small balls on stalks |
| w12 | The core is the open shaft itself. 18 upright ribs that sway, sharp in front, hollow between | 1,700 | Rings are three, linked, to tell them from w01 |
| w13 | 144 round scales in 8 rows. Each hangs over the row below and stands out 0.08 m more at its tip | 2,300 | Lily petals are 8 bent blades |
| w14 | 24 upright folds that change direction every 0.75 m. Flat faces and hard edges, no round ones | 1,500 | Flat sheets 0.02 m thick, closed on both sides |
| w15 | 24 bands around and 8 up, over and under by turns. Each patch is an arch of 3 faces. Gaps at most 0.15 m deep | 2,300 | Yarn is a ball with 3 raised bands, not threads |
| w16 | 96 soft diamonds with a round button where 4 meet | 2,300 | A tassel is a bell shape with 8 grooves |
| w17 | 48 six-sided cells 1.57 m wide. The rims stand out, the floors are flat and 0.14 m deep | 1,900 | A hive is 5 stacked rings that get smaller |
| w18 | 4 rows of flat slabs with 24 raised coils, 2 turns each. Joints at most 0.15 m deep | 2,100 | A coil has the turn of the wall, but stands free |
| w19 | 11 wavy level layers of different depth, each hollow under its upper edge. The waves keep one deep layer from going all the way around | 1,600 | Cacti without spines |
| w20 | 36 swags of cloth, 3 folds each, gathered at the sides | 2,200 | Chimes are 5 rods under a bar |
| w21 | 48 round dishes with 3 steps and a small cone in the middle, on a flat wall | 2,400 | A valve is a glass shape drawn solid, on a foot |
| w22 | Two layers of slats that cross, the front one 0.04 m further out, on a back wall 0.145 m deep | 1,900 | Pots with 5 leaves of 4 triangles |
| w23 | 4 shelves with about 40 books each. The space above the books is only 0.15 m deep, or too much of the rim would be free. The niche is a gap between books | 2,200 | Glass of the hourglass is solid |
| w24 | 12 suns with a round middle and 16 sharp rays that run into those of the next sun | 1,900 | A globe hangs in a half ring |

### Six rooms of one world

Optional, T029c decides. The rooms of a world may differ a little without new models. For every world, glass, gems and the ball still stand out within these numbers. A test checks it.

| Room | Fog brightness | Accent in the light on edges | Places with a prop |
| --- | --- | --- | --- |
| Meet | 0.40 | 0.85 | 3 of 4 |
| Practise | 0.40 | 0.85 | 3 of 4 |
| Calm | 0.40 | 1.00 | All |
| Mix | 0.38 | 0.85 | 3 of 4 |
| Push | 0.34 | 0.75 | 2 of 4 |
| Test | 0.30 | 0.65 | 1 of 4 |

Change them slowly over the first 3 s of a room.

## Screens

Each world has its own colours and one ornament on Home, the counters, Settings and game over. Layout, sizes, tap areas and the shape of the glass stay the same everywhere.

| Colour in `worlds.<key>.screen` | Used for |
| --- | --- |
| `stone` | The painted well in full light. It fades to `deep` |
| `panel`, `quiet`, `button` | Slabs under text, other buttons, the main button: top, middle and bottom |
| `text`, `buttonText` | Text on `panel` and `quiet`, and on `button` |
| `edge` | The slanted edges and the side of slabs |
| `light` | The glow from below, a lit switch, the best depth |

- They all follow from the world's three colours by the rules in `screens` of `style.json`, so endless worlds get theirs the same way. The loader fails if they differ from the rules.
- Text has a contrast of at least 4.5 to 1, measured with white behind the slab, which is worse than any world. The least is 5.6 in the 24 worlds.
- The red of a warning and of a low ball count stays the same in every world.
- `ornaments.<key>` is one small drawing: a list of `[tone, points]`, drawn in this order, x to the right and y down, from -1 to 1. Tones: `light` is the screen's `light`, `middle` its `edge`, `shade` its `deep` mixed 30% towards `edge`. It stands above the title or on a panel, 40 to 72 dp wide, takes no taps and is not read aloud.

**In the app:** list `tools/assets/style.json` under `assets:` in `pubspec.yaml` and read it once at the start, like `balance.json`. Then no colour is copied by hand. `screen_colours` and `ornament_tones` in `tools/assets/lib/looks.py` are the rules to write again in Dart for endless worlds, and the 24 worlds in the file test them.

## Endless worlds

After w24 a seed makes each world. `endless` in `style.json` holds the numbers and `tools/assets/lib/looks.py` the steps. Colours are in OKLCH: light from 0 to 1, strength, and hue in degrees.

- **Same seed, same world:** the look depends only on the seed of the run and the number of the endless world, not on the world before it.
- **Main colour:** the hue moves on by 137.5 degrees each world, give or take 12, and starts at least 90 from the hue of w24. Brightness goes through three bands in turn: light (0.80 to 0.88), middle (0.64 to 0.73), deep (0.46 to 0.54). So neighbours always differ in both.
- **Zones to avoid:** yellow and olive are never darker than 0.56, or they look dirty. Green is never lighter than 0.70, or it hides the jade gem.
- **Dark colour:** the hue of the main colour, or turned 35% or 70% of the way to blue-violet (280).
- **Accent:** light (0.82 to 0.93), with a hue 120 to 240 degrees from the main colour.
- **Limits:** glass, gems and ball must stand out as in the designed worlds (`standOut`), and at most one gem may need a white rim. If not, the seed tries again, up to 40 times. After that the world takes the colours of its wall's own world.
- **Walls:** the kits come in a mixed order that uses all 24 before one returns. In half of the worlds every fourth section is one variant of a second kit from the same family: soft, stone, built or sharp.
- **Props:** one from the wall's kit, one from its family, one from any other. All have the wall's colour.
- **Light:** fog brightness 0.32 to 0.42. The direction of the light never changes, because the shapes depend on it.
- **Screens and ornament:** the same rules as above, and the ornament of the wall's kit.
- **Name:** a word for the colour and one for the wall, such as "Teal Haven". When the app shows them, the words belong in the translation file.

**Tested** with 10,000 seeds and 4 worlds each: no world broke a limit, 9 tries at most. The smallest distance from the walls was 0.385 for glass, 0.140 for a gem (jade) and 0.285 for the ball. Main colours of neighbours were at least 0.144 apart, and text had a contrast of at least 5.49.

**How many worlds.** There are 2^32 seeds, so in numbers there is no end. But only about 23 sets of colours differ clearly (0.1 in OKLab), and there are 146 wall mixes, which makes about 3,000 clearly different worlds. This is our measure, not a test with players. The shapes are the weak point: after 24 endless worlds each wall has been seen, and only colours, second kits and props change.

## Glass and gems, same in every world

| Item | Colour | Shape |
| --- | --- | --- |
| Glass | #E6F7FF at 25% opacity, edges #FFFFFF | 0.05 m thick |
| Thick glass | #BFE0F2 at 40% opacity | 0.15 m thick |
| Frosted glass | #F2F8FB at 85% opacity | 0.05 m thick |
| Amber gem | #FFB000 | Square crystal with cropped corners |
| Jade gem | #00B37A | Eight-sided diamond |
| Star gem | #FF5FA2 | Five-pointed 3D star |
| Ball | #D9DDE2, metal | Sphere |
| Feather / Burst / Rain | #9AD8FF / #FF7043 / #8C7BFF | Leaf / spiked ball / drop |

The edge of glass is a band of thick glass: a bright line where it meets the flat glass, a fainter one on its outer side, and a darker blue-green between them. More than about 10 m away the band is so thin that all of it is bright. Beyond 5 m a pane also gets clearer towards the middle of the well, so that panes behind each other do not turn it milky. Near the wall it stays as strong as before.

Only the near side of glass is drawn, so each opacity is that of the whole pane seen straight on, and it rises at flat angles. It is not that of each of its two faces. A gem then stays easy to see behind three panes in a row, and a pane that fills the screen shows by its stripe without paling the well.

Where glass breaks, up to 24 thin sparks (white in the middle, #FFF0C8 towards the tips, 0.25 to 0.55 m long) burst from the hit and fade within 0.3 s. They are warmer than the white edges of glass, to tell them apart. Reduced motion leaves them out.

Gems glow softly from a small place inside, each facet has its own brightness, and a facet flashes when it mirrors one of three lamps around the well. Fog hides them later than other things. The ball mirrors the main colour of its world. If a gem is close to the world's main colour, give it a white rim. Close means an OKLab distance under 0.15. That is amber in w12, w17 and w19; jade in w02, w04 and w15; star in w11 and w20. At most one gem of a world may need it. The loader recalculates this list and fails if `style.json` differs.

## App icon

A metal ball breaking a pale glass disc, seen from above, on a dark blue shaft, with warm light behind the ball. No text. It must read clearly at 48 px.

## Not allowed

Copied layouts, characters, logos or colour schemes from another game, and any image or model from the internet.
