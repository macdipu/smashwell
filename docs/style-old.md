# Style of the old look

What the game still shows until T063 and T083 replace each world: open places in the dark seen from above ("Light in the dark", 2026-12-24), and the walled well of world 1. Its values in `style.json` are everything outside `daylight`. `lib/`, the asset scripts and their tests read them, so do not change them for the new worlds. `docs/style.md` has the new look and wins for everything made from stage R on.

"Glass and gems", "Door, button and rods", "App icon" and "Not allowed" below also hold for the new look, with the day colours that `docs/style.md` adds. "Buttons and letters" holds until T064b.

## Look

- Every world is an open place in the dark, seen from high above. No tube, no shaft and no closed wall.
- What glows gives the light: one main light and one second light in each world. Everything else is dark and quiet.
- Simple solid shapes with small bevels. No detailed textures, faces, logos or writing.
- Glass is pale and see-through with bright edges. It must be the clearest thing on screen.
- Gems, balls and glass are the clearest things in play. Large glowing areas stay much darker than they are, and only small lights are bright.
- The middle of the view is calm: the haze is strongest there, and large shapes stand at the sides.

The play zone stays as it was: a free column of 3 m radius with round panes, and a camera that falls straight down. Nothing of the world comes closer to its middle than 3.3 m, except the frames of panes.

## Quality bar

The owner wants the game to look rich and finished (2026-12-24). These are qualities to reach with our own shapes, colours and layouts:

- **Depth:** three layers move at different speeds: landmarks close by, single pieces further down, and the far ground. All of them fade into the haze.
- **Metal:** balls look like polished metal, with a bright highlight, a dark band and a hint of the world's colours.
- **Glass:** panes catch the light at flat angles and have crisp bright edges. Breaking glass throws small glints as well as shards.
- **Glow:** gems have a soft light at their heart that is visible from far away.
- **Restraint:** large calm surfaces, few colours, and one clear thing to look at.

The owner saw the build of `33f720d` and found it cheap (2026-12-24). A new look must fix these causes:

- **Smooth edges:** no stair steps on edges, and nothing round shows its corners at game distance.
- **Solid shapes:** corners and the places under things are darker than open surfaces, and near things are clearly richer than far ones. No large area is one flat tone.
- **Thick glass:** an edge is a band of glass with a bright line, a darker inside and a tint, not a solid white bar. It stays easy to see.
- **Cut gems:** facets differ in brightness and flash as the gem turns. The glow sits inside the crystal and does not hide the facets.
- **Calm middle:** the haze is strongest in the middle of the view, so gems and glass stand out against it.
- **Name:** the name on Home is our own drawn lettering in thin glowing strokes, not a font with a shadow. The app icon shows the same glass and ball as the game.

Reflections and glows are cheap formulas in our own shader. Edge smoothing may use multisampling. There are no other extra render passes, so no blur and no bloom, and the limits in `docs/architecture.md` still hold.

## Worlds

