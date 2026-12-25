# Gameplay rules

## Loop

1. The camera falls down the centre of the shaft at the room's speed. The player cannot steer.
2. A tap throws one ball towards that point.
3. Balls break glass and gems. Gems give balls back.
4. Hitting unbroken glass, a closed door or rods costs balls and ends the streak.
5. The run ends when the count is 0, no thrown ball is still moving and Rain is not active. Score is depth in metres.

## Events

| Event | Effect |
| --- | --- |
| Start of run | 30 balls |
| Throw | -1 ball, whatever the streak level. 0 during Rain |
| Amber gem | +3 balls |
| Jade gem | +6 balls |
| Star gem | +12 balls |
| Crash | -8 balls, streak resets to 0 |
| Gem missed | Streak resets to 0 |
| Streak of 8 / 16 / 24 | 2 / 3 / 4 balls per throw |

## Power-ups

Collected by hitting them, used with a button. The player holds one at a time.

| Power-up | Effect | Duration |
| --- | --- | --- |
| Feather | Fall at half speed | 5 s |
| Burst | Balls explode and clear glass within 1.5 m | 6 s |
| Rain | Throws cost nothing | 5 s |

Missing a power-up does not reset the streak.

- A power-up pays no balls and does not count for the streak. The ball that hits it keeps 60% of its speed.
- The button does nothing if no power-up is held, and the tap is not kept for later.
- A power-up collected while one is active is held until the button is tapped.
- Using one while another is active ends the other at once. The new one has its full time, and the times do not add up.
- Nothing but its time, or another power-up, ends an active one. A crash does not.
- Feather halves the speed of the fall in every room it reaches. Balls already in the air keep their speed.

**Burst**

- While it is active, a ball explodes at the first glass it hits: a pane, what is left of one, or the button of a door. The ball is then gone. It does not matter when it was thrown.
- The explosion clears all glass within 1.5 m of the point that the ball touched, above and below, whatever is in between. Every shard that touches this sphere falls, and so do those left without a path to the rim. A pane counts as flat, halfway through its thickness.
- Thick glass breaks at once, whole or cracked, also if another pane was hit.
- The Heart pane does not: an explosion that reaches it is one of its four hits, also if another pane was hit. The fourth breaks it.
- If an explosion reaches one pane of a linked group, the whole group shatters.
- A door button breaks if any of it is in reach, unless the camera has gone by.
- Nothing else is touched: gems and power-ups must still be hit, and doors and rods are not glass. A ball that hits one of these, or the wall, does the same as without Burst, and can explode later.
- It pays no balls and does not count for the streak, like all glass.
- Balls move one after the other, also those of one throw. So one can fly through what another cleared in the same step, and explode further down.
- A hit up to 0.9 m from the axis always clears the way for the camera through the pane that was hit. Other panes lose a smaller circle, so they can still be in the way.

**Rain**

- A throw is free if Rain is active in its step. The throw limit and the balls per throw of the streak stay. A crash still costs balls.
- With 0 balls the run goes on until Rain ends. Balls still in the air then are waited for, as at any time, and can save the run.
- Another power-up used during Rain ends it, so with 0 balls and none in the air it also ends the run. Another Rain starts its full time and keeps the run going.
- A Rain that is only held does not keep the run going. It can still be used while the last ball flies.

## Streak

- The streak and its level go on through rooms and worlds.
- Only a crash that costs balls or a missed gem ends it. A throw that hits nothing does not.
- A gem is missed when the camera reaches it, not when a ball flies past. Gems hit below it before then still count, and are lost with the rest when it is missed.

## Edge cases

Each row needs a unit test.

| Situation | Rule |
| --- | --- |
| Crash with fewer than 8 balls | The count stops at 0 |
| Last ball is still flying | The run continues until it stops or leaves the view. A gem hit refills the count and saves the run |
| Crash | The pane or the rods shatter, or the camera bursts through the door, and the fall continues. No second crash counts for 1 s |
| Gem missed | It leaves the top of the screen unbroken |
| Several balls hit one gem | It pays once and adds 1 to the streak |
| Power-up collected while holding one | The new one replaces the old one |
| Power-up active at the end of a room | It carries into the next room |
| Rain active with 0 balls | The player can throw. The run ends when Rain ends, unless the count is above 0 or a ball is still flying |
| Fast tapping | At most 8 throws per second. Extra taps are ignored and cost nothing |
| Two fingers | Each touch throws, within the same limit |
| Feather active | The room ends by depth, so it lasts longer than 30 s. Music and moving panes keep their tempo, and so do the throw limit, the second without a crash and the life of a ball |
| Pause | Simulation, timers and music all stop |
| Continue after an ad | +15 balls, 3 s wait, and the next 3 s of the room are cleared of obstacles |

