# Style

This is the art director's file: how the open worlds of stage R look. The plan behind it is `docs/open-worlds.md`. The tables below are the block `daylight` in `tools/assets/style.json`. Edit both together. `tools/assets/lib/daylight.py` checks them, and a test compares them.

The game still shows the old look until T063 and T083 replace each world. That look is in `docs/style-old.md`.

## What the player sees

- A real open place with sky, horizon and weather, seen while flying forward. Never a tube or a shaft.
- The way goes down by 0 to 10 degrees. The land goes down with it, so it stays the same distance below, and its far end lies in the middle of the picture. Peaks and trees reach over the horizon.
- Simple solid shapes with clear outlines, few colours and rich material. No photo detail, faces, logos or writing.
- One sun, or one main light by night, always from the same side in a world. What it does not reach takes the colour of the shadow, never black or grey.
- Three layers of depth: near things at the sides, the land with its things, and far land in the haze.
- The middle is calm: haze lies there, and no landmark stands in it. An exception is the heart of w12, which is the aim of that world.
- Glass, gems and balls are the clearest things in every light.

What stays as it was: a free way of 3 m radius with round panes, and nothing nearer to its middle than 3.3 m except what holds a pane.

## The 24 places

| Key | Place | Hour | Weather | View | Slope |
| --- | --- | --- | --- | --- | --- |
| w01 | Snow village in a mountain valley | Clear morning | Clear. Glitter on the snow and smoke from chimneys | Down the valley, over the roofs | 5° |
| w02 | Forest of giant mushrooms | Deep night | Low mist between the stems, a few fireflies | Between the stems, under the caps | 3° |
| w03 | Village on stilts in a lake | Warm evening | Still air. Smoke rises straight up | Low over the water, between the houses | 1° |
| w04 | Sea cliffs | Early morning after a storm | Wind from the sea, spray over the rocks | Along the cliff, the sea on the left | 6° |
| w05 | Lava plain with volcanoes | Dark noon under ash clouds | Slow grey flakes | Over a lava river, past volcanoes | 7° |
| w06 | Field of rocks in space | Starlight, no day | No air and no weather | Between large rocks, towards a planet | 3° |
| w07 | Frozen lake with ice needles | White day | Blizzard that opens for 6 s in every 20 s | Low over the ice | 1° |
| w08 | Yard of great machines | Dusk | Slow banks of brown smoke, a few sparks | Between wheel towers | 5° |
| w09 | Mirror lake with stone gates | Still dawn | Thin bands of mist on the water | Low over the water, through gates | 0° |
| w10 | Narrow mountain pass | Stormy afternoon | Heavy rain and far lightning, one slow glow in 6 s | Through the pass, rock on both sides | 10° |
| w11 | Coral reef | Midday under water | Bubbles rise in strings | Along the reef wall | 4° |
| w12 | Crystal plain | Eclipse | No wind. The air stands still | Towards one giant crystal heart | 3° |
| w13 | Terraced baths | Blue hour | Steam that rises from the pools | Down over the terraces | 9° |
| w14 | Town of folded paper | Festival night | Paper snippets, and lanterns that rise slowly | Between folded towers, along the main street | 6° |
| w15 | Willow marsh | Grey forenoon | Light rain, rings on the water | Under hanging branches | 2° |
| w16 | City of cloth theatres | Sunset | A light breeze that only moves cloth | Between tents and banners | 5° |
| w17 | Flower meadow with hives | Golden afternoon | Slow bright grains | Low over the flowers | 3° |
| w18 | Canyon with old bones | Hot noon | No wind. Only the far air shimmers | Through the canyon | 8° |
| w19 | High dunes | Late afternoon | Sand that blows over the crests | Along a crest | 6° |
| w20 | Snow hills with a frozen river | Night with northern lights | A few slow flakes | Over a frozen river | 4° |
| w21 | City of aerials | Rainy dusk | Steady rain with lit drops | Between the towers, high above streets | 9° |
| w22 | Flower gardens | Spring morning | Petals that sail by | Over hedges and ponds | 5° |
| w23 | Town of books | Midnight | Thick fog that lies in the alley | Through an alley of shelves | 2° |
| w24 | Palace in the clouds | Sunrise | Slow clouds below and between the towers | Around the towers | 7° |

