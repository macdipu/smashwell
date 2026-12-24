# Style

This is the art director's file. Every asset script reads its colours and shapes from `tools/assets/style.json`, which is made from the tables below.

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

| Key | Main | Dark | Accent | Wall shape | Props | Mood |
| --- | --- | --- | --- | --- | --- | --- |
| w01 | #A9D3EE | #35566E | #FFD9A0 | Smooth rounded blocks | Small clouds, rings, pebbles | Calm morning |
| w02 | #7FB069 | #23402B | #F2E8B6 | Uneven stone blocks | Leaves, vines, mushrooms | Quiet garden |
| w03 | #8A5A3C | #1F1626 | #FFB347 | Wooden beams | Lanterns, ropes, brackets | Warm dark |
| w04 | #3FA7A3 | #0F3D4C | #F6F1D1 | Round pipes | Bubbles, valves, shells | Under water |
| w05 | #C8402F | #1C0F12 | #FFC14D | Cracked rock | Coals, chains, vents | Heat |
| w06 | #7C5CD6 | #170F35 | #F7E27C | Thin floating frames | Stars, rings, crystals | Open space |
| w07 | #DCEFF8 | #46718A | #7FE3FF | Sharp ice blocks | Icicles, snowflakes, frozen bubbles | Cold and still |
| w08 | #B98B4B | #33251A | #E8E3D5 | Metal plates with rivets | Gears, pendulums, springs | Busy machine |
| w09 | #C3CAD3 | #2D3340 | #E68AB8 | Tall flat mirrors | Frames, spheres, prisms | Strange and clean |
| w10 | #5D6B7A | #14181F | #F4F06B | Twisted panels | Clouds, bolts, torn flags | Danger |
| w11 | #F07C9B | #16204A | #66F2D5 | Branching coral | Coral fans, sea stars, glowing dots | Night glow |
| w12 | #F1D9A0 | #6B4A1E | #FFFFFF | Ribs around a core | Rings, sparks, petals | Grand finish |

Endless rooms reuse a random world's look.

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

Gems glow softly from a small place inside, each facet has its own brightness, and a facet flashes when it mirrors one of three lamps around the well. Fog hides them later than other things. The ball mirrors the main colour of its world. If a gem is close to the world's main colour, give it a white rim. Close means an OKLab distance under 0.15. That is jade in w02 and w04, star in w11 and amber in w12. The loader recalculates this list and fails if `style.json` differs.

## App icon

A metal ball breaking a pale glass disc, seen from above, on a dark blue shaft, with warm light behind the ball. No text. It must read clearly at 48 px.

## Not allowed

Copied layouts, characters, logos or colour schemes from another game, and any image or model from the internet.