## End of a room and of a run

These say how things are counted. They change nothing in play.

- A room ends when the camera has passed all of it. The room in which a run ends was not passed, so it has no end.
- The step that reaches the next room belongs to that room, with every throw, gem and crash in it. Only a power-up used in it still counts for the room before.
- So if the last balls are lost exactly where a room starts, the run ends in that room, and the room before was passed.
- The balls at the start of a room are those at the end of the one before. Balls in the air are not counted. What they bring later counts for the room that the camera is in then.
- A run ends by a crash if a crash took the last balls, also if a ball still in the air brings nothing back. If the last ball was thrown, the run is out of balls, also if the camera crashes while that ball flies.
- After a gem saves the run, only what takes the last balls next decides.
- A free throw takes no ball, so it is never the reason. After Rain with 0 balls, the reason is what took the last ball before.

## Starting numbers

Create `assets/config/balance.json` with these values. The economy values come from the BRD. The physical values are first guesses to tune in stage 2.

```json
{
  "startBalls": 30,
  "lowBalls": 5,
  "throwCost": 1,
  "crashCost": 8,
  "crashGraceSeconds": 1.0,
  "gems": { "amber": 3, "jade": 6, "star": 12 },
  "streakLevels": [8, 16, 24],
  "paneHits": { "thick": 2, "rods": 2, "heart": 4 },
  "beatsPerMinute": 96,
  "gapPane": { "distance": 0.55, "size": 0.3 },
  "rotatingPane": { "distance": 0.15, "size": 0.3, "turnBeats": 4 },
  "door": { "thickness": 0.2, "buttonRadius": 0.6 },
  "rods": {
    "count": 3,
    "radius": 0.12,
    "length": 2.5,
    "swingDegrees": 60,
    "swingBeats": 4
  },
  "irisPane": {
    "size": 0.3,
    "blades": 8,
    "openBeats": 2,
    "closedBeats": 2,
    "moveBeats": 0.5
  },
  "circlingGem": { "turnBeats": 8 },
  "windZone": { "push": 15.0 },
  "linkedPanes": { "least": 2, "most": 4 },
  "maxThrowsPerSecond": 8,
  "continueBalls": 15,
  "continueWaitSeconds": 3.0,
  "continueClearSeconds": 3.0,
  "roomSeconds": 30,
  "worldRoomDepths": [
    120, 138, 156, 174, 192, 210, 222, 234, 246, 258, 270, 282,
    288, 294, 300, 306, 312, 318, 324, 330, 336, 342, 348, 354
  ],
  "endlessStartSpeed": 12.0,
  "endlessSpeedStep": 0.2,
  "endlessMaxSpeed": 12.0,
  "powerUps": {
    "feather": { "seconds": 5, "speedFactor": 0.5 },
    "burst": { "seconds": 6, "radius": 1.5 },
    "rain": { "seconds": 5 }
  },
  "physics": {
    "shaftRadius": 3.0,
    "ballRadius": 0.15,
    "ballSpeedRelativeToCamera": 30.0,
    "ballGravity": 4.0,
    "ballBounce": 0.4,
    "ballSpeedKept": 0.6,
    "ballLifeSeconds": 3.0,
    "extraBallSpread": 0.25,
    "cameraRadius": 0.6,
    "breakRadius": 0.9,
    "gemRadius": 0.45,
    "powerUpRadius": 0.45,
    "verticalFovDegrees": 75
  }
}
```

`gapPane` is the opening of a gap pane: the distance of its middle from the axis, and its radius, as shares of the shaft radius. The gap models are made for these two numbers, so change them together.

