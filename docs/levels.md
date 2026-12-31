# Levels

A room is 30 seconds long at normal speed, so speed = room depth / 30. Each world has 6 rooms, so it is 6 room depths long.

The worlds are open places (`docs/style.md`). "The shaft" in this file means the play zone: a free column of 3 m radius that the camera falls through. It has no visible wall. Panes, positions and collisions are the same as before.

## Worlds

| Key | World | New element | Room depth (m) | Speed (m/s) | Starts at (m) |
| --- | --- | --- | --- | --- | --- |
| w01 | Dawn Well | Flat panes, amber gems | 120 | 4.0 | 0 |
| w02 | Moss Valley | Gap panes, jade gems, Feather | 138 | 4.6 | 720 |
| w03 | Lantern Deep | Rotating panes, Burst | 156 | 5.2 | 1,548 |
| w04 | Tide Lights | Sliding doors with a button | 174 | 5.8 | 2,484 |
| w05 | Ember Core | Thick glass, star gems, Rain | 192 | 6.4 | 3,528 |
| w06 | Star Floor | Hanging rods, first full mix | 210 | 7.0 | 4,680 |
| w07 | Frost Vault | Frosted panes | 222 | 7.4 | 5,940 |
| w08 | Clockwork Drop | Iris panes | 234 | 7.8 | 7,272 |
| w09 | Mirror Hall | Gems that circle the shaft | 246 | 8.2 | 8,676 |
| w10 | Storm Throat | Wind zones | 258 | 8.6 | 10,152 |
| w11 | Coral Night | Linked panes | 270 | 9.0 | 11,700 |
| w12 | Glass Heart | Everything, then the Heart pane | 282 | 9.4 | 13,320 |
| w13 | Tile Bath | Mix: gap panes, frosted panes | 288 | 9.6 | 15,012 |
| w14 | Paper Fold | Mix: rotating panes, wind zones | 294 | 9.8 | 16,740 |
| w15 | Willow Weave | Mix: rods, linked panes | 300 | 10.0 | 18,504 |
| w16 | Velvet Drop | Mix: doors, iris panes | 306 | 10.2 | 20,304 |
| w17 | Honey Hollow | Mix: gap panes, linked panes | 312 | 10.4 | 22,140 |
| w18 | Fossil Bed | Mix: rotating panes, thick glass | 318 | 10.6 | 24,012 |
| w19 | Dune Drift | Mix: gap panes, rods, wind zones | 324 | 10.8 | 25,920 |
| w20 | Northern Veil | Mix: rotating panes, frosted panes, iris panes | 330 | 11.0 | 27,864 |
| w21 | Signal Tower | Mix: doors, thick glass, linked panes | 336 | 11.2 | 29,844 |
| w22 | Lilac Arbour | Mix: gap panes, iris panes, wind zones | 342 | 11.4 | 31,860 |
| w23 | Quiet Library | Mix: doors, rods, frosted panes | 348 | 11.6 | 33,912 |
| w24 | Sun Crown | Mix: rotating panes, iris panes, linked panes | 354 | 11.8 | 36,000 |
| w00 | Endless | A new world from the seed in each room | 360 | 12.0 | 38,124 |

The number of worlds, their depths and their budgets come from `balance.json`. `worldRoomDepths` and `levels.budgets` have one entry for each world. Endless, world 0, comes after the last one, and must not be slower than it.

Endless falls at 12 m/s from its first room. `endlessStartSpeed` and `endlessMaxSpeed` are both 12, so `endlessSpeedStep` does nothing now. With a lower start, Endless would speed up by that step in each room.

For the rules, Endless is one world: `WorldEntered` comes once, with world 0, and `RoomEntered` counts its rooms from 1. Which world a room shows follows from the seed of the run and that number, and is the business of the renderer (`docs/style-old.md`). Endless has no end but that of the run.

After the world with the last new obstacle, each world has a featured mix instead of a new element: 2 or 3 earlier obstacle types, but not the Heart pane. An earlier world without a new obstacle, such as world 9, may have one too. They are listed in `levels.featuredMixes`:

`{ "world": 13, "types": ["gapPane", "frostedPane"] }`