| Key | Name | Hour | Place | Far ground from above | Near landmarks | Silhouette |
| --- | --- | --- | --- | --- | --- | --- |
| w01 | Dawn Well | First light | A sea of clouds before sunrise | Long cloud banks with dark gaps | Cloud tower, Round stone arch | Round heaps |
| w02 | Moss Valley | Deep forest night | A valley of giant mushrooms | A winding stream between moss cushions | Giant mushroom, Fallen trunk, Fern crown | Broad caps on tall stems |
| w03 | Lantern Deep | Late evening, warm air | A village on stilts over a black lake | Boardwalks that cross over water | Stilt house, Rope bridge, Lamp mast | Steep roofs on thin legs |
| w04 | Tide Lights | Full moon over the shore | Tidal flats with the sea far out | Curved lines of foam on wet sand | Leaning sea stack, Giant shell, Wreck ribs | Leaning blocks with flat tops |
| w05 | Ember Core | Night lit by embers | A cracked lava plain | Cracks between black plates, and one lava river | Black spire, Small volcano, Core on chains | Sharp black spikes |
| w06 | Star Floor | No air, only stars | Open space above a star spiral | One great spiral of stars | Planet with a ring, Broken moon, Crystal rock | Large balls and thin rings |
| w07 | Frost Vault | Moonlight on ice | A frozen lake between ice needles | Straight cracks between large plates of ice | Ice needle, Ice arch, Frozen wave | Needles |
| w08 | Clockwork Drop | Night shift | A yard of great machines | Wheels with teeth that lie side by side | Wheel tower, Pendulum mast, Coiled spring | Toothed discs |
| w09 | Mirror Hall | Moon in still water | A lake that mirrors standing glass slabs | Rings that spread on still water | Tall mirror slab, Glass prism, Round gate | Tall flat slabs |
| w10 | Storm Throat | Thunderstorm | Above a turning storm | Spiral arms of cloud around a dark eye | Flat-topped cloud, Bent mast, Twisted rock | Flat anvils and bent poles |
| w11 | Coral Night | Deep sea | An open sea over a reef | Rings of coral on a dark floor | Giant jellyfish, Branching coral, Rock with tubes | Domes with long threads |
| w12 | Glass Heart | Eclipse | A plain around a giant glass heart | Straight rays that meet below | Curved glass rib, Crystal flower, Half-open shell of ribs | Curved ribs |
| w13 | Tile Bath | Blue hour after sunset | Open baths on terraces | Square pools with paths of round tiles | Dome on columns, Water stair, Tall jug | Domes on columns |
| w14 | Paper Fold | Festival night | Paper roofs under floating lanterns | Rows of folded roofs and a paper river | Great lantern, Paper crane, Folded tower | Folded lanterns |
| w15 | Willow Weave | Misty summer night | A willow marsh | Woven mats of reed on black water | Willow, Basket tower, Reed bundles | Hanging curtains of twigs |
| w16 | Velvet Drop | Candlelight | An open theatre of cloth | Folds of cloth that fall to the middle | Tent of cloth, Tall candlestick, Giant tassel | Swags and points of cloth |
| w17 | Honey Hollow | Dusk in late summer | A meadow of honeycomb | Six-sided cells, some lit | Hive tower, Leaning honey spoon, Closed flower | Stacked rings, small at the top |
| w18 | Fossil Bed | Starlight | A desert of stone with old bones | Coils in the rock | Arch of ribs, Giant coil, Leaning bone slab | Rib arches |
| w19 | Dune Drift | Last light of the day | High dunes | Wavy crests with dark sides | Rock arch, Tall cactus, Sundial | Long curves |
| w20 | Northern Veil | Northern lights | Snow hills under moving light | A frozen river in many braids | Snow-covered fir, Bell frame, Standing stone | Snowy cones |
| w21 | Signal Tower | City night without a moon | A field of masts and wires | Straight lines with right angles and dots | Lattice mast, Dish aerial, Glass valve | Lattice masts |
| w22 | Lilac Arbour | Soft evening | A garden seen from the air | Crossed hedges with flower beds | Arbour, Tall bellflower, Fountain bowl | Bells on bent stems |
| w23 | Quiet Library | Past midnight | A town of books | Open pages like fields, with lines | Tower of books, Reading lamp, Shelf with a ladder | Crooked stacks |
| w24 | Sun Crown | Dawn behind a dark sun | Palace gardens in the sky | Rays and rings around a dark sun | Sun gate, Star globe, Crown tower | Rays and spires |

Endless worlds get their look from a seed. See "Endless worlds" below.

- Far ground, silhouette, glowing thing, hour, frame and button shape are each there only once in the 24 worlds. The lights of two neighbours are at least 0.14 apart in OKLab, and any two at least 0.045. The loader checks this.
- Warm lights are the most alike, because there are few warm hues: w03, w08, w14, w17 and w24. Their ground, hour and silhouette tell them apart, so never judge one by colour alone.
- w02 was "Moss Shaft" and w04 "Tide Pipe". The new names fit open places.

### Light of each world

`Light` and its second light are the full colours, for screens and Home. In play they are darker, and yellow turns a little towards orange: see "How things glow".