- Neighbours differ in kind of place, hour, kind of weather and kind of view. The loader checks it.
- Three places changed from the first proposal, because neighbours were alike. w08 has banks of smoke, as smog looked like the mist of w09. w14 is seen between towers, as w13 is already seen from above. w21 is at dusk, as w20 is at night.
- **Snow and ice:** w01 is warm sun on snow with houses. w07 is white and grey without shadows or houses. w20 is blue night with bare birches under green light.

### Names that no longer fit

A proposal. The names in the app stay until the owner decides.

| Key | Now | Proposal |
| --- | --- | --- |
| w01 | Dawn Well | Pine Village |
| w03 | Lantern Deep | Lantern Lake |
| w04 | Tide Lights | Gull Cliffs |
| w05 | Ember Core | Ember Fields |
| w06 | Star Floor | Star Rocks |
| w07 | Frost Vault | Needle Ice |
| w08 | Clockwork Drop | Clockwork Yard |
| w09 | Mirror Hall | Mirror Gates |
| w10 | Storm Throat | Thunder Pass |
| w11 | Coral Night | Coral Wall |
| w13 | Tile Bath | Blue Terraces |
| w14 | Paper Fold | Paper Town |
| w15 | Willow Weave | Willow Marsh |
| w16 | Velvet Drop | Velvet Fair |
| w17 | Honey Hollow | Honey Meadow |
| w18 | Fossil Bed | Fossil Canyon |
| w21 | Signal Tower | Signal City |

Moss Valley, Glass Heart, Dune Drift, Northern Veil, Lilac Arbour, Quiet Library and Sun Crown can stay.

### Sky, sun and haze