Worlds 13 to 18 have 2 types and worlds 19 to 24 have 3. Two worlds in a row share no type, and no mix comes twice. Each mix fits its place, such as wind and turning panes for paper, or doors and irises for a theatre.

## The six rooms

| Room | Purpose | Content |
| --- | --- | --- |
| 1. Meet | Learn the new element | It appears alone first, then 3 or 4 more times. A featured mix is shown one by one, each first alone |
| 2. Practise | Mix it in | New element plus those of the last two worlds, or the featured mix |
| 3. Calm | Rest and refill | Half the panes, 25% more gem value |
| 4. Mix | Use it with the rest | New element or featured mix, together with any earlier elements |
| 5. Push | Build up speed | The panes come closer together towards the end |
| 6. Test | Prove the skill | The densest room, with a star gem near the end from world 5 |

## Obstacles

| Type key | First world | Behaviour | How to pass |
| --- | --- | --- | --- |
| `flatPane` | 1 | Covers the whole shaft | Break the centre |
| `gapPane` | 2 | Opening off centre | Break the part in the camera's path |
| `rotatingPane` | 3 | Pane with an opening, turning once every 4 beats | Break it, or fall through when the gap lines up |
| `door` | 4 | Solid metal, opened by a glass button above it | Hit the button at least 1 s before arrival |
| `thickPane` | 5 | First hit cracks, second breaks | Hit it twice |
| `rods` | 6 | Swing aside when hit, then back, and can block again | Knock aside in the last 2 s, or hit twice to break |
| `frostedPane` | 7 | Hides the next obstacle, at least 1.5 s further down | Break it early |
| `irisPane` | 8 | Open 2 beats, closed 2 beats | Fall through while open, or break it |
| `windZone` | 10 | Pushes balls sideways, dust shows direction | Aim against the wind |
| `linkedPanes` | 11 | 2 to 4 panes joined by a glowing line | Break one, all shatter |
| `heartPane` | 12 | Four layers, once only, at the end of room 6 | Hit it four times |

The rules of rotating and iris panes, doors, rods, wind and circling gems, with their sizes and times, are in `docs/gameplay.md`, "Things that move". Those of linked panes and the Heart pane are in "Glass breaking" there.

Circling gems, from world 9 on, are gems and not obstacles. They count in the budget like other gems.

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
| 13 | 20 (7) | 3 | 5 | 2 | 37 | 44 | +7 |
| 14 | 21 (7) | 3 | 5 | 2 | 38 | 44 | +6 |
| 15 | 21 (7) | 3 | 5 | 2 | 38 | 44 | +6 |
| 16 | 21 (8) | 3 | 5 | 2 | 39 | 44 | +5 |
| 17 | 22 (8) | 3 | 5 | 2 | 40 | 44 | +4 |
| 18 | 22 (8) | 2 | 6 | 2 | 40 | 46 | +6 |
| 19 | 23 (8) | 2 | 6 | 2 | 41 | 46 | +5 |
| 20 | 23 (8) | 2 | 6 | 2 | 41 | 46 | +5 |
| 21 | 24 (8) | 2 | 6 | 2 | 42 | 46 | +4 |
| 22 | 24 (8) | 3 | 6 | 2 | 43 | 48 | +5 |
| 23 | 24 (8) | 3 | 6 | 2 | 43 | 48 | +5 |
| 24 | 24 (9) | 3 | 6 | 2 | 44 | 48 | +4 |