| Key | What glows | Light | Second light | Its colour | Ground | Ground 2 | Haze |
| --- | --- | --- | --- | --- | --- | --- | --- |
| w01 | Edges of clouds lit from below | #FAC092 | Morning star points | #AED7F5 | #23344A | #172137 | #1F243F |
| w02 | Gills and stems of mushrooms | #63E9C4 | Fireflies | #FCC270 | #002826 | #003839 | #001B1C |
| w03 | Lit windows | #FFC75A | Their mirror in the water | #E08256 | #1F1A29 | #3E2815 | #140E1D |
| w04 | Glowing foam | #7ADFF7 | Moonlit pools | #C6DFCA | #132C3A | #223C45 | #072232 |
| w05 | Lava in the cracks | #FF824F | Sparks | #FED25F | #150A09 | #291412 | #1F0606 |
| w06 | Bands of star dust | #B89EFF | Rim light on planets | #8CE9F4 | #0A081B | #20133C | #08061B |
| w07 | Light inside the ice | #C2F2F8 | Blue depth under the cracks | #5AA3EC | #263B48 | #112B40 | #18313F |
| w08 | Hot metal and dials | #E8B36A | Signal glass | #69D3C6 | #231B13 | #372C1D | #180F09 |
| w09 | Edges of the mirrors | #FAB0D9 | The moon on the water | #D3E8F7 | #1A1220 | #322235 | #1F1725 |
| w10 | Lightning inside the clouds | #F5F372 | Cold cloud rims | #92B3CB | #1F2730 | #2D3A44 | #0E141D |
| w11 | Jellyfish | #DB8EF2 | Coral dots | #70F1DA | #0A143A | #162152 | #091235 |
| w12 | The heart under the glass floor | #FFC2C3 | Light in the ribs | #F1E4BF | #240A0D | #39131B | #1B050B |
| w13 | Pools lit from inside | #68A5FF | Lamps under arches | #FFC299 | #222741 | #4C3522 | #1F203E |
| w14 | Paper lanterns | #FFA153 | Pink and teal lanterns | #FC93AC | #1F183B | #302853 | #20133C |
| w15 | Fireflies and willow catkins | #CDEE77 | Mist lit by the moon | #99C9C5 | #162110 | #2D2D11 | #11241C |
| w16 | Cloth lit from behind | #FA7090 | Candle flames | #FDD990 | #2B0A1C | #440F28 | #1E0514 |
| w17 | Honey in the cells | #ECCD20 | Closed flowers | #D09ADD | #331F0A | #462D0B | #35190C |
| w18 | Glowing coils in the stone | #64D1D7 | Warm crystal veins | #F2AB83 | #142A31 | #3C3423 | #021922 |
| w19 | The last sun on the crests | #FF9B90 | First stars and cool shade | #72D0D0 | #4D1B1E | #360E24 | #501C2B |
| w20 | Veils of light | #7CF5A2 | Pink hem of the veils | #E484D0 | #19273A | #1D373F | #0A182F |
| w21 | Red signal lamps | #FF645F | Lit wires | #88D9A5 | #18130E | #25211A | #130B08 |
| w22 | Bellflowers | #DBB4FF | Lamps in the grass | #D6EA83 | #102A1A | #3D2742 | #301E37 |
| w23 | Green reading lamps | #68D7A1 | Gold on the spines | #DEB870 | #2C160C | #3C3423 | #051609 |
| w24 | The ring of light around the dark sun | #F9E596 | Sky at the horizon | #6BCBF7 | #241E4B | #26365C | #242454 |

### What glows, and how large

Each part has its place, the width of its narrower side and what follows from it. A part is small up to 0.6 m on landmarks and props (`near`), 0.15 m on a `frame`, 7.5 m on the far `ground` and 0.1 m for `points`. That is a twentieth of its distance when it is closest in view: about 75 pixels on a screen 1080 wide, a third of a gem.

| Key | Main light | Second light |
| --- | --- | --- |
| w01 | Lower rims of clouds (near, 0.5 m, small); Edges of cloud banks (ground, 6 m, small) | Morning star points (points, 0.08 m, small) |
| w02 | Undersides of caps (near, 2.5 m, large); Rims and spots of caps (near, 0.5 m, small) | Fireflies (points, 0.08 m, small) |
| w03 | Windows (near, 0.5 m, small); Rows of windows below (ground, 4 m, small) | Mirror in the water (ground, 20 m, large) |
| w04 | Lines of foam (ground, 5 m, small); Foam on stones (near, 0.3 m, small) | Moonlit pools (ground, 30 m, large) |
| w05 | Lava river (ground, 25 m, large); Cracks (ground, 4 m, small); Veins in the spires (near, 0.2 m, small) | Sparks (points, 0.08 m, small) |
| w06 | Bands of star dust (ground, 40 m, large); Stars (points, 0.08 m, small) | Rims of planets (near, 0.3 m, small) |
| w07 | Cracks in the ice (ground, 5 m, small); Cores of needles (near, 0.3 m, small) | Blue depth (ground, 30 m, large) |
| w08 | Dials (near, 0.6 m, small); Hot rims of wheels (ground, 5 m, small) | Signal glass (near, 0.3 m, small) |
| w09 | Edges of slabs (near, 0.15 m, small); Rings on the water (ground, 4 m, small) | The moon on the water (ground, 35 m, large) |
| w10 | Clouds lit from inside (ground, 40 m, large); Bolts (ground, 4 m, small) | Cold cloud rims (ground, 7 m, small) |
| w11 | Bells of jellyfish (near, 2 m, large); Rims and threads (near, 0.15 m, small) | Coral dots (ground, 3 m, small) |
| w12 | The heart (ground, 40 m, large); Rays to the heart (ground, 6 m, small) | Light in the ribs (near, 0.2 m, small) |
| w13 | Pools (ground, 14 m, large); Rims of basins (near, 0.3 m, small) | Lamps under arches (near, 0.5 m, small) |
| w14 | Lanterns (near, 2.4 m, large); Lit rims of lanterns (near, 0.4 m, small) | Pink and teal lanterns (ground, 6 m, small) |
| w15 | Fireflies (points, 0.08 m, small); Willow catkins (near, 0.2 m, small) | Lit mist (ground, 40 m, large) |
| w16 | Cloth lit from behind (ground, 25 m, large); Hems (near, 0.3 m, small) | Candle flames (near, 0.3 m, small) |
| w17 | Lit cells (ground, 20 m, large); Drops of honey (near, 0.4 m, small) | Closed flowers (near, 0.5 m, small) |
| w18 | Coils in the ground (ground, 5 m, small); Coils in the stones (near, 0.3 m, small) | Crystal veins (near, 0.15 m, small) |
| w19 | Crests (ground, 7 m, small); Edge of the arch (near, 0.3 m, small) | First stars (points, 0.08 m, small) |
| w20 | Veils of light (ground, 40 m, large); Lines of frost (near, 0.2 m, small) | Pink hem (ground, 6 m, small) |
| w21 | Signal lamps (near, 0.4 m, small); Lamps far below (ground, 4 m, small) | Lit wires (ground, 3 m, small) |
| w22 | Bells (near, 0.6 m, small); Flower beds (ground, 6 m, small) | Lamps in the grass (points, 0.1 m, small) |
| w23 | Lamp shades (near, 1.4 m, large); Lamps far below (ground, 5 m, small) | Gold lines (near, 0.1 m, small) |
| w24 | Ring of light (ground, 25 m, large); Rays (ground, 6 m, small) | Sky at the horizon (ground, 60 m, large) |