| Key | Look | Sky: top, middle, horizon | Sun | Where it stands | Its colour | Strength | Haze | From, to | Shadow |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| w01 | day | #2F78C8, #69A8E3, #CFE4F4 | Morning sun | 130° left, 27° high | #FFE9C4 | 95% | #BCD6EE | 30 m, 520 m | #7D9CD3 |
| w02 | night | #03141C, #06262D, #0D3A3E | Moon through the caps | 35° right, 48° high | #9FE8E0 | 55% | #0B3236 | 10 m, 150 m | #4A6E8C |
| w03 | day | #5E6FA6, #B79DAE, #F5D9CC | Evening sun | 30° left, 8° high | #FFC27A | 90% | #E4CDC8 | 25 m, 380 m | #6D5F9A |
| w04 | day | #5680AE, #9DBBD0, #E6E3D6 | Low sun over the sea | 55° left, 14° high | #FFE3B8 | 90% | #CDD9DC | 20 m, 420 m | #6F86AD |
| w05 | day | #2B2327, #4C3634, #7A4A3A | Sun behind ash | 60° right, 40° high | #E8A078 | 60% | #5A3E39 | 15 m, 300 m | #5B4E66 |
| w06 | night | #070616, #100C2A, #1E1745 | Far white sun | 75° right, 30° high | #F2F0FF | 100% | #17123A | 60 m, 600 m | #2C2A5E |
| w07 | day | #8CA6C0, #B0C4D1, #D2DEE5 | Pale sun disc | 40° right, 22° high | #F4F6F2 | 45% | #C6D5DE | 12 m, 170 m | #7E9DBE |
| w08 | day | #3C3546, #6C4F52, #B27A5C | Red sun in smoke | 48° right, 10° high | #FF9E63 | 70% | #8C6656 | 15 m, 260 m | #5A5070 |
| w09 | day | #7E93C4, #C6B4CF, #F5DCD3 | Rising sun | 24° right, 5° high | #FFD9C2 | 80% | #E6D3D8 | 20 m, 320 m | #7F85B4 |
| w10 | day | #2C3642, #4B5967, #9095A4 | Gap in the clouds | 20° left, 35° high | #D9E2D0 | 50% | #6E7887 | 12 m, 220 m | #4B5B7C |
| w11 | day | #62B2E0, #22709F, #124F7E | Sun through the surface | 15° left, 72° high | #D4F7F2 | 75% | #17598A | 8 m, 130 m | #34608F |
| w12 | night | #120A1C, #2B1230, #6A2C44 | Ring of the covered sun | ahead, 24° high | #FFE0C8 | 50% | #4A2038 | 20 m, 340 m | #3E2F5E |
| w13 | night | #152A5E, #33508F, #8C86B0 | Afterglow | 15° right, 2° high | #FFB99A | 35% | #4F649A | 15 m, 280 m | #3F4E8C |
| w14 | night | #16123A, #2A1F58, #5A3566 | Glow of the lanterns | 60° left, 25° high | #FFB070 | 60% | #3A2654 | 15 m, 260 m | #3A3474 |
| w15 | day | #98A6B4, #B4BEC4, #D2D8D8 | Light behind cloud | 10° right, 50° high | #EEF1E6 | 35% | #C2CBD0 | 15 m, 210 m | #7288A0 |
| w16 | day | #5A4C8C, #A5779F, #F0CCC4 | Setting sun | 27° right, 6° high | #FFB27A | 85% | #D0B2BA | 20 m, 330 m | #6A4A86 |
| w17 | day | #5E97C8, #A5C6D8, #F0E8CC | Afternoon sun | 70° left, 30° high | #FFE2A0 | 90% | #E4E2D6 | 20 m, 360 m | #7A83A0 |
| w18 | day | #2E7FC0, #7DB3D9, #E4DCCB | High sun | 150° right, 68° high | #FFF4DC | 100% | #DDD3CC | 30 m, 420 m | #8A6E8E |
| w19 | day | #A98F86, #CFB9AA, #E8D6C4 | Veiled sun | 65° right, 20° high | #FFDFB0 | 65% | #DECBB8 | 10 m, 190 m | #8C6C84 |
| w20 | night | #081430, #123050, #2C5A78 | Northern lights | 10° left, 55° high | #9FF0C8 | 50% | #1D4260 | 30 m, 380 m | #3C4E86 |
| w21 | day | #232A40, #3F4560, #7D6A78 | Last light in the west | 40° left, 3° high | #F0A48C | 40% | #565670 | 15 m, 280 m | #454C78 |
| w22 | day | #6FA3DC, #A9C8EA, #ECEAF2 | Mild sun | 130° left, 38° high | #FFF1D6 | 85% | #D9E0EE | 25 m, 380 m | #7C8CC0 |
| w23 | night | #0B1418, #172427, #2F3D3C | Row of street lamps | 20° right, 40° high | #E8D9A8 | 50% | #2B3938 | 8 m, 120 m | #39466A |
| w24 | day | #4A6FB4, #A9A5D0, #F7D3C4 | Rising sun | 26° left, 5° high | #FFD9A8 | 85% | #EBCBCB | 30 m, 460 m | #7A76B8 |

- **Look** says which things of play a world uses: `day` or `night`. See "Things of play".
- **Sky:** the middle colour is at 15 degrees over the horizon and the top colour from 45 degrees on. At the horizon itself lies the haze.
- **Where the sun stands:** degrees from straight ahead, and over the horizon. It is at least 15 degrees from the middle of the picture, so it never shines behind the far gems. The covered sun of w12 is dark and may stand nearer.
- **Strength:** how much brighter land in the sun is than land in the shadow.
- **Haze** begins at the first distance and is full at the second. It gets thinner upwards: full at the height of the player, 30% of it from 17 degrees up. So valleys are soft and peaks are clear.

### Land