- Throws = panes + thick + gems. Back = 70% of 3 x amber + 6 x jade + 12 x star, rounded. For world 24: 24 + 9 + 11 = 44, and 70% of 9 + 36 + 24 = 69 is 48.3, so 48.
- From world 13 on, panes grow by 4 in all, and the speed does the rest. Net falls from +7 to +4, and goes up again when more gem value comes in worlds 18 and 22.
- A linked group counts as one pane. Doors and rods count as one pane each.
- The Heart pane is extra, with one extra star gem just before it.
- Endless rooms use the budget of the last world.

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
- R3: counts only in the first room of the world that introduces the obstacle, or that has it in its featured mix. Nothing at all, also no other obstacle or power-up, is within 1 s of its first one. For a wind zone that is from 1 s before its top to 1 s after its bottom, and for linked panes from the first to the last.
- R4: spacers do not count, so the same segment before and after one breaks the rule.
- R1 takes a door as open from the last moment for its button on. Its halves then still slide apart, so for a player who hits that late, the camera's whole way at the next obstacle comes into view up to about 0.3 s later than the rule says.
- A wind zone and a linked group are one obstacle each, at the depth of their top. So a frosted pane may hide a whole linked group. Breaking any of its panes is enough, and the first is the one to aim at. No other obstacle can be between linked panes.
- R6 with wind above the button: some throw must still hit in time if the wind blows straight away from the button all the way.
- R6: a button counts as visible while it is on the narrowest screen (21:9, with `x` across its width and `z` along its height) and a hit can still open the door in time. The throw must also land in time, within the life of a ball.
- Power-ups change no rule. A room must be fair and match its budget without them.
- R7: all panes and thick panes are each compared with the budget. Room 3 has half the panes and 25% more gem value. A wind zone is not a pane. A Heart pane is not counted, and adds one star gem to the budget.

What this gives at 12 m/s, in 3,000 rooms of Endless: buttons can be seen and hit for 2.5 s or more, and gems with nothing in front of them are on the narrowest screen for 2.2 s or more. Gems behind a frosted pane or a door, about one in six, are in sight for about 1 s in the middle if nothing opens the way early, and about 2% of those not at all. So the cover must be broken early. A simulated player who aims ahead hits every gem.

Aiming ahead matters there. The ball flies straight as seen from the falling camera, but what is beside the axis moves outwards on the screen meanwhile. So a tap right on a gem passes nearer to the axis, and misses a gem that is far out. Measured in the simulation, for still gems:

| Distance down to the gem at the tap | A gem at the wall (2.55 m from the axis) is missed from | At 12 m/s, gems are missed from |
| --- | --- | --- |
| 6 m | 8.75 m/s | 2.03 m from the axis |
| 12 m | 8.60 m/s | 2.02 m |
| 20 m | 8.20 m/s | 1.99 m |
| 30 m | 7.70 m/s | 1.94 m |

About 35% of the gems of Endless are that far out. The segments have few gems at the wall, so this begins in world 11, with 6 to 7% of the gems from 20 m away, and in world 12 it is about 8% from 12 m or more.

## The gate 2 room

`assets/levels/w01_room.json` is one whole hand-made room, not a segment file. It has `id`, `world`, `repeat` and a list of `segments` in the format above. `repeat` holds `fewerGems`, the gems taken away on each repeat, and `leastGems`, the fewest left. The segment loader (T020) must not read it as a segment. Repeats have fewer gems than the budget, so they break R7 on purpose.

## Building a room

1. Seed = run seed combined with the world and room number.
2. Place an empty spacer of 3 s x speed at the top (R2).
3. Pick segments by weight, respecting `minWorld`, `maxWorld`, `maxPerRoom`, R4 and the remaining budget.
4. Fill any remainder under 8 m with an empty spacer at the bottom, so the depth is exact.
5. Run the fairness check. On failure, retry with the next seed step, up to 50 times.
6. If all fail, use the hand-listed safe room for that room in `assets/levels/safe/` and log it.

`RoomBuilder.build` does this. A room depends only on the run seed, its world and its number, so rooms can be built in any order. Changing a segment file or a number in `levels` changes which rooms a seed gives.

`RunRooms` gives the simulation all rooms of a run in order: 6 of each world, then Endless. A run can also begin in a later world, for tests. One room can take up to 50 tries, so `RunRooms.prepare` makes them one at a time, ahead of the camera. The rooms stay the same. See "Loading" in `docs/architecture.md`.

How the builder reads the rules. `checkPurpose` checks them for built and safe rooms alike.