### Frames and props

A pane is held by its frame, which is what a player sees of the world up close. Each frame has an open side of at least a third of the rim, so that rims behind each other never look like a tube. A frame may have a glowing line on its outer side, at most 0.15 m wide.

| Key | Frame | How it hangs there | Props |
| --- | --- | --- | --- |
| w01 | Smooth pale stones, side by side | Rests on three small clouds | Small cloud, Stone ring, Pebble string |
| w02 | A bent vine with leaves | Tied to two stems with vines | Small mushrooms, Curled fern, Moss stone, Seed pod |
| w03 | Wooden planks with iron nails | On ropes from the masts | Oil lamp, Coil of rope, Barrel, Small boat |
| w04 | Driftwood, bound with weed | On poles that stand in the sand | Shell, Starfish without a glow, Net, Buoy |
| w05 | A ring of black iron | On four chains from the spires | Chain, Coal heap, Steam vent |
| w06 | A thin metal hoop | Floats, turned by two small thrusters | Star rock, Small moon, Satellite with sails |
| w07 | Clear ice with sharp corners | Frozen to two needles | Icicle, Snow heap, Frozen bubble |
| w08 | Bolted steel plates | In three claws of a crane | Small wheel, Spring, Pressure clock, Oil can |
| w09 | A thin silver band | Clamped between two slabs | Silver ball, Empty frame, Step stone |
| w10 | Riveted strips, one torn loose | On cables that pull tight | Torn flag, Weather cock, Rain cloud |
| w11 | A ring of coral | On threads of a jellyfish | Coral fan, Sea star without a glow, Tube sponge, Fish shoal |
| w12 | Three glass ribs, grown together | Grows from two ribs | Glass petal, Ring of splinters, Small rib |
| w13 | Glazed round tiles | On four slim columns | Jug, Basin, Lily flower, Stack of tiles |
| w14 | Folded paper strip | Carried by three lanterns | Small lantern, Paper boat, Folded fan, Paper bird |
| w15 | Woven willow | On braided cords from a branch | Basket, Ball of yarn, Reed boat, Spindle |
| w16 | A cord wound with gold thread | On four tasselled cords | Cushion, Candle group, Tassel |
| w17 | Six bars of wax | Hangs in drops of honey | Honey pot, Straw hive, Honey spoon |
| w18 | A curved bone in two halves | Held between two ribs | Coil, Stone egg, Old bone |
| w19 | Red clay with a cut pattern | On two poles in the sand | Clay jar, Cactus, Tent flag, Flat stone |
| w20 | A wooden sled runner with fur | On a frame of birch poles | Hand bell, Snow lamp, unlit, Half moon sign, Fir branch |
| w21 | Cable in a metal ring | On wires between masts | Small dish, Horn speaker, Fuse box, Insulator |
| w22 | White garden wood | On two garden posts | Flower pot, Bird house, Watering can, Hedge ball |
| w23 | A leather strap with a buckle | On two silk ribbons | Pile of books, Ink pot, Hourglass, Rolled map |
| w24 | A gold band with rays | On four rays of the sun gate | Globe, Spyglass, Small crown, Flag |

Notes for the modeller:

- Landmarks are numbered in the order of the table. The first one is the one on Home.
- Seen from above a landmark must still be known by its outline. Lean it by 5 to 15 degrees, or give it side pieces at different heights.
- **w06:** there is no ground. The spiral is flat, and dust between its arms is the second ground colour.
- **w10:** lightning is a slow glow inside a cloud, over at least 1 s, at most once in 4 s and never over the whole picture. No flashes. Reduced motion keeps it at half brightness.
- **w11:** jellyfish have a bright rim and a dark top, so that they do not look like a gem from above.
- **w14:** lanterns are at least 2.4 m wide and have a dark lid. From above a player sees a dark disc with a lit rim, not an orange crystal.
- **w18:** warm crystals are thin veins in the stone, never loose crystals.
- **w20:** the veils of light are wide flat strips far below, solid and soft in colour, not see-through layers.