| Key | Colours in full sun | Below the way | Far land |
| --- | --- | --- | --- |
| w01 | Snow #F6F8FC, Firs #274351, Rock #77879F, Wood #8C4F2B | 7 m | High white peaks with blue sides, and dark fir woods at their feet |
| w02 | Moss #14403A, Stems #3C5560, Caps #4A2F52, Stream #0B2A38 | 6 m | Rows of stems that get paler, with glowing gills far away |
| w03 | Water #7C6F92, Boardwalks #694233, Roofs #4A3440, Reeds #5D5544 | 5 m | A flat far shore with low blue hills |
| w04 | Sea #2F5A7C, Cliff #CEC9BE, Grass #8A8250, Foam #F1F6F6 | 18 m | One headland behind the other, each paler |
| w05 | Ash ground #3A3032, Lava #B5391B, Black rock #1E191C, Dust slope #5C4A48 | 12 m | Three volcanoes with a red edge and a flat cloud above |
| w06 | Rock #5B5672, Dark rock #2F2B45, Planet #6A4E9C, Ring #A68FC4 (at most 15% lighter) | 14 m | The curved edge of a planet with a ring, as a horizon |
| w07 | Ice #B4D3E2, Snow drift #EDF3F7, Needles #6591B8, Deep ice #2C5078 | 5 m | Grey needles that show only when the storm opens |
| w08 | Iron #54474A, Brass #8A6236, Yard #3B3236, Brick #6E4238 | 10 m | Chimneys in a row and the arms of cranes |
| w09 | Water #A9A6C6, Stone gates #6E6B84, Wet rock #454862, Moss #63655A | 4 m | A pale mountain that stands twice, in the air and in the water |
| w10 | Wet rock #4D535E, Scree #767C82, Dark cliff #2B3039, Pass road #8A8378 | 16 m | A bright slit of sky between two black walls |
| w11 | Sand #608DA9, Purple coral #6B4B88, Red coral #94405A, Reef rock #28506B | 9 m | The reef wall that sinks into deep blue |
| w12 | Crystal ground #3B2440, Light crystal #7C5674, Dark crystal #24142E, Heart #A14A5C (at most 30% lighter) | 8 m | The heart, as tall as a hill, with ribs around it |
| w13 | Tiles #4E5F92, Pools #2E63A6, Walls #7A6C86, Gardens #223C4C | 9 m | A dark bay with a few lights below |
| w14 | Paper roofs #4B3F7C, Paper walls #7A5A78, Street #2B2450, Paper river #36548A | 11 m | Roof after roof, with small lit windows |
| w15 | Black water #4A5D62, Reed #A09868, Willow leaves #838042, Bark #4B4238 | 5 m | Grey rows of willows on a flat line of water |
| w16 | Square #A58474, Red cloth #8E2A36, Violet cloth #553568, Cream cloth #E8D9C4 | 9 m | Points of tents against the light |
| w17 | Grass #A3A052 (at most 15% lighter), White flowers #F1ECE0, Violet flowers #7A6AA8, Straw #D6C096 | 4 m | Round hills with single trees |
| w18 | Red rock #B0634A, Pale rock #DEBFA6, Sand floor #D6BC9C, Bone #EFE6D3 | 14 m | Flat-topped rocks one behind the other |
| w19 | Sunny sand #E3C6A2, Shaded sand #A67862, Rock #75534B, Cloth #4B5F86 | 7 m | Crest behind crest, lost in the sand |
| w20 | Snow #6C8AB2 (at most 30% lighter), Frozen river #35608A, Bare birches #40485E, Dark hill #23365A | 10 m | Round hills under wide green and pink veils |
| w21 | Roofs #3A3F50, Steel #5E6476, Streets #262A38, Lit fronts #6E5C58 | 24 m | Masts with red lamps, small and many |
| w22 | Lawn #AEBB6E, Hedges #586A3C, Lilac #B49AD6, Gravel #E3DACB | 8 m | Rows of blossoming trees and a white garden house |
| w23 | Paving #3D3A3A, Shelves #4A3026, Book spines #5B2E34, Pages #8E8574 (at most 5% lighter) | 7 m | Lamps in a row that get weaker in the fog |
| w24 | Clouds #F3E4E4, White stone #DCD6E2, Gold roofs #A07C48 (at most 25% lighter), Shaded cloud #A99CC6 | 16 m | A sea of clouds with single towers |

- These are the colours in full sun. In the shadow a colour is multiplied by the shadow of its world.
- **Tones:** a model may make each colour up to 40% lighter or 40% darker, so that faces differ. Where the table names less, lighter tones would hide a gem or a power-up. The loader checks all tones, in steps of 5%.
- Small things, such as shutters and flags, may have colours of their own if they are under 1 m wide.

### Weather in numbers