`rotatingPane` is the same for the opening of a rotating pane, but `distance` is from the middle of the pane. The middle of the pane is just as far from the axis. The sizes of `door` and `rods` are metres, and the asset scripts have copies of them in `sharedSizes`. `irisPane.size` is the widest opening from its middle to its sides, as a share of the shaft radius, and `blades` the number of blades. The iris models are made for these two. `openBeats` and `closedBeats` say how long the camera fits and does not fit, and `moveBeats` how long the blades take from closed to fully open. `windZone.push` is in metres per second, every second. `linkedPanes` holds the fewest and the most panes of a group. `beatsPerMinute` gives the length of a beat for everything that moves. How long a door takes to open is `levels.doorOpenSeconds`.

## Glass breaking

- Every pane is made of 12 to 24 ready-cut shards. One of 4 patterns is chosen from the seed and rotated.
- A hit releases every shard that touches a 0.9 m circle around the hit point.
- Shards with no remaining path to the rim fall as well. The list of neighbours comes from the asset data.
- When the camera reaches the pane, it is a crash if any remaining shard overlaps the 0.6 m circle at the centre.
- Thick glass: the first hit only cracks it, the second breaks it. The Heart pane needs four hits. Every ball counts, also two of one throw. Cracked glass is still a crash. Burst breaks thick glass at once, but not the Heart pane.
- A ball that breaks glass keeps 60% of its speed and can hit something else.
- Gap glass: a ball flies through the opening if the whole ball fits. It then breaks nothing and keeps its speed. If any part of it touches the edge, that is a hit where it touches the glass. Everywhere else the pane breaks at the first hit, like flat glass.
- The edge of the opening is that of the shards, also while the pane is whole. A ball falling straight down fits if its middle is within 0.71 m of the middle of the opening, and never from 0.78 m on. In between it depends on the pattern, because the sides there are straight. A slanted ball needs a little more room.
- The opening never reaches the 0.6 m circle of the camera, so a gap pane with an unbroken middle is a crash.
- A gap pane is turned so that its opening is where the level file says. The seed chooses only its pattern.

- Frosted glass follows the rules of flat glass. It only hides what is below it.

**Linked panes**

- 2 to 4 full panes, one above the other. When one of them breaks, all of them lose all their glass in the same step, however far away they are. So a hit anywhere on one clears the way through the whole group.
- A crash into one costs as much as any crash, once, and shatters the others too.
- There is one `PaneBroken` for each pane: first the one that was hit, then the others from top to bottom. All have the same cause and the `x` and `z` of the hit.

**Heart pane**

- One pane with four layers. The first three hits crack one layer each, and the ball bounces off. The fourth breaks the pane like thick glass: what is near that hit falls.
- It keeps its place and thickness until it breaks. A crash into it costs the same as with other glass and breaks all of it, however many hits were left.
- The star gem before it is a normal one.

## Things that move

All of them move by the step count, 60 steps a second. Music does not move them, and Feather does not slow them. For one step they stand still while balls and the camera meet them. Only circling gems move on during it, because they may be faster than a ball. Only gems count for the streak or pay balls. Hits on glass, buttons, doors and rods do neither.

**Rotating pane**

- A round pane with one round opening of 0.9 m radius, 0.45 m from the middle of the pane. The pane itself hangs 0.45 m beside the axis and turns around its own middle, once in 4 beats: 2.5 s, or 150 steps. So the opening swings from 0.9 m beside the axis right over it and back.
- All rotating panes turn together, from +x towards +z. Turns are counted from the start of the run. The level file gives the place of the opening at the start of a turn, where it is furthest out. Half a turn later, on the third beat, it is over the axis.
- The camera falls through a whole pane if no glass is in its 0.6 m circle, as for any pane. That is so for about a fifth of the turn: always within 0.23 s of the third beat, never from 0.27 s on. In between it depends on the pattern.
- A ball flies through the opening as with a gap pane. Elsewhere it breaks the pane at the first hit, like flat glass.
- The pane stops turning when it first breaks. So a way that is clear stays clear.
- On the side away from its middle, a strip of the shaft up to 0.45 m wide has no glass.

**Iris pane**