### Buttons and letters

| Key | Letters of the name | Button |
| --- | --- | --- |
| w01 | Soft, thick | Pill with a rising half sun |
| w02 | Round | Circle of spores |
| w03 | Square | Window with a round top |
| w04 | Round | Pill with a wave below |
| w05 | Square, broken | Broken stone plate |
| w06 | Round, wide | Orbit |
| w07 | Square, thin | Ice splinter |
| w08 | Square, wide | Plate with teeth |
| w09 | Thin, tall | Two frames, one shifted |
| w10 | Slanted | Bolt |
| w11 | Round | Jellyfish bell |
| w12 | Pointed | Petal |
| w13 | Round, wide | Tile with bowed ends |
| w14 | Folded | Folded lantern |
| w15 | Round, uneven | Woven band |
| w16 | Thin with thick feet | Curtain |
| w17 | Six-sided | Two cells |
| w18 | Carved | Shell coil |
| w19 | Wide, slanted ends | Dune |
| w20 | Round, slanted | Veil |
| w21 | Square with dots | Signal plate |
| w22 | Round, curled | Blossom |
| w23 | Thin with small feet | Open book |
| w24 | Tall with rays | Sun |

- `button` in `style.json` has the outline as points from -1 to 1, its width for a height of 1 (`aspect`), and thin extra strokes. The app draws them. No image is needed.
- The main button has a line 2.5 dp thick in `line`, a soft painted glow outside it and the strokes in `secondLine`. Other buttons are a plain pill with a line of 1.5 dp in `quietLine` and no glow.
- Inside every outline is a box for the text, 62% of its width and 34% of its height. The loader checks that it does not stick out.
- Only the name SMASHWELL is drawn as thin glowing strokes. All other words are real text.

### Six rooms of one world

The rooms use the same models. Light, landmarks and small things change, and the far ground comes closer from 330 m to 150 m over the whole world.

| Room | Light | Second light | Landmarks | Halos | Points | Places with a prop |
| --- | --- | --- | --- | --- | --- | --- |
| Meet | 85% | 40% | 1 | 6 | 32 | 75% |
| Practise | 85% | 70% | 1, 2 | 6 | 32 | 75% |
| Calm | 100% | 100% | 2 | 8 | 64 | 100% |
| Mix | 90% | 90% | 1, 3 | 6 | 32 | 75% |
| Push | 70% | 50% | 1, 2 | 4 | 24 | 50% |
| Test | 50% | 100% | 1, 2, 3 | 4 | 16 | 25% |

- The two lights are a share between the haze and the colour of play. In Test the second light leads, so the last room looks different at once. There halos and the light on things nearby have its colour instead of that of the main light. Surfaces take at most 50% of it and the far ground none, or the edges of glass would not stand out. Parts that glow keep their own light.
- `Landmarks` are the numbers of the landmarks that appear. A world with two of them leaves out the third.
- In rooms 1 to 5 landmarks and props are shown at 75% of their brightness, with the light on them and on the far ground, and halos at 60%. In full they were too light behind the edges of glass. Glowing parts, frames and the light around frames keep all of theirs. The renderer does this, so `style.json` holds the full colours.
- The shares are for large areas and halos. Small lights stay as bright as they are, and only their number changes.
- Change all of it slowly over the first 3 s of a room.
- Glass, gems, power-ups and the ball stand out in every room. The loader checks it.

## How things glow

No blur, no bloom and no second picture. Each kind of glow has its own cheap way:

| Kind | How it is done | Limit |
| --- | --- | --- |
| Large glowing area: rivers, caps, pools | Its own colour in the material, without shade and with half of the haze of other things. Solid | 0.50 light in OKLCH |
| Small glowing thing: spots, lines, rims | The same | 0.80, or 0.50 if its colour is near a gem's |
| Light on things nearby | Baked into the vertex colours (green), times the colour of the light. A light in a model does not move | As a large area |
| Halo | A soft round disc that only adds light, bright in the middle and 0 at its edge, no texture. It lies below the glowing thing, never above it. One draw call each | It adds 0.5 to 0.8 of the small colour in its middle, but in rooms 1 to 5 only 0.36 if it is not around a frame. 8 in view, 12% of the picture each, 40% together |
| Points: fireflies, sparks, stars | Solid shapes of 10 triangles at most, not see-through | 64, at most 0.1 m wide |
| Air | The colour of the haze | One colour for the whole picture |
| Glow on Home | Painted into the picture of Home by its script | None |
| Glow of buttons and the name | Painted once into a picture by the app, then only shown | None while it does not change |