| Key | Kind | Pieces | Speed | Direction | Size | Opacity | Colour |
| --- | --- | --- | --- | --- | --- | --- | --- |
| w01 | none |  |  |  |  |  |  |
| w02 | mist | 24 | 0.3 m/s | 80° | 3.0 m | 10% | #2E6E6B |
| w03 | none |  |  |  |  |  |  |
| w04 | spray | 70 | 9.0 m/s | 62° | 0.05 m | 35% | #F3FAFC |
| w05 | ash | 90 | 1.4 m/s | 20° | 0.05 m | 55% | #8B7F7C |
| w06 | none |  |  |  |  |  |  |
| w07 | snow | 160 | 8.0 m/s | 68° | 0.05 m | 60% | #FFFFFF |
| w08 | clouds | 20 | 0.8 m/s | 75° | 5.0 m | 12% | #7D6A60 |
| w09 | mist | 16 | 0.15 m/s | 90° | 6.0 m | 12% | #F3E6EA |
| w10 | lightning | 140 | 14.0 m/s | 18° | 0.03 m | 35% | #B9C7D6 |
| w11 | bubbles | 60 | 0.9 m/s | 180° | 0.1 m | 40% | #D7F6FF |
| w12 | none |  |  |  |  |  |  |
| w13 | mist | 26 | 0.5 m/s | 170° | 3.5 m | 12% | #A9BCDD |
| w14 | petals | 50 | 0.7 m/s | 35° | 0.1 m | 80% | #E9C7C0 |
| w15 | rain | 90 | 9.0 m/s | 8° | 0.02 m | 30% | #E3ECEC |
| w16 | none |  |  |  |  |  |  |
| w17 | pollen | 80 | 0.4 m/s | 60° | 0.04 m | 70% | #FFF6D8 |
| w18 | none |  |  |  |  |  |  |
| w19 | sand | 150 | 10.0 m/s | 80° | 0.03 m | 45% | #E9CDAA |
| w20 | snow | 60 | 0.8 m/s | 15° | 0.05 m | 80% | #DDE9F6 |
| w21 | rain | 130 | 13.0 m/s | 12° | 0.03 m | 35% | #C3CCE0 |
| w22 | petals | 45 | 0.9 m/s | 50° | 0.09 m | 85% | #FBE9F0 |
| w23 | mist | 22 | 0.2 m/s | 90° | 4.0 m | 12% | #6E7F78 |
| w24 | clouds | 24 | 1.2 m/s | 85° | 8.0 m | 14% | #FFE9DC |

- **Pieces** are those in view at high quality, at most 160. Medium shows 60% and low 25%.
- **Direction:** degrees from straight down, right is positive. 180 is up.
- Weather is only a picture. Nothing of it comes nearer to the way than 3.3 m or to the camera than 2.5 m, so it is never in front of a gem close by. A piece over 1 m wide hides at most 14%.
- The snow of w07 opens for 6 s in every 20 s. It never closes completely.
- Lightning in w10 is a slow glow in a cloud: it takes at least 1 s to rise and fall. Reduced motion stops it.
- Wind zones of the rules keep their own lines of dust inside the free way. Weather never goes there, so the two are told apart.

### What stands there