- **Doors of two rooms:** no door is in the first 4 s of a room. The last door of the room before is at the latest at its end, so the two are always 4 s apart, and neither room has to know the other.
- **Room 1:** the first obstacle is the new one, and it is in the first segment. The room has 4 or 5 of it in all. In world 1 every pane is new, so only the budget counts there. With a featured mix, the first 2 or 3 obstacles are its types, one of each, in any order. After them the mix comes at least 3 more times, and only the budget sets the most. A world with neither, such as 9 and 12 now, has a normal room here.
- **Room 2:** each obstacle type that is new in this world or the last two is there at least once. With a featured mix, each of its types is instead. Else only flat and thick panes are, because the budget asks for thick panes in every world from 5 on. In world 12 all types may appear.
- **Room 4:** the new obstacle or each of the featured mix is there at least once. All earlier types may appear.
- **Room 5:** it has at least 60% of its panes in the lower half of what follows the first 3 s. The builder aims for 67%, growing evenly from top to bottom, and puts more of the gems in the upper half to make space.
- **Room 6:** it has more panes than the budget by 1, and rooms 1, 2, 4 and 5 have at most the budget. So room 6 is always the densest. From world 5 on it has a star gem in the last 4 s. In world 12 its last segment ends with the Heart pane, with a star gem above it in the same segment. The Heart pane is nowhere else, also not in Endless.
- **Gems:** besides the total value (R7), a room has no more gems of a kind than its budget, plus one amber gem. A kind with a budget of 0 is not in that world.
- **Even spread:** while a room is built, its panes, gem value and so on stay near an even spread from top to bottom. They may differ from it by 0.7 of the most that one segment has. What room 1 shows first does not count, and room 5 is different as said above. Without this, most tries fail.

Worlds 13 to 24 and Endless use the segments of worlds 3 to 12, and have few of their own: four from world 13 on, and three from world 16 on. In 30,000 rooms each, at most 0.4% need the safe room (see below). Room 1 of world 13 shows a gap pane and a frosted pane, each with nothing within 9.6 m, and each of the four segments of world 13 has both that far apart. Without them this room failed in 70% of runs. The two that begin with the frosted pane do not fit any faster world, because rule R1 wants 1.5 s between the two.

Worlds 1 and 2 have 27 and 20 segments of their own. They also come in later worlds, as 37% of the segments of a room in world 3, 13% in world 7 and 2% in world 12. World 12 is their last (`maxWorld`): they have no thick glass, which the fast worlds need most. When you add or change a segment, measure the later worlds again (`game_rooms_later_test.dart` with `--run-skipped`):

- Room 5 is tight in worlds 16, 17, 18 and 24. Most of its thick panes must come near the end, and most tries fail in the last tenth of the room, because few segments have enough thick glass for the space that is left. Three segments with two thick panes and no other pane or gem are for this. `w16_thick_far_pair` has them 10.5 m apart, `w16_thick_quick_pair` only 5 m, and `w16_thick_wind_thick` has wind between them that pushes the balls for the second. With the first alone, it was in 48 to 61% of the rooms of worlds 16 to 24 and in 66% of Endless. Now it is in 35 to 47% and 50%, and each of the other two is in fewer than 48% everywhere. World 24 needs its safe room in less than 0.01% of its rooms, with the first alone 0.09%, and with none of them about 1%. The most in worlds 16 to 24 and Endless is 0.16%, in world 23. The limit is 1%.
- Do not make a segment with more of something, in all or per metre, than the segments of later worlds have. The room for an uneven spread follows from the densest segment, so one with three gap panes made room 1 of world 13 fail in 6% of runs instead of 1.6%.