- `glow_seen` in `looks.py` gives the colour of a light, large or small. Strength is at most 0.17 in both.
- **Near a gem's colour** means less than 0.125 in OKLab from amber, jade or star, measured in the small form. `near_gem` tells which. The main light is near in w01, w03, w08, w10, w17, w21, w24, the second light in w02, w12, w13, w18, w22, and both in w05, w14, w16, w20, w23. In those five the look depends on many small lights and on halos.
- **The middle of a halo is hidden.** The glowing thing covers at least 40% of its radius, so at most 0.29 of the light shows beside it. A thing that covers less gets a weaker halo.
- **Halos do not add up.** Where the inner halves of two would lie on each other in the picture, the one further away fades.
- **Halos around frames** only for panes 12 m away or further, coming in slowly up to 16 m. Nearer they would cover half of the picture. They count among the 8, and one may cover 20%.
- A halo fades out before it would pass its share of the picture, and is gone at 4 m. No halo is around a gem, a ball or a power-up.
- **Draw calls:** the engine cannot batch halos safely. So 8 halos cost 8.
- On a phone that is too slow, halos go first, then points. What counts is the area that they cover, not their strength. The limits are first guesses and must be measured on the lowest-spec phone.

**The opening of a gap pane** has a thin glowing ring, 0.05 m wide, just inside the edge of the glass. Its colour is that of the first of the two lights that is not near a gem, at 0.80. If both are near one, it is the main light mixed with 60% white: `gap_ring` in `looks.py`. The ring is always a full circle. No other thing in a world has a closed thin glowing ring between 1 and 3 m wide: rims of caps, bells and basins of that size have gaps. A frame has an open side, and its glowing line is on the outside.

**Never like a gem.** In play, a glowing thing of the world:

- is not a single closed shape between 0.6 and 1.2 m wide.
- has no facets that flash, no white rim and no turning. Only gems and power-ups have those.
- is not inside the play zone, except the ring of a gap pane and the lines and marks of linked panes.

### What the renderer has and what is missing

Checked against `lib/render` and the prototype of T026c (up to `ce2dafc`, branch `t026c-open-world`). Nothing of it is in the game yet.

| Need | In the prototype |
| --- | --- |
| Far ground, single pieces, frames, points | Yes, with stand-in models made in code. With 10 frames, halos and points: at most 67 draw calls and 22,867 triangles, and 77 draw calls with light around all frames |
| Glowing surfaces, halos, the ring of a gap pane | Yes |
| Large and small lights with their own limits | **Missing.** It has one place with all lights bright and one with all at 0.50 |
| Limits for halos: number, area, overlap, 12 m for frames | **Missing** |
| Baked coloured light on things nearby | **Missing.** The layout of the vertex colours is settled in `docs/assets.md` |
| Lights that change from room to room | **Missing.** They are colours of a material, so it needs no new shader |

Fine texture on lava and see-through jellyfish bells, as in the pictures that the owner saw, are not planned. Both are plain glowing shapes.

## Standing out

`openWorlds.standOut` in `style.json` holds the smallest OKLab distance from every larger area that can be behind a thing: both ground colours, the haze, both lights as large areas, and ground under a halo. `standOutSmall` holds it for small lights. Those may be nearer in colour, because they never cover more than a part of a gem or ball.

| Thing | At least | Smallest found | From small lights, at least | Smallest found |
| --- | --- | --- | --- | --- |
| Edges of glass | 0.4 | 0.463 (w04) | 0.17 | 0.202 (w09) |
| Amber gem | 0.15 | 0.318 (w02) | 0.125 | 0.126 (w15) |
| Jade gem | 0.15 | 0.181 (w20) | 0.125 | 0.127 (w02) |
| Star gem | 0.15 | 0.216 (w16) | 0.125 | 0.138 (w19) |
| Ball | 0.3 | 0.359 (w07) | 0.09 | 0.098 (w09) |
| Power-ups | 0.15 | 0.171 (w06), Rain | No limit | 0.058 (w01), Feather |

- The loader refuses a world, a room or a rule that breaks a limit. This compares the plain colours of the plan.
- **Limits for small lights** were set just below what the 24 worlds have. The main light of w02 is only 0.127 from jade, so just outside "near a gem's colour". It stays bright because jade was readable beside such spots in the engine's picture. If the finished kit shows otherwise, raise `nearGem`.
- **In pixels** the renderer's test measures it on the real picture at 7, 15 and 30 m: at least 0.14 for a gem or power-up, 0.22 for the ball and 0.25 for the edges of glass. It measures at 1080 pixels across, the size at which the app draws. In w02 the ball has at least 0.264 at the places measured, and flat glass 0.253 in all rooms for panes 6 m away or further. Nearer, where much of the edge is off the screen, a few places are under 0.25. They and all values are in `docs/architecture.md`.
- **Power-ups** can be as bright as a small light of the same colour: Feather in w01, w04, w06, w07, w18, w19 and w24, and Burst in w03. Only size and shape tell them apart there. Judge it when their models are made.
- **Amber on lava (w05):** in its full colour lava is only 0.124 from amber. As shown in play it is 0.327. So all lava stays at 0.50, also thin cracks.
- **Jade on green (w02, w20, w23):** it differs by brightness, and by its white rim.