| Key | Landmarks | Props | What holds the panes |
| --- | --- | --- | --- |
| w01 | Wooden house with a deep snow roof, Tall fir group, Bell tower with an onion roof | Woodpile, Sledge, Snowy fence, Lamp post, unlit, Snowman without a face | Two masts with four ropes; One mast with a long arm; A rope between two firs |
| w02 | Giant mushroom, Fallen trunk, Fern crown | Small mushrooms, Curled fern, Moss stone, Seed pod | Vines between two stems; A shelf of the tree fungus below; Roots that hang from a cap |
| w03 | Stilt house, Rope bridge, Lamp mast | Oil lamp, Coil of rope, Barrel, Small boat | Two boat masts with ropes; Ropes from a balcony and a pole; Net poles in the water |
| w04 | Leaning sea stack, Rock gate, Lighthouse, unlit | Net, Buoy, Driftwood, Wreck rib | Poles in the cliff and ropes; A ship's mast between rocks; Chains from a rock arch |
| w05 | Black spire, Small volcano, Bridge of cooled lava | Steam vent, Basalt columns, Black glass boulder | Chains between two spires; An iron post with an arm; Basalt columns at both sides |
| w06 | Large cracked rock, Broken moon, Crystal rock | Star rock, Small moon, Satellite with sails | Two small satellites with cables; A claw of a drifting arm; Cables between two rocks |
| w07 | Ice needle group, Ice arch, Frozen wave | Icicle, Snow heap, Frozen bubble, Ice block | Frozen between two needles; Ropes on ice axes; A wind-bent pole with a cable |
| w08 | Wheel tower, Pendulum mast, Coiled spring tower | Small wheel, Pressure clock, Oil can, Pipe bend | Three claws of a crane; Two hooks on chains; A clamp between two pistons |
| w09 | Tall stone gate, Standing slab, Gate broken at the top | Step stone, Stone lantern, unlit, Reed clump | Silver cords between two slabs; A stone beam with two cords; Two thin steel poles in the water |
| w10 | Overhanging rock, Bent mast, Broken bridge | Torn flag, Weather cock, Cairn, Rope rail | Cables between iron hooks in the rock; A bent mast with two cables; Two planks of a broken bridge |
| w11 | Coral tower, Rock with tubes, Arch of coral | Coral fan, Sea star, Tube sponge, Fish shoal | Weed ropes with floats and weights; Two coral branches; An old anchor chain |
| w12 | Curved crystal rib, Crystal flower, Half-open shell of ribs | Crystal petal, Splinter group, Small rib | Grown into two ribs; Three splinters from below; Threads between crystal flowers |
| w13 | Dome on columns, Water stair, Tall jug | Jug, Basin, Lily flower, Stack of tiles | Two slim columns with cords; A curtain rail between walls; Copper pipes from below |
| w14 | Folded tower, Great lantern with a dark lid, Paper crane | Paper boat, Folded fan, Paper bird, Small lantern | Strings between two roofs; A bamboo pole with an arm; Three kite strings |
| w15 | Hanging willow, Basket tower, Reed bundles | Basket, Reed boat, Spindle, Water lily leaf | Braided cords from a branch; Two woven poles; A bent twig from one side |
| w16 | Great tent, Tower of curtains, Stage with a cloth sky | Cushion, Tassel, Drum, Candlestick, unlit | Tasselled cords between tent poles; A banner pole with an arm; A curtain rail on two posts |
| w17 | Hive tower, Leaning honey spoon, Giant closed flower | Honey pot, Straw hive, Beekeeper's cart, Large daisy | Two giant stalks with threads; A bent grass blade from below; A honey spoon and a cord |
| w18 | Arch of ribs, Giant coil in the rock, Leaning bone slab | Coil, Stone egg, Old bone, Dry bush | Cords between two ribs; Pegs in both canyon walls; A tall bone with a hook |
| w19 | Rock arch, Tall cactus, Sundial | Clay jar, Tent flag, Flat stone, Half-buried wheel | Two leaning poles in the sand; A tent mast with ropes; A rock arch and cords |
| w20 | Bare birch group, Bell frame, Standing stone | Hand bell, Fir branch, Snow lamp, unlit, Sled runner | Two birch poles with bent ends; Reindeer straps on a frame; A bell frame with two cords |
| w21 | Lattice mast, Dish aerial, Glass valve tower | Small dish, Horn speaker, Fuse box, Insulator | Wires with insulators between masts; An arm of a lattice mast; Two roof aerials |
| w22 | Arbour, Tall bellflower, Fountain bowl | Flower pot, Bird house, Watering can, Hedge ball | White garden posts with cords; A rose arch cut in two halves; A branch in blossom |
| w23 | Tower of books, Reading lamp, Shelf with a ladder | Pile of books, Ink pot, Hourglass, Rolled map | Silk ribbons between two shelves; A ladder with an arm; Two lamp posts with cords |
| w24 | Sun gate, Crown tower, Hanging garden | Star globe, Spyglass, Small crown, Flag | Golden chains between two towers; A flag pole with an arm; Two garden pillars |

