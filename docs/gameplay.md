# Gameplay rules

## Loop

1. The camera falls down the centre of the shaft at the room's speed. The player cannot steer.
2. A tap throws one ball towards that point.
3. Balls break glass and gems. Gems give balls back.
4. Hitting unbroken glass costs balls and ends the streak.
5. The run ends when the count is 0 and no thrown ball is still moving. Score is depth in metres.

## Events

| Event | Effect |
| --- | --- |
| Start of run | 30 balls |
| Throw | -1 ball, whatever the streak level |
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
| Crash | The pane shatters and the fall continues. No second crash counts for 1 s |
| Gem missed | It leaves the top of the screen unbroken |
| Several balls hit one gem | It pays once and adds 1 to the streak |
| Power-up collected while holding one | The new one replaces the old one |
| Power-up active at the end of a room | It carries into the next room |
| Rain active with 0 balls | The player can throw. The run ends when Rain ends, unless the count is above 0 |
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
  "paneHits": { "thick": 2, "heart": 4 },
  "gapPane": { "distance": 0.55, "size": 0.3 },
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

## Glass breaking

- Every pane is made of 12 to 24 ready-cut shards. One of 4 patterns is chosen from the seed and rotated.
- A hit releases every shard that touches a 0.9 m circle around the hit point.
- Shards with no remaining path to the rim fall as well. The list of neighbours comes from the asset data.
- When the camera reaches the pane, it is a crash if any remaining shard overlaps the 0.6 m circle at the centre.
- Thick glass: the first hit only cracks it, the second breaks it. The Heart pane needs four hits.
- A ball that breaks glass keeps 60% of its speed and can hit something else.
- Gap glass: a ball flies through the opening if the whole ball fits. It then breaks nothing and keeps its speed. If any part of it touches the edge, that is a hit where it touches the glass. Everywhere else the pane breaks at the first hit, like flat glass.
- The edge of the opening is that of the shards, also while the pane is whole. A ball falling straight down fits if its middle is within 0.71 m of the middle of the opening, and never from 0.78 m on. In between it depends on the pattern, because the sides there are straight. A slanted ball needs a little more room.
- The opening never reaches the 0.6 m circle of the camera, so a gap pane with an unbroken middle is a crash.
- A gap pane is turned so that its opening is where the level file says. The seed chooses only its pattern.

## Multiple balls per throw

Extra balls spread evenly on a circle 0.25 m around the aimed line, so a higher streak covers a wider area. One throw is one sound.