## Endless worlds

After w24 a seed makes each world, and each room of Endless is one. `openWorlds.endless` in `style.json` holds the numbers and `endless_open` in `tools/assets/lib/looks.py` the steps. The game does the same in `lib/render/open_world/endless_world.dart`. If the two ever differ, `looks.py` is right. Colours are in OKLCH.

- **Same seed, same world:** the look depends only on the seed of the run and the number of the endless world, not on the world before it.
- **Place:** one kit gives the ground, what glows, the frame and the buttons. In half of the worlds the third landmark comes from a second kit. Props come from three kits. The kits come in a mixed order that uses all 24 before one returns.
- **Why it still looks like one place:** borrowed things take the colours of this world. Only the first kit's things glow. The borrowed landmark is a dark shape.
- **Light:** the hue moves on by 137.5 degrees each world, give or take 12. The second light has a hue 120 to 240 degrees away.
- **Ground and haze:** dark, with the hue of the light, one beside it, or the opposite one.
- **Limits:** the same as in the designed worlds. If a colour breaks one, the seed tries again, up to 40 times. After that the world takes the colours of its first kit.
- **Until its kits exist** a world is a walled well in the colours of `endless` in `style.json`, as `endless_world` makes them. It becomes open once all its kits are made.
- **White rim:** one gem gets it. In a walled well this is a gem under 0.15 from the walls as the game shows them, or else one near the main colour. In an open world it is the nearest one under `openWorlds.rimBelow` (0.2), as in the others.
- **Light in the room:** as in the six kinds of room, one after the other, with all three landmarks in each.
- **Name:** a word for the light and one for the kit, such as "Azure Dunes". The light is that of the open place and of the screens, also while the world is a walled well. The hues are split evenly into the 8 words of `openWorlds.endless.names`, from `endless.nameHueStart`, and the word for the kit is its `endlessName` in `openWorlds.worlds`. The game has the words in its translation file, and tests compare them with the style file and whole names with `looks.py`.

**Tested** with 10,000 seeds and 4 worlds each: no world broke a limit, 4 tries at most. The smallest distances from larger areas were 0.439 for glass, 0.150 for a gem (jade), 0.150 for a power-up and 0.334 for the ball. The lights of neighbours were at least 0.132 apart, and text had a contrast of at least 4.88. This tests colours, not how the places look together. `endless_world_test.dart` measures the same in the game, also for the walled wells. It takes 10,000 seeds with 4 worlds each in 10 s. In walled wells the lowest were 0.385 for glass, 0.140 for a gem (jade), 0.285 for the ball and 0.131 for a power-up. That one is Rain, which has a white rim in wells.

The shapes are the weak point: after 24 endless worlds each ground has been seen, and only colours, landmarks and props change.

## Glass and gems, same in every world

| Item | Colour | Shape |
| --- | --- | --- |
| Glass | #E6F7FF at 25% opacity, edges #FFFFFF | 0.05 m thick |
| Thick glass | #BFE0F2 at 40% opacity | 0.15 m thick |
| Frosted glass | #F2F8FB at 85% opacity | 0.05 m thick |
| Iris glass | #E6F7FF at 25% opacity | 0.05 m thick |
| Linked glass | #E6F7FF at 25% opacity | 0.05 m thick |
| Heart glass | #FFC2C3 at 40% opacity | 0.24 m thick, in 4 layers |
| Amber gem | #FFB000 | Square crystal with cropped corners |
| Jade gem | #00B37A | Eight-sided diamond |
| Star gem | #FF5FA2 | Five-pointed 3D star |
| Ball | #D9DDE2, metal | Sphere |
| Feather / Burst / Rain | #9AD8FF / #FF7043 / #8C7BFF | Feather / spiked ball / drop |

The edge of glass is a band of thick glass: a bright line where it meets the flat glass, a fainter one on its outer side, and a darker blue-green between them. More than about 10 m away the band is so thin that all of it is bright. Beyond 5 m a pane also gets clearer towards the middle, so that panes behind each other do not turn it milky. Near its rim it stays as strong as before.

