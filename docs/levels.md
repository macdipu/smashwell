# Levels

A room is 30 seconds long at normal speed, so speed = room depth / 30. Each world has 4 rooms.

## Worlds

| Key | World | New element | Room depth (m) | Speed (m/s) | Starts at (m) |
| --- | --- | --- | --- | --- | --- |
| w01 | Dawn Well | Flat panes, amber gems | 120 | 4.0 | 0 |
| w02 | Moss Shaft | Gap panes, jade gems, Feather | 138 | 4.6 | 480 |
| w03 | Lantern Deep | Rotating panes, Burst | 156 | 5.2 | 1,032 |
| w04 | Tide Pipe | Sliding doors with a button | 174 | 5.8 | 1,656 |
| w05 | Ember Core | Thick glass, star gems, Rain | 192 | 6.4 | 2,352 |
| w06 | Star Floor | Hanging rods, first full mix | 210 | 7.0 | 3,120 |
| w07 | Frost Vault | Frosted panes | 222 | 7.4 | 3,960 |
| w08 | Clockwork Drop | Iris panes | 234 | 7.8 | 4,848 |
| w09 | Mirror Hall | Gems that circle the shaft | 246 | 8.2 | 5,784 |
| w10 | Storm Throat | Wind zones | 258 | 8.6 | 6,768 |
| w11 | Coral Night | Linked panes | 270 | 9.0 | 7,800 |
| w12 | Glass Heart | Everything, then the Heart pane | 282 | 9.4 | 8,880 |
| w00 | Endless | Random world look per room | 288 and up | 9.6, +0.2 per room, max 12 | 10,008 |

Worlds 13 to 24 come before Endless, in this order. They bring no new obstacle. T029e adds their numbers.

| Key | World |
| --- | --- |
| w13 | Tile Bath |
| w14 | Paper Fold |
| w15 | Willow Weave |
| w16 | Velvet Drop |
| w17 | Honey Hollow |
| w18 | Fossil Bed |
| w19 | Dune Drift |
| w20 | Northern Veil |
| w21 | Signal Tower |
| w22 | Lilac Arbour |
| w23 | Quiet Library |
| w24 | Sun Crown |

## The four rooms

| Room | Purpose | Content |
| --- | --- | --- |
| 1. Meet | Learn the new element | It appears alone first, then 3 or 4 more times |
| 2. Practise | Mix it in | New element plus those of the last two worlds |
| 3. Calm | Rest and refill | Half the panes, 25% more gem value |
| 4. Test | Prove the skill | The densest room, with a star gem near the end from world 5 |

## Obstacles

| Type key | First world | Behaviour | How to pass |
| --- | --- | --- | --- |
| `flatPane` | 1 | Covers the whole shaft | Break the centre |
| `gapPane` | 2 | Opening off centre | Break the part in the camera's path |
| `rotatingPane` | 3 | Gap pane turning once every 4 beats | Break it, or fall through when the gap lines up |
| `door` | 4 | Solid metal, opened by a glass button above it | Hit the button at least 1 s before arrival |
| `thickPane` | 5 | First hit cracks, second breaks | Hit it twice |
| `rods` | 6 | Swing when hit and can still block | Break or knock aside |
| `frostedPane` | 7 | Hides the next obstacle, at least 1.5 s further down | Break it early |
| `irisPane` | 8 | Open 2 beats, closed 2 beats | Fall through while open, or break it |
| `windZone` | 10 | Pushes balls sideways, dust shows direction | Aim against the wind |
| `linkedPanes` | 11 | 2 to 4 panes joined by a glowing line | Break one, all shatter |
| `heartPane` | 12 | Four layers, once only, at the end of room 4 | Hit it four times |

## Ball budget per normal room

Assumes one throw per gem and pane, two per thick pane, 70% of gems hit and no crashes.

| World | Panes (thick) | Amber | Jade | Star | Throws | Back at 70% | Net |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 8 (0) | 10 | 0 | 0 | 18 | 21 | +3 |
| 2 | 10 (0) | 6 | 2 | 0 | 18 | 21 | +3 |
| 3 | 12 (0) | 6 | 3 | 0 | 21 | 25 | +4 |
| 4 | 13 (0) | 5 | 4 | 0 | 22 | 27 | +5 |
| 5 | 14 (3) | 4 | 4 | 1 | 26 | 34 | +8 |
| 6 | 16 (4) | 4 | 4 | 1 | 29 | 34 | +5 |
| 7 | 17 (4) | 4 | 5 | 1 | 31 | 38 | +7 |
| 8 | 17 (5) | 4 | 5 | 1 | 32 | 38 | +6 |
| 9 | 18 (5) | 4 | 5 | 1 | 33 | 38 | +5 |
| 10 | 18 (6) | 3 | 4 | 2 | 33 | 40 | +7 |
| 11 | 19 (6) | 3 | 4 | 2 | 34 | 40 | +6 |
| 12 | 20 (7) | 3 | 4 | 2 | 36 | 40 | +4 |