- **What holds a pane** differs from pane to pane: use the three kinds in turn, never the same twice in a row. It touches the pane at 2 to 4 places. It is never a round frame, and never goes around the pane. So panes in a row do not look like a tube.
- Panes further than 34 m away fade into the haze and are nearly gone at 62 m.
- No landmark is made for one pane only. It stands on the land, or floats in w06, and passes at the side.

## Things of play

Colours of gems, power-ups and glass types and all shapes are those of `docs/style-old.md`. By day three things are added. They are the same in all worlds.

**The problem:** white edges cannot be seen on snow, and a dark line cannot be seen before firs. So glass and balls always show **two tones side by side**, a bright one and a dark one. Whatever is behind them, one of the two is clear.

| Thing | How it looks |
| --- | --- |
| Rim of a pane | A dark line #021824, 0.07 m wide, at the outside and a white line #FFFFFF, 0.06 m wide, inside it. Up to 40 m away both get wider by up to 55%, so that each keeps about 2 pixels |
| Flat glass | #8CCBE6 at 22% opacity, stronger and bluer towards the rim, with two soft stripes of light. Thick glass #5FA9CC at 40%, frosted glass #D3E4EC at 90% |
| Edges of a hole and of shards | White, as before |
| Ball | Polished steel: #F4F8FC above, a sharp line, #1B2733 below and at its edge. 45% of the disc is dark |
| Free ball, during Rain | A dull pearl, #F2ECFF, with a thick violet ring, #35208A, over 50% of the disc. No line across it, so it is unlike a paid ball |
| Gems and power-ups | By day all have a thin dark rim, #06101A, 0.04 m wide. By night it is white, and only gems that come nearer than 0.15 to something behind them have it, and all power-ups |

In night worlds the same lines and balls are used, so there is only one kind of each.

## Contrast limits

Distances in OKLab. Black to white is 1. The loader compares each thing with the sky at 5 heights, with the haze, and with each colour of land in all its tones, in the sun, in the shadow, and under 0%, 25%, 50% and 75% haze. So it covers far things in front of the horizon as well as near ones over land.

| Thing | At least | Smallest found |
| --- | --- | --- |
| Glass | 0.4 | 0.402 (w15, black water 40% darker, 50% haze) |
| Ball | 0.3 | 0.356 (w09, stone gates 10% darker in shadow, 50% haze) |
| Free ball | 0.3 | 0.311 (w22, lilac 25% lighter in shadow, 25% haze) |
| Amber | 0.1, and a rim wherever it is under 0.15 | 0.101 (w15, reed 30% lighter) |
| Jade | 0.1, and a rim wherever it is under 0.15 | 0.102 (w22, hedges 40% lighter) |
| Star | 0.1, and a rim wherever it is under 0.15 | 0.102 (w11, red coral 40% lighter) |
| Feather | 0.25 | 0.253 (w06, ring 15% lighter) |
| Burst | 0.25 | 0.253 (w06, ring 15% lighter) |
| Rain | 0.25 | 0.253 (w06, ring 15% lighter) |

- **The rule for gems:** the body is at least 0.1 from everything behind it. Wherever it is under 0.15, the gem has a rim that is at least 0.35 away from what is behind it. The old look asked 0.15 of every body; 17 of the 24 worlds could not keep that in all their tones without grey grass, sand and gold.
- For glass, balls and power-ups the clearer of the two tones counts.
- A paid and a free ball differ by at least 0.15 in their dark tones.
- **In a finished picture** the same limits count, with the same rule for gems. Only the rim of a pane has a lower one, 0.25, because its lines are thin and the screen softens them. It counts for panes up to 34 m away.
- If a world fails, change its colours in `style.json`, not one model.

## Concept picture of w01

`tools/assets/preview_valley.py` draws it twice, so that nobody expects too much too soon. `preview_places.py` draws the sheet with all 24 places.