Iris and linked glass look like plain glass: the blades and the glowing line tell them apart. Each pane of a linked group also has four marks at its rim, 0.37 m by about 1 m, where the lines meet it. They and the lines have the colour of the ring of a gap pane. They are four separate pieces and never a closed ring, so they do not look like that ring or like the lines of thick and Heart glass. Frosted glass has 85% in `style.json`, which the previews use, and the shader of the game raises that to 98%, because lines behind it could be read at 85%. The Heart pane is only in world 12, so it has the main light of that world. Its bevel is as wide as one of its layers, 0.06 m, so its edges and cracks are the boldest of all glass. Over both ground colours it is about 0.23 or more (OKLab) from the ball and every gem and power-up, more than the 0.15 they need. Over the glowing areas of world 12 it is less: calculated, down to 0.133 for Burst and 0.148 for the star gem over the main light at full strength. Room 6 halves that light, so measure it there in T029c.

Only the near side of glass is drawn, so each opacity is that of the whole pane seen straight on, and it rises at flat angles. It is not that of each of its two faces. A gem then stays easy to see behind three panes in a row, and a pane that fills the screen shows by its stripe without paling the world.

Where glass breaks, up to 24 thin sparks (white in the middle, #FFF0C8 towards the tips, 0.25 to 0.55 m long) burst from the hit and fade within 0.3 s. They are warmer than the white edges of glass, to tell them apart. Reduced motion leaves them out.

Gems glow softly from a small place inside, each facet has its own brightness, and a facet flashes when it mirrors one of three lamps around the play zone. Fog hides them later than other things. The ball mirrors the haze of its world, so its dark band stays dark.

A ball thrown during Rain is a dull pearl (#F2ECFF) without mirrored walls or a dark band, so it is unlike a paid ball in every world. It has no facets and no rim, so it does not look like a gem or a power-up.

An exploding ball shows a flat star with 12 points, white in the middle and #FF7043 at the tips, and soft light in the same colour. It grows to where the explosion breaks glass and fades within 0.3 s. Several at once share their light, so that they never light up a large part of the screen. Reduced motion leaves them out.

In a walled well Rain has a white rim, because its violet is close to some walls. In open worlds it has none.

In an open world the gem nearest to what can be behind it gets a white rim, if its OKLab distance is under 0.2. In the 24 worlds that is only ever jade. Which gem it is follows from the colours: `open_rim` in `looks.py`.

## Door, button and rods, same in every world

| Item | Colour | Shape |
| --- | --- | --- |
| Door | #717D8B, dull steel | Two halves of a round hatch with beams |
| Button of a door | Glass, with a sign in #F2F5F8 | Glass ball with two arrows and an open ring in it |
| Rods | #95A0AE, dull steel | Round bars with two grooves |

**In front of a door.** A door is a large area behind glass, balls, gems and power-ups. So its colour keeps the distances of `openWorlds.standOut` from all of them, and the loader checks it: glass 0.416 (at least 0.4), ball 0.312 (0.3), and jade 0.178 as the nearest gem or power-up (0.15). The rods are thin and may be lighter. The door itself can be near a large light: 0.052 from the ground under a halo in w07. There its rim, beams and grooves show it, not its colour.

## App icon

A metal ball breaking a pale glass disc, seen from above, on a dark blue shaft, with warm light behind the ball. No text. It must read clearly at 48 px.

## Walled well, until the open kits replace it

The game still draws the old closed well of world 1, in the colours below. `fog`, `worlds.*.main`, `dark`, `accent`, `wallShape`, `props`, `mood`, `family`, `gemsNeedingRim` and `screen`, and `worldsApart`, `standOut`, `screens`, `endless` and `gemRim` outside `openWorlds` belong to it. `lib/`, the asset scripts and their tests read them. Remove them in the task that draws the last open kit. `ornaments` stay.

| Key | Name | Main | Dark | Accent | Wall shape | Props | Mood |
| --- | --- | --- | --- | --- | --- | --- | --- |
| w01 | Dawn Well | #A9D3EE | #35566E | #FFD9A0 | Smooth rounded blocks | Small clouds, rings, pebbles | Calm morning |
| w02 | Moss Valley | #7FB069 | #23402B | #F2E8B6 | Uneven stone blocks | Leaves, vines, mushrooms | Quiet garden |
| w03 | Lantern Deep | #8A5A3C | #1F1626 | #FFB347 | Wooden beams | Lanterns, ropes, brackets | Warm dark |
| w04 | Tide Lights | #3FA7A3 | #0F3D4C | #F6F1D1 | Round pipes | Bubbles, valves, shells | Under water |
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

- Fog has the dark colour at 40% of its brightness. It starts beyond 30 m for glass, gems and balls, and walls turn towards it from the camera on.
- Close to the main colour means an OKLab distance under 0.15. Such a gem has a white rim, at most one in a world. A gem that is under 0.15 from the walls as the game shows them has the rim too: jade in w07 (`gemRim.also` in `style.json`).
- No more walls are made. The sketches in `tools/assets/lib/wall_sketches.py` and `preview_worlds.py` show the old plan only.

## Not allowed

Copied layouts, characters, logos or colour schemes from another game, and any image or model from the internet.