The fairness check still judges one room at a time. The same segment can end one room and begin the next.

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
    { "type": "gapPane", "y": 6, "gapX": 0.55, "gapZ": 0.0, "gapSize": 0.3 },
    { "type": "gem", "kind": "jade", "x": -0.6, "y": 9, "z": 0.3 }
  ]
}
```

| Type | Fields besides `type` and `y` |
| --- | --- |
| `gem` | `kind` (`amber`, `jade`, `star`), `x`, `z`. The whole gem must be inside the shaft |
| `powerUp` | `kind` (`feather`, `burst`, `rain`), `x`, `z`. The whole power-up must be inside the shaft |
| `gapPane` | `gapX`, `gapZ`: the middle of the opening, 0.55 from the axis (within 0.01) in any direction. `gapSize`: its radius, always 0.3. Both are shares of the shaft radius |
| `rotatingPane` | `gapX`, `gapZ`: the middle of the opening at the start of each turn, 0.3 from the axis (within 0.01) in any direction. `gapSize`: its radius, always 0.3. Both are shares of the shaft radius |
| `door` | `buttonX`, `buttonY`, `buttonZ`: the middle of the button. `buttonY` is from the top of the segment, and less than `y`. The whole button, 0.6 m in radius, must be inside the shaft |
| `rods` | `turn`: the direction of the first rod in degrees, from 0 to below 360, from +x towards +z. The other two follow at 120 and 240 degrees more, so 0 and 120 look the same |
| `windZone` | `height`: metres from `y`, its top, to its bottom, which is inside the segment. `turn`: where it blows to, in degrees like that of `rods`. Two zones may touch, but not overlap |
| `linkedPanes` | `count`: 2 to 4. `gap`: metres from one pane to the next, above 0.9, so that a gem fits between them. `y` is the first pane, and the last is inside the segment too. Gems, power-ups and wind may be between them, but no other obstacle |
| `circlingGem` | The same as `gem`. `x` and `z` are its place at the start of each turn, and it keeps that distance from the axis. In depth it is 1.05 m or more from the ends of the segment and from everything else in it but wind and other circling gems. `minWorld` must be 9 or more |
| `flatPane`, `thickPane`, `frostedPane`, `irisPane`, `heartPane` | None |

`maxWorld` may follow `minWorld`. It is the last world that uses the segment, from `minWorld` to the number of worlds. Without it there is no last world. The builder never picks the segment after that world, and a safe room there may not name it.

Endless counts as the last world of the game for both fields, now world 24. So a segment with `"maxWorld": 12` is not in Endless, and one with `"maxWorld": 24` is, like one without the field.

`y` is above 0 and below the segment's depth. Ids are unique. `minWorld` is not before the first world of any obstacle in the segment. Nothing checks this for power-ups, so set it by hand to the world in the table above: 2 for `feather`, 3 for `burst` and 5 for `rain`.

When a rotating pane lines up depends on when the camera gets there. A room lasts 30 s, which is 12 whole turns, so without Feather each room starts with a new turn. The opening is over the axis 1.25 s after that and then every 2.5 s: at depth d of a room with speed v, if d / v is 1.25, 3.75, 6.25 and so on.

An iris pane is open in the second half of each of these turns: from 1.25 to 2.5 s after the start of a room, from 3.75 to 5 s and so on. At exactly these moments the camera still touches the blades, which is a crash. So if the camera should fall through a whole pane, let it get there 0.1 s or more after the opening and before the closing: d / v from 1.35 to 2.4, from 3.85 to 4.9 and so on. That is 1.2 m at 12 m/s. A circling gem is back at its place in the file every 5 s.

The builder does not ask for circling gems anywhere. Room 1 of world 9 has some only if its segments do.

Files in `assets/levels/safe/` are not segments. See "Safe rooms".

The build fails on an unknown type, a missing field or a position outside the shaft. Make at least 6 segments that introduce each world's new element, and at least 20 general ones.

## Safe rooms

One file for each room in `assets/levels/safe/`, with any name that ends in `.json`. It names segments by ID, from top to bottom.

```json
{ "world": 2, "room": 1, "segments": ["moss_gap_01", "flat_03", "moss_gap_02"] }
```

The spacers at the top and bottom are added, as in a built room, and are not listed. `room` is 1 to 6. Endless has one file, with `world` 0 and `room` 1. It serves every Endless room, so it must be fair at each speed that Endless has. That is only 12 m/s now, so it fits a room of 360 m and the budget of world 24.

`loadSafeRooms` refuses an unknown segment, a room that is too deep or has 8 m or more left, a second file for the same room, and any room that breaks a fairness rule or a rule of the builder. If all tries fail and there is no safe room, building throws a `RoomBuildException` with the world, room and seed.

The app never stops a run for that. It logs the error and plays a plain room there (`lib/app/runs/plain_room.dart`): the panes and gems of the world's budget as flat panes and still gems, evenly spread. The rooms after it are built as usual.