| In the picture | After T063 (`--look plain`) | With the effects (`--look effects`) |
| --- | --- | --- |
| Sky | Three colours | T074: thin clouds, more light on the side of the sun |
| Light | One light that wraps around, no shadow | T075: soft shadows of houses, trees, masts and panes on the land |
| Corners, eaves, under trees | Baked shade in the vertex colours | T073: the same, stronger and finer |
| Snow | One smooth colour | T070 drifts, T071 dents and tracks of a sledge, T077 light in its edges, small sparkles |
| Wood, rock, firs | One colour for each face | T070 and T071: grain, lumps, needles |
| Ice and windows | A weak shine | T072 shine, T076 mirrored shapes in the pond |
| Smoke | None | T078 |
| Colours | As they are | T081: a gentle curve, warm light and cool shade |

- T079 and T080 are not in the picture: a clear morning has no light beams, and streaks belong to faster worlds.
- **Not exact:** Blender works out the shadows and the mirrored pond for each pixel. The engine will use baked shadows and only a few mirrored shapes, so both will be softer and simpler. The noise of Blender is not that of the later shader.
- The land has about 52,000 triangles. That is nearly the whole limit of 60,000, so T062 must need fewer: see the budget of T061. Draw calls were not counted.
- The shapes in `tools/assets/lib/valley.py` are stand-ins. T062 makes the models.

### Measured in the picture

`preview_valley.py --measure` measures it, and stops with an error if a limit is broken. Gems, balls and power-ups were put at 9 places each, 7, 15 and 30 m away. Each number is the lowest of all places and distances.

| Thing | At least | Plain, first | Plain, second | Effects, first | Effects, second |
| --- | --- | --- | --- | --- | --- |
| Glass, rim | 0.25 | 0.314 | 0.397 | 0.344 | 0.401 |
| Broken glass, rim | 0.25 |  | 0.404 |  | 0.407 |
| Ball | 0.3 | 0.327 | 0.339 | 0.349 | 0.346 |
| Free ball | 0.3 | 0.328 | 0.335 | 0.350 | 0.336 |
| Amber, body | 0.1 | 0.170 | 0.191 | 0.188 | 0.200 |
| Amber, rim | 0.35 | 0.459 | 0.409 | 0.448 | 0.421 |
| Jade, body | 0.1 | 0.166 | 0.141 | 0.166 | 0.158 |
| Jade, rim | 0.35 | 0.372 | 0.354 | 0.484 | 0.333 |
| Star, body | 0.1 | 0.197 | 0.193 | 0.229 | 0.224 |
| Star, rim | 0.35 | 0.314 | 0.344 | 0.362 | 0.347 |
| Feather | 0.25 | 0.392 | 0.371 | 0.410 | 0.385 |
| Burst | 0.25 | 0.311 | 0.307 | 0.361 | 0.321 |
| Rain | 0.25 | 0.317 | 0.299 | 0.340 | 0.311 |

- **Glass:** the clearer line of the rim, at 720 places around each pane. It is measured without what flies in front of it. "Broken" is the pane of the second moment, with its hole. Its white edges may hide at most 10% of a rim behind it. They hide 6% here.
- **Balls and power-ups:** the clearest third of their pixels, because one clear tone is enough.
- **Gems:** the body is the middle value of its pixels inside the rim, and the rim is the clearest tenth of all pixels. A rim under 0.35 is allowed here where the body is at least 0.15.
- The other 23 worlds are only checked by their colours until they are built.

## Endless

The seed picks the land of one place and the sky, light, haze, shadow, look and weather of another. Slope, view and what stands there come with the land. The land takes no new colours. A mix must pass "Contrast limits": 440 of the 552 mixes of two different worlds do. The seed goes on to the next one if a mix fails. Two rooms in a row share neither. How the numbers follow from the seed is settled when the kits exist. Until then Endless works as in `docs/style-old.md`.

## Rules for the modeller

- Everything is seen from the side and from above at a flat angle, while it passes. Leave out the backs and undersides that never show.
- A landmark must be known by its outline in front of the sky. Things near the way are at least 3.3 m from its middle.
- Colours come from the four of the land, in the tones that "Land" allows, and the small colours named above.
- Snow lies on everything flat in w01 and w20, as thick soft shapes with round edges.
- Vertex colours: red is the baked shade, as before. See `docs/assets.md`.
- Nothing may look like a thing of play: no closed bright ring between 1 and 3 m wide, no single bright crystal between 0.6 and 1.2 m wide, no steel ball.