- A full pane of 8 equal blades. Closed, they meet in the middle. To open, each blade slides without turning, at a right angle to its own middle line. The blades always touch their neighbours along the whole line between them, so the only hole is the opening: a regular polygon with 8 sides in the middle. Where the blades lie in the files and where each one slides to is in `docs/assets.md`, "Iris, linked and Heart panes".
- The size of the opening is the distance from its middle to its sides. It goes from 0 to 0.9 m or back in half a beat, 0.31 s, at an even speed.
- It is closed for 2 beats and then open for 2 beats, 1.25 s each. "Open" means that the camera of 0.6 m fits. Exactly at the first and the last moment of these beats the opening is as wide as the camera, so its sides touch the camera. That is a crash, as any touch is. One step inside these beats it fits. The blades start 0.21 s before a change and stop 0.1 s after it when they open, and the other way round when they close.
- All iris panes move together. Their beats are counted from the start of the run, like the turns of rotating panes: closed on the first and second beat, open on the third and fourth. The pane does not turn, and its direction comes from the seed.
- A ball flies through if all of it fits. For a ball that falls down the axis, that is from an opening of 0.15 m on. Anywhere else it breaks the pane at the first hit, whether that is closed, open or moving.
- It stops when it first breaks, and stays as wide as it was. So a way that is clear stays clear.
- At the rim, one end of each open blade reaches up to 0.49 m past the shaft. At the other end, up to 0.22 m has no glass, too little for a ball.

**Circling gems**

- They go round the axis once in 8 beats: 5 s, or 300 steps. They keep their depth and their distance from the axis, and all go from +x towards +z.
- The level file gives the place at the start of a turn. Turns are counted from the start of the run.
- A hit pays and counts for the streak like that of any gem, and the gem stops where the ball touched it. So does a miss.
- They move at up to 3.2 m/s, near the wall. A ball needs about 0.35 s to a gem 14 m further down, so the player must aim up to 1.1 m ahead of it.

**Wind zones**

- Inside a zone, every ball gets faster sideways by 15 m/s each second, in the direction of the wind. That holds from its top to its bottom, across the whole shaft, also for balls that bounce back up. A ball keeps that speed when it leaves the zone.
- What counts is where the middle of the ball is at the start of a step. The wind still blows on a ball just above the camera when the camera has left the zone.
- Nothing else is pushed: not the camera, gems, power-ups or glass, nor shards, which are only a picture.
- A ball that falls straight down a zone is 0.6 to 0.7 m off after 12 m, just past the edge of a gem. The aim must go against the wind by as much. At every speed up to 12 m/s and in the longest zone of 16 m, some throw hits any place.
- Wind that presses a ball to the wall makes it bounce there again and again, so it soon loses its speed.

**Door**

- Two halves, 0.2 m thick, fill the shaft and meet along z, the long side of the screen. Balls bounce off them as off the wall, from above and below, and do nothing to them.
- The glass button is a ball shape of 0.6 m radius. The first hit breaks it, and the ball keeps 60% of its speed. It is never in the way of the camera, and nothing happens if it is missed.
- From the hit on, the halves slide apart along x at an even speed. After 1 s the gap is 1.2 m wide, just enough for the camera. They go on until they are out of the shaft, after 5 s. A ball flies through the gap if all of it fits.
- So the button must be hit 1 s or more before arrival, or it is a crash. The crash costs the same as with glass, and the camera bursts through. Within 1 s after another crash this costs nothing.

**Rods**

- 3 level rods, evenly around the shaft. Each is 0.24 m thick, with its hinge at the edge of the shaft, and runs 2.5 m towards the axis. Its round end stops 0.38 m from the axis, so the camera does not fit between them, but a ball does.
- The first hit on any rod knocks all three aside together: 60 degrees around their hinges and back, in 4 beats. The angle follows half a sine wave. The ball bounces off.
- They are in the way of the camera while they are less than 10.9 degrees aside. So a hit clears the way from about 0.15 s to 2.35 s after it, and then they block again.
- The second hit breaks all of them, whether they swing or hang still. The ball flies on with 60% of its speed.
- A crash into rods costs the same as with glass and breaks them.

## Multiple balls per throw

Extra balls spread evenly on a circle 0.25 m around the aimed line, so a higher streak covers a wider area. One throw is one sound.