- A linked group counts as one pane. Doors and rods count as one pane each.
- The Heart pane is extra, with one extra star gem just before it.
- Endless rooms use the world 12 budget.

## Fairness rules

The room checker rejects a room that breaks any of these.

- R1: every obstacle is visible for at least 2.5 s before arrival, except one behind a frosted pane.
- R2: no obstacle in the first 3 s of a room.
- R3: a new obstacle first appears alone, with no gem within 1 s of it.
- R4: the same segment never appears twice in a row.
- R5: two doors are at least 4 s apart.
- R6: a door's button is visible for at least 2.5 s and can be reached by a throw.
- R7: the room's panes and gems match the ball budget within 1 pane and 3 balls of gem value.

At 12 m/s, R1 needs 30 m of clear view. Fog must start further away than that.

How the checker reads the rules. Its numbers are in `levels` in `assets/config/balance.json`. `clearView` there must match where the fog starts in the game.

- Times are metres divided by the room's speed. A time exactly at a limit is fair.
- A room is judged on its own, and nothing counts as visible before it starts.
- R1: clear glass hides nothing. A door hides everything below it until 1 s before arrival, and a frosted pane until arrival. Only what is at the next depth with an obstacle after a frosted pane is excepted, and only if it is at least 1.5 s further down. Obstacles at one depth do not hide each other, and their order in the file does not matter.
- R3: counts only in the first room of the world that introduces the obstacle. Nothing at all, also no other obstacle or power-up, is within 1 s of its first one.
- R4: spacers do not count, so the same segment before and after one breaks the rule.
- R6: a button counts as visible while it is on the narrowest screen (21:9, with `x` across its width and `z` along its height) and a hit can still open the door in time. The throw must also land in time, within the life of a ball.
- R7: all panes and thick panes are each compared with the budget. Room 3 has half the panes and 25% more gem value. A wind zone is not a pane. A Heart pane is not counted, and adds one star gem to the budget.

## The gate 2 room

`assets/levels/w01_room.json` is one whole hand-made room, not a segment file. It has `id`, `world`, `repeat` and a list of `segments` in the format above. `repeat` holds `fewerGems`, the gems taken away on each repeat, and `leastGems`, the fewest left. The segment loader (T020) must not read it as a segment. Repeats have fewer gems than the budget, so they break R7 on purpose.

## Building a room

1. Seed = run seed combined with the world and room number.
2. Place an empty spacer of 3 s x speed at the top (R2).
3. Pick segments by weight, respecting `minWorld`, `maxPerRoom`, R4 and the remaining budget.
4. Fill any remainder under 8 m with an empty spacer, so the depth is exact.
5. Run the fairness check. On failure, retry with the next seed step, up to 50 times.
6. If all fail, use the world's hand-listed safe room in `assets/levels/safe/` and log it.

## Segment file

One JSON file per segment in `assets/levels/`. Depth is 8 to 16 m. `y` is metres from the top of the segment. `x` and `z` run from -1 to 1 across the shaft.

```json
{
  "id": "moss_gap_01",
  "depth": 12,
  "minWorld": 2,
  "weight": 3,
  "maxPerRoom": 2,
  "items": [
    { "type": "gapPane", "y": 6, "gapX": 0.4, "gapZ": 0.0, "gapSize": 0.5 },
    { "type": "gem", "kind": "jade", "x": -0.6, "y": 9, "z": 0.3 }
  ]
}
```

| Type | Fields besides `type` and `y` |
| --- | --- |
| `gem` | `kind` (`amber`, `jade`, `star`), `x`, `z`. The whole gem must be inside the shaft |
| `powerUp` | `kind` (`feather`, `burst`, `rain`), `x`, `z` |
| `gapPane`, `rotatingPane` | `gapX`, `gapZ`, and `gapSize` above 0 and below 1 |
| `door` | `buttonX`, `buttonY`, `buttonZ`. `buttonY` is from the top of the segment, and less than `y` |
| Other obstacles | None yet. The task that builds one adds what it needs |

`y` is above 0 and below the segment's depth. Ids are unique. `minWorld` is not before the first world of any obstacle in the segment.

The build fails on an unknown type, a missing field or a position outside the shaft. Make at least 6 segments that introduce each world's new element, and at least 20 general ones.
