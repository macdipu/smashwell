# Decisions

Add new entries at the top of the log. Never delete one. If a decision changes, add a new entry that says so.

## Open questions for the owner

Agents use the default until the owner answers.

| # | Question | Default until answered |
| --- | --- | --- |
| Q1 | Which phone is the lowest-spec test device? | Answered 2026-12-23: Xiaomi 2201117TG (Snapdragon 680, Android 13) |
| Q2 | Are rewarded ads allowed in version 1? | Built, but turned off |
| Q3 | English only, or English and Bengali? | English, with all text in the translation file |
| Q4 | If script-made sound fails the fun test, are licensed sounds allowed? | No |
| Q5 | Which analytics and crash reporting service? | Local file only |
| Q6 | All 12 worlds at launch, or 6 first and 6 in an update? | All 12, built in order |
| Q7 | Is there a target release date? | None |
| Q8 | Has the name Smashwell been cleared? | No. Do not publish |
| Q9 | Should the minimum be Android 10 (API 29)? Release builds cannot run flame_3d below it | Answered 2026-12-23: yes |

## Log

| Date | Decision | Reason |
| --- | --- | --- |
| 2026-12-26 | Settles the open points of T029c for obstacles. The frame of a rotating pane hangs around the axis and does not turn, its open side towards the strip without glass, and the glass swings over it. Landmarks and props stay 4.0 m from the axis, clear of the rim (3.45 m) and the iris blades (3.49 m). A door has a frame below it, and props in the way of its halves are hidden. Rods have a frame at their height. Of linked panes only the first has a frame | This replaces the proposal of T035a to hang the frame at the pane. Nothing touches, and frames stay in one line |
| 2026-12-26 | Heart glass is clear enough in the colours of w12: edge 0.354, ball in front of it 0.260. Measured with the kit of w02, so repeat it with the kit of w12 | Only the kit of w02 exists |
| 2026-12-26 | Gap and rotating panes share one ring code. In the walled well a gap pane still has no ring | Two codes did the same, and the default game must not change |
| 2026-12-26 | Contrast in open worlds is measured at 1080 pixels across. At 360 only the edge of flat glass is short, 0.2496 of 0.25 | The app draws at full screen size. If `renderScale` is ever lowered, measure again |
| 2026-12-26 | In open worlds the ball mirrors haze mixed 75% towards white. Its lowest contrast went from 0.222 to 0.257 | It was at its limit of 0.22, and failed at 360 pixels |
| 2026-12-26 | The bark of w02 is #564A34. This closes the open point in the row on `kitColours`. The picture of Home was built and approved again | The edge of glass in front of #3A3526 was under its limit. Margins are thin: 0.255 of 0.25 for that edge, and 0.3485 of 0.35 behind the buttons of Home |
| 2026-12-26 | A run waits under haze for the kit of its world, up to 10 s in the first run of the app and 0.7 s later. A kit that fails or is late leaves its world walled for that whole run | A world never appears empty and never changes in the middle of a run. Play again must work within 1 s |
| 2026-12-26 | The kit of the world in which runs begin stays in memory after the run. With the two near the camera that makes three at most | Play again finds it without reading. The kit of w02 is 269 kB |
| 2026-12-26 | Worlds 13 to 24 and Endless are walled wells in their own colours until they have a kit. Endless goes through the looks of all 24 worlds until T029d | They crashed before |
| 2026-12-26 | Open worlds stay off (`KitLibrary.made` is empty) until the app plays rooms from `RunRooms` (T022c) | `RoomRuns` repeats world 1, so the renderer would show a border that is none |
| 2026-12-26 | The own colours of a kit are in `style.json` as `kitColours`: three for the ground and three for what is near. Open: the brown of the bark in w02, #3A3526, is an estimate and slightly too dark for the edge of glass in front of it (0.245, limit 0.25). T029c settles it | A GLB holds only the first of the three colours. The surviving models had lost the others |
| 2026-12-26 | In the picture of Home every pixel behind the buttons is at most 0.35 light. Behind the name 0.2% of the pixels may be stars, up to 0.5 | Bright fireflies had passed behind the buttons. Faint stars do not hurt the name |
| 2026-12-26 | A frame ends 3.505 m from the middle. What holds it goes on to at least 4 m and crosses that space on at most 10% of the way around. At all distances together a frame covers at most two thirds | The 0.5 m were not checked, and a ring further out would have made a tube again |
| 2026-12-26 | Frosted glass stays at 85% in `style.json`, and the shader of the game raises it to 98%. The table in `docs/style.md` now says 85% | The table disagreed with `style.json` and failed a test. A change to 98% was made and taken back, because the shader would have raised that too |
| 2026-12-26 | T022, T024a (w02 only) and T029c with T026a are made again from the specs, the handoff notes and the finished models of Moss Valley. If the old branches turn up, they are compared and not merged blindly | They never reached GitHub, and the owner asked for the work to be redone. Gate 2 has still not passed |
| 2026-12-25 | Open, the owner decides, best together with the ball budget: from about world 11 on, a tap right on a gem far from the axis misses it, because the ball flies straight on the screen while the gem moves outwards. At 12 m/s this begins 2.0 m from the axis. Taps on the middle of gems that stand still hit 100% in world 11, 91% in 12, 74% in 18 and 54% in 24, from 14 m | It breaks "A tap throws one ball towards that point". If the ball flies along the tapped line at 30 m/s plus the fall speed, every such gem is hit, but the surplus grows, in world 12 from +13.6 to +26.1 balls a room. Proposal: one trial of this together with fewer balls from gems |
| 2026-12-25 | Endless is one world for the rules. Its look follows from the seed of the run and the number of the room | `RoomRuns.seedOf` and `RunRooms.seed` give it, so `GameState` needs no seed. T029d must pass it on |
| 2026-12-25 | Rooms are built one try per frame with `RunRooms.prepare()`, two rooms ahead. The rooms do not depend on when that happens | A whole room took up to 48 ms on this PC, too long for a frame |
| 2026-12-25 | A run can begin in a later world, for tests. Its depth then counts from 0 | Rooms of worlds 1 and 2 are on a missing branch |
| 2026-12-25 | World 13 has four segments of its own, with weight 45 for frost first and 10 for the gap first | Its room 1 failed in 70% of runs. More weight for those with the gap first crowds world 23 |
| 2026-12-25 | The simulated player aims ahead from world 13 on. Its numbers there do not compare exactly with those of worlds 3 to 12 | Without it, no aim reaches 70% of gems in world 24 |
| 2026-12-25 | 10,000 rooms of worlds 13 to 24 and Endless are tested only with `--run-skipped`. Each normal run tests 300 of each world and 1,000 of Endless | Test time |
| 2026-12-25 | Open: room 1 of worlds 14, 19 and 22 begins with `w10_wind_alone` in about 80% of runs, and worlds 13 to 24 use nearly the same segments | Few segments show an obstacle alone. More of them would help, and the look must tell these worlds apart |
| 2026-12-25 | Open, judge in play: in Endless one gem in six is behind frost or a door and in sight for 1 s in the middle, and 2% of those not at all unless the cover is broken early | No rule covers gems behind something |
| 2026-12-25 | The leads are bassoon (w08), felt piano (w09), fiddle (w10), steel pan (w11), choir (w12), and electric piano with clarinet (Endless) | None is used before or kept free for worlds 13 to 24 |
| 2026-12-25 | The loop of Endless has no climax, few phrases of the lead and a piano rhythm that comes back after 5 bars | It is heard the longest |
| 2026-12-25 | Bassoon, choir, damped and rough strings have weaker partials that sound like B and F sharp, and the clarinet of Endless has little echo | The check refused them: these partials, or an echo that cancelled the note, made a tone out of the scale stand out |
| 2026-12-25 | Open, judge by ear: `music_w09` may sound muddy, the held low note in bars 11 and 12 of `music_w08` may pass for a stuck sound, and Endless is about 4 dB quieter than w07 on a small speaker | Measured by `asset-checker`. If needed, raise or thin the left hand in w09 |
| 2026-12-25 | Open, judge by ear: w10 (bars 5 to 7) and w05 (bars 17 and 18) share a phrase of 10 notes | Instruments differ. Changing two notes in w10 would remove it |
| 2026-12-25 | Frosted glass is drawn about 98% opaque, not 85% | An iris below it could be read at 85%, and it must hide what comes next |
| 2026-12-25 | The Heart pane shows one line for each hit that it still takes: its rim and 3 rings. The innermost goes first | The same language as thick glass |
| 2026-12-25 | Linked panes are joined by 4 upright strips near the rim, and each pane has 4 broad marks where they meet it, all in the colour of the opening rings of that world | A line on the axis is a dot from above, and in most groups the strips are only a few pixels long. The marks can be seen from 24 m |
| 2026-12-25 | Wind is shown by pale streaks that drift at 4 m/s the way it blows, one for each 0.5 m, also with reduced motion | The player must know where the wind blows. A still picture shows the line but hardly the way |
| 2026-12-25 | If a broken group of linked panes has more than 60 shards, each pane throws the same share, and only the first panes throw glints | It stays inside the pools, and every pane is seen to break |
| 2026-12-25 | Up to 48 whole panes, 12 irises and 12 groups of linked panes can be drawn within 64 m | Rooms of worlds 11 and 12 reach 17 whole panes, one more than before could be drawn |
| 2026-12-25 | Open, check on the phone: warm-up draws doubled to about 1,560, and loading takes about 0.4 s more on this PC | A cheap phone takes longer |
| 2026-12-25 | Open, judge in play: whether the shards of 4 linked panes breaking at once hide the way for too long, and whether 3 lines of the Heart pane can be read among its cracks | Seen only in still pictures |
| 2026-12-25 | Open, settle in T029c: iris blades that reach 0.49 m past the shaft, the marks of linked panes beside the frames, and the contrast of the Heart glass in the open w12 | There are no open worlds on `main` |
| 2026-12-25 | T038 starts while T037 is open, because only the ball budget of T037 waits for the owner. It also makes the safe rooms of worlds 13 to 24, which no task had | These worlds use the segments of worlds 1 to 12 and have none of their own |
| 2026-12-25 | Open, the owner decides: rooms of worlds 7 to 12 leave the unsteady simulated player with +7.3, +8.9, +10.6, +8.8, +12.5 and +13.2 balls a room more than the budget, and the exact one with +12.0 to +16.6 | One ball breaks several panes, most of all thick and linked ones. When a ball almost stops at its first break, the surplus is -2.9 to +1.6. The numbers were checked in the review |
| 2026-12-25 | Open, the owner decides, and it replaces the proposal to correct only the table: a player who just meets the budget never runs out of balls, because the budget itself gives about 8 balls a room. From world 7 with 30 balls and over 36 rooms, no run ended with 50% of gems hit and every pane tried. With 20% of obstacles ignored 26 of 40 ended, after 11 rooms in the middle | A correct table makes the test pass, but runs still do not end. Only fewer balls or a rule for balls that break several panes changes that |
| 2026-12-25 | Open: the Heart pane has lost at least one of its four hits to balls thrown at panes above it in about 85% of runs, and needs no throw of its own in 16 to 26% | The end of world 12 is weaker than planned. A door above helps, a full fix needs a rule |
| 2026-12-25 | Room 1 of world 9 needs no builder rule: all 1,667 rooms measured have a circling gem, and 94% have four or more. A test checks it | The segments of world 9 bring enough of them |
| 2026-12-25 | The simulated player throws from 12 m, or from 12/7 s ahead in worlds faster than 7 m/s. It breaks each iris, breaks the first pane of a linked group, throws nothing through frosted glass and throws four times a second at the Heart pane | In fast worlds 12 m left too little time for thick panes. Worlds 3 to 6 do not change |
| 2026-12-25 | Segments of worlds 7 to 12 have greater weights the later the world. `w05_thick_after_door` and `w06_rods_after_door` cannot appear from world 7 on | Older segments would crowd out the new element. The door hides what is behind it for too long at that speed |
| 2026-12-25 | Open: 14 to 17% of iris panes meet the camera within 0.1 s of opening or closing | The place of a segment in its room is random. The player can still break the pane. Avoiding it needs a check in the builder |
| 2026-12-25 | The strongest attacks of a bar of music must be on beat 1. Four bars with attacks less than half as strong as usual are not checked by themselves | A loop that is one beat late fits the grid, but not the moving panes. The clearing in w02 has no beat |
| 2026-12-25 | The third and fifth partial of a louder note of the scale do not count as wrong notes | Every string has them, such as B over E |
| 2026-12-25 | Clicks, gaps and crackle are measured round the whole loop. What the rules still miss is listed in `docs/audio.md` | Clicks near the loop point, and clicks that hide each other, passed the first version |
| 2026-12-25 | The leads of worlds 3 to 7 are concertina, vibes, lute, theremin and dulcimer | The lead tones listed for worlds 13 to 24 stay free |
| 2026-12-25 | Open, judge by ear: the first 4 bars of `music_w03` are quiet on a small speaker (-26.3 LUFS, against -22.7 for w01), and the sound of a throw can be lost at the loudest moments, most of all in w07 | Measured by `asset-checker`. Nobody has listened to any loop |
| 2026-12-25 | Whole thick glass has a second white line, 0.45 m inside its rim. It goes when the glass is cracked | One line for each hit that it takes. It can be seen at 38 m and needs no change of the shader |
| 2026-12-25 | The ring at the opening of a rotating pane has the colour of `gap_ring` and shows only while the pane is whole | A ring could float where glass has fallen. The remains have white edges |
| 2026-12-25 | Proposal for T029c: in open worlds, the frame of a rotating pane hangs at the `x` and `z` of the pane and does not turn. Landmarks stay clear of it up to 3.95 m on that side | The middle of the pane never moves. A frame of 0.5 m also covers the strip without glass. T029c draws rings on gap panes too: keep one of the two ring codes |
| 2026-12-25 | In the walled well, the wall hides the part of a rotating pane beyond 3 m, and the strip without glass stays open | The well has no frames, and pictures show it clearly enough. The cut edge looks ragged |
| 2026-12-25 | Door halves are solid until they are 1.2 m out, then fade, and are gone at 3 m. A ball can still bounce off a half that has nearly faded | The way is free for the camera at 0.6 m, so it cannot cause a crash |
| 2026-12-25 | Broken rods and door halves have their own pool of 8 pieces beside the 60 shards | `FlyingShards` needs a pane, and they are not shards |
| 2026-12-25 | At most 4 doors, 8 sets of rods and 16 whole panes (48 since T035b) are drawn within 64 m. More are reported as an error, and the farthest are left out. Measure it again for each new set of segments | The rooms of worlds 3 to 6 reach 3, 6 and 10. No rule limits rods |
| 2026-12-25 | Open, check on the phone: load time, memory and frame rate with 13 more models and 8 more shard files | On this PC they add about 60 ms once |
| 2026-12-25 | T037 starts while T036 is still open, because only the ball budget of T036 waits for the owner. The segments of worlds 7 to 12 are measured in the same way and change no balance value | The rooms of T036 are reviewed and on `main` |
| 2026-12-25 | Open, the owner decides: rooms of worlds 3 to 6 leave the simulated player with more balls than the budget. Perfect throws give +7.4, +5.2, +8.0 and +8.4 a room, unsteady ones +3.9, +1.1, +3.8 and +3.8, and the limit is 2 | One ball often breaks several panes, and the budget counts one throw for each. Same cause as in T022. Proposal: keep the numbers, correct the table, decide after real players |
| 2026-12-25 | Two simulated players measure the budget. The exact one throws perfectly and misses 30% of gems on purpose. The unsteady one aims slightly wrong, just enough to hit 70% of gems, and is the better guide | `docs/testing.md` does not say how the player misses, and it changes the result by about 4 balls. The aim errors were found by trying, from 12 m, for these segments only |
| 2026-12-25 | Both simulated players break rotating panes instead of waiting, and ignore power-ups. In a calm room gems count 1.25 times and panes half | The budget counts a throw for each pane and has no power-ups |
| 2026-12-25 | All segments named w03 have `minWorld` 3, also the 21 that need no obstacle of world 3 | Otherwise they change the rooms of worlds 1 and 2, which T022 has measured |
| 2026-12-25 | Open, settle when T022 is merged: its segments also enter worlds 3 to 6, so `game_rooms_test.dart` must cover worlds 1 to 6, and both budget tests must be repeated | More segments change rooms and numbers |
| 2026-12-25 | Open: only 3 segments can open room 1 in world 4 and 4 in world 5, and world 3 often repeats `w03_turn_alone` (83% of rooms) | Enough segments contain the new obstacle, but few show it alone. More of them give more variety |
| 2026-12-25 | T035a, T036 and T039b start before gate 3 and without the branches of T022 and T029c. T035a draws obstacles in new files with few changes to shared ones. T036 makes only files for worlds 3 to 6 | The owner asked again for more parallel work. T029c changes the same scene, so it must stay easy to merge |
| 2026-12-25 | The music of worlds 3 to 7 is made before the owner has listened to that of worlds 1 and 2, and may have to change after that. Open kits still wait for a yes to the look of Moss Valley | Loops are quick to make again from scripts, kits are not, and the kit script is on a missing branch |
| 2026-12-25 | Every button with a word, switch and row plays the tap. The arrow and Android back play back. The shared controls do it, not the screens | A new screen has its sounds without extra code |
| 2026-12-25 | No menu sound in a run: the pause button and Android back are silent there. Android's own touch click is off on every control, and `MenuSounds` tells TalkBack of the press instead | Nothing in play may sound like a throw, and the click ignored our Sound switch |
| 2026-12-25 | The Sound switch is heard when it goes on, not when it goes off | It confirms the change |
| 2026-12-25 | A pause still ends all sounds of the run, but the output stays awake for the panel, as on Home. Its battery use is not measured | The buttons of Paused must be heard |
| 2026-12-25 | A pause does not give up the audio focus. During a short interruption the panel stays silent until it is over | Asking again would cut off an assistant that speaks |
| 2026-12-25 | The new record plays once, when Game over appears. It is lost if another app is in front then, and fades out in 50 ms when a run starts | A late fanfare would make no sense, and a run has no menu sound |
| 2026-12-25 | Tap and back are the first to give way when 8 sounds play. A new record ranks with power-ups, below a crash | The game matters more than the menu |
| 2026-12-25 | Open, check on the slowest phone: once, on a freshly started emulator, 5 of the 21 later sound files missed the limit of 10 s and stayed silent. The log then says `Sounds not loaded` | Seen in T039d. An earlier emulator run loaded all of them |
| 2026-12-25 | Iris and linked glass look like plain glass. The blades and the glowing line tell them apart | `docs/style.md` had no look for them, and a new tint would hide what is below |
| 2026-12-25 | Heart glass is #FFC2C3 at 40%, with a bevel as wide as one of its 4 layers, 0.06 m | It is the main light of world 12, and gives the boldest edges of all glass |
| 2026-12-25 | A whole iris pane may have 300 triangles. Its blades have their origin in the middle of the pane, and the rim side that nobody sees is left out | It has 280, and a gap pane has 416 |
| 2026-12-25 | Only gap panes may have a crack that ends beside a corner of the rim | Only gap pattern 4 needs it |
| 2026-12-25 | A hit beside the axis may clear the way up to 0.15 less often on a closed iris than on flat glass, and never from more than 0.9 m away | No spec asks for a number. The largest difference in the first files is 0.121, and up to 0.3 m every hit clears the way |
| 2026-12-25 | Settled in T035b, see above: how to show the number of cracked layers of the Heart pane, and the line between linked panes, which must be seen from above | The files cannot show either |
| 2026-12-25 | Open, judge in play: the last hit on the Heart pane clears the way less often than on flat glass, for example 54% against 80% at 0.475 m beside the axis | It costs four hits and ends world 12 |
| 2026-12-25 | Open, judge in play: breaking an iris just before it opens leaves glass in the way if the hit is 0.6 m or more beside the axis, so waiting is better | It follows from the rule that a broken iris stops moving |
| 2026-12-25 | T033b starts before gate 3, like T033a and T033c. Gates 2 and 3 have not passed | The owner asked for more work in parallel, and T032 fixes the shapes |
| 2026-12-25 | An iris pane has 8 blades that slide without turning. It is open on beats 3 and 4 of each 4, counted from the start of the run, and it stops when it first breaks. At the exact start and end of these beats its sides touch the camera, which is a crash | No gaps between blades, the same clock as rotating panes, and any touch is a crash |
| 2026-12-25 | Level designers keep 0.1 s from the edges of the open beats of an iris | At the edge itself the camera crashes |
| 2026-12-25 | An iris file with blades 22.5 degrees off can look right to the game, so the asset script or `check.py` tests the angles | The JSON has no field for blades |
| 2026-12-25 | Linked panes and iris panes are as thick as flat glass. The Heart pane is 0.24 m, four layers of 0.06 m | No spec gave a thickness; one layer for each hit |
| 2026-12-25 | An explosion of Burst is one of the four hits of the Heart pane, unlike thick glass | It is the end of world 12, and Burst would skip it |
| 2026-12-25 | A break shatters all panes of a linked group completely, and a crash into it costs once | "Break one, all shatter" |
| 2026-12-25 | A linked group is one obstacle at its first pane, also behind a frosted pane, and no other obstacle is between its panes | Breaking the first is enough |
| 2026-12-25 | Wind speeds balls up sideways by 15 m/s² and moves nothing else. It also blows on balls just above the camera | Works like gravity, and every place can still be hit |
| 2026-12-25 | Circling gems are `circlingGem` in the files, turn once in 8 beats and keep 1.05 m from other things | They can never pass through glass or a button |
| 2026-12-25 | Balls are swept against the movement of circling gems. All other moving things stand still for a step | A gem can be faster than a slow ball and would pass through it |
| 2026-12-25 | Wind, linked and iris panes, circling gems and the Heart pane have the fields in `docs/levels.md`. This replaces "only `y`" for wind and linked panes | T032 gave them rules |
| 2026-12-25 | Settled in T037, see above: the builder does not ask for circling gems, so room 1 of world 9 may have none | They are gems, and room 1 shows only obstacles |
| 2026-12-25 | Open, judge in play: wind that presses a ball to the wall soon stops it, because each bounce keeps 40% of its speed | It follows from the rule for bounces |
| 2026-12-25 | T039d starts before gate 3, like T032 and T033c. Gates 2 and 3 have not passed | The owner asked for more work in parallel, and the sounds and screens exist |
| 2026-12-25 | `run_end` has the world and room, and `crash` names the obstacle as the level files do. The version of the events is 2 | Shows which room ends the most runs. Later obstacles need no change |
| 2026-12-25 | A run whose app is killed has a `run_start` and no `run_end`. Leaving the app and coming back sends nothing | Nothing can be written reliably at a kill |
| 2026-12-25 | The run number is `runs` in the save, one for the phone. The save version stays 3. Numbers can repeat if the save cannot be read, or after the gate 2 build has written it | An older save simply lacks it |
| 2026-12-25 | One `perf_sample` for each run, just before `run_end`, without pauses and without the frames whose times are not in yet (up to 1 s) | No timer, and nothing is lost when the app is left after the end |
| 2026-12-25 | The phone model is `Build.MODEL` only | The same for every phone of that kind, and needs no permission |
| 2026-12-25 | `data_extraction_rules.xml` excludes everything from cloud backup and from a transfer to a new phone. Checked in the APK, not with a real transfer | From Android 12, `allowBackup="false"` does not stop such a transfer on every phone, and the privacy text promises it |
| 2026-12-25 | Open, look at it in T053: transfer to iOS (Android 16 QPR2) has no rule | A rule needs the IDs of an iOS app, and there is none |
| 2026-12-25 | `RunLog` counted a pause as a slow frame when the first frame after it got no times. Fixed. Frame rates logged before this for runs with pauses may be too low | Seen on the emulator: lowest 0 where 57 was right |
| 2026-12-25 | `RunLog` and `FrameRates` measure the same thing apart for now | Sharing them is a later task |
| 2026-12-25 | Open: a release build has no way to export `analytics.jsonl` | Needed if gate 3 is to use it |
| 2026-12-25 | Open, settle in T050: `run_end` must wait until the offer to continue is over | It is now sent at `RunEnded`, and nothing after it counts |
| 2026-12-25 | Door, button and rods look the same in every world. Their colours are in `mechanical` in `style.json`: door #717D8B, rods #95A0AE, sign in the button #F2F5F8 | No spec gave colours. Steel keeps glass and what is to be hit brightest |
| 2026-12-25 | A door is a large area behind other things, so its colour keeps the `openWorlds.standOut` distances from glass, ball, gems and power-ups, and the loader checks it. Near a large light its rim and grooves show it | The first, lighter steel failed the review |
| 2026-12-25 | When the button is hit, its glass and sign vanish with glints and no shards. Broken rods and a crashed door have no models of their own: the whole parts fly off | The asset list has none, and balls fly through afterwards |
| 2026-12-25 | Door, button and rods have at most 800 triangles each | The rule for props |
| 2026-12-25 | `powerUpRadiusM` is in `sharedSizes`. This settles the open entry | It is checked against the balance |
| 2026-12-25 | No spike of Burst is within 60 degrees of pointing at the camera, seen from straight above, also when rocked by 0.6 rad | It would look like a hole |
| 2026-12-25 | Open, judge in play: a ball can hit Rain up to 0.24 m beside its visible shape, measured from its middle. The Feather has up to 0.39 m | One hit size for all power-ups |
| 2026-12-25 | Settled for the walled well by T035a, open for T029c in open worlds: how the halves of an opening door avoid frames and landmarks between 3 and 6 m, and whether the door is clear enough in w04, where doors are new and its colour is only 0.055 from the nearest large area | Seen only in Blender previews |
| 2026-12-25 | Music plays only while a run goes on. Home, Settings, Paused, the countdown and Game over have none of their own. A run that ends by the rules fades out in 2 s. Pausing, giving up, a breakdown or leaving the app is silent at once | One rule, and the end of a run is heard |
| 2026-12-25 | The first beat is the first step of a run, in every world. After a pause, music goes on where the run is | Moving panes keep to the beat |
| 2026-12-25 | If another app plays music when ours would start, or takes the sound for good, ours stays silent until the next start. The effects go on. A call only mutes the music. Effects and music share one audio focus request | The player's own music comes first |
| 2026-12-25 | A world without a loop uses that of the last world before it that has one. Endless uses its own loop, or else that of the highest world | Worlds can be added before their music |
| 2026-12-25 | The loop of a new world loads on entering the world, not in room 5. The old loop plays until all of the new one is ready, also after a pause | No silence between worlds |
| 2026-12-25 | A loop is decoded whole into memory, 11.5 MB. Two are held only while the world changes or the last one fades out. Switching Music off frees it and stops a load | A join without a gap needs the decoded sound |
| 2026-12-25 | The first loop plays while it is decoded, from 2 s ahead of the run. Its first 5 s decode at normal priority, the rest in the background | Decoding all of it first takes 12 to 20 s on the emulator |
| 2026-12-25 | Up to 0.1 s of missing or extra frames is accepted, with a warning in the log. On a phone the loop counts as free of gaps only if the log shows 2880000 frames | Decoders differ between phones |
| 2026-12-25 | Open, judge by ear on a phone: music starts at -12 dB, set in `MusicService.level` | Nobody has listened to it in the game |
| 2026-12-25 | The Music switch is saved as `settings.music`, on by default, and the save version stays 3. Paused shows Music, Sound and Vibration in a row, with On or Off below each | An older save simply lacks the value |
| 2026-12-25 | Screens send a change of the settings, not a whole `Settings` | Two switches in one frame both count |
| 2026-12-25 | Calm rooms (-4 dB) wait for the real rooms: `main.dart` must then give `MusicService` an `isCalm` | The app plays one test room |
| 2026-12-25 | T025b is ticked with its measurements from an emulator. The check on a phone stays open, with its steps in `docs/testing.md` | No phone test has been done, and later tasks do not depend on it |
| 2026-12-25 | T032 starts before gate 3, like T031 and T033a. Gates 2 and 3 have not passed | The owner asked for more work in parallel, and the models of worlds 7 to 12 (T033b) need the shapes from these rules |
| 2026-12-25 | During Burst a ball explodes at the first glass it hits, a pane or a door button, and is gone. Whether Burst is active at the hit decides, not at the throw | It needs no state for each ball |
| 2026-12-25 | An explosion clears all glass within 1.5 m of the touch point, also through other panes. Thick glass breaks at once, and door buttons break from a distance. Gems, power-ups, doors and rods are not affected | The spec says "clear glass" |
| 2026-12-25 | `BallExploded` is a new event, sent before the events of what it cleared | Drawing and sound need the point, and two can come in one step |
| 2026-12-25 | When Rain ends with 0 balls, balls still in the air are waited for. A free throw never decides `endReason` | It is the rule for the last ball |
| 2026-12-25 | Open, judge in play: using Feather or Burst during Rain with 0 balls and none in the air ends the run | It follows the rules as written, but the player may not expect it |
| 2026-12-25 | Rooms must be fair and match their budget without power-ups | The checker does not know power-ups |
| 2026-12-25 | T033c starts before gate 3, like T031 and T033a. Gates 2 and 3 have not passed | The owner asked for more work in parallel, and the rules of door, button, rods, Burst and Rain fix the shapes |
| 2026-12-25 | In every pane file the bevel starts at height 0. Thick glass runs from -0.12 to +0.03 m, with a bevel of 0.03 m. This settles the entry for T033a | The shader takes the edge band from the height of the corners. Shards spin 0.045 m above their middle, which is not seen |
| 2026-12-25 | Patterns 2 to 4 of rotating panes have their own makers, and the daggers of the burst point outwards from the opening. "Smaller near the middle" there compares shards nearer to the opening with those nearer to the rim | The middle of the pane has no glass |
| 2026-12-25 | Frosted panes have the shape of flat ones, with their own break seeds. Cracked thick glass has no model: its shards are shown in place | The look of frosted glass comes from the style and the shader, and the renderer already shows cracked panes this way |
| 2026-12-25 | A hit beside the axis may clear the way up to 0.10 less often on a rotating pane than on a gap pane | No spec asks for a number. The largest difference in the first files is 0.096, at 0.6 m, and up to 0.29 m every hit clears the way |
| 2026-12-25 | Settled in T035a by a second line: whole thick glass looks almost like flat glass from above, so the renderer needs a cue, such as a stronger or double rim line | 0.15 m of thickness cannot be seen from straight above |
| 2026-12-25 | Open, settle in T029c, with the proposal of T035a: the rim of a rotating pane swings out to 3.45 m, but frames start at 3.005 m and the world is kept only 3.3 m away | Found in the review of T033a |
| 2026-12-25 | Settled in T035b by drawing it about 98% opaque at every distance: frosted glass must not get clearer towards the middle. The shared glass formula cuts its opacity there from 85% to about 9% from 14 m on | It must hide the next obstacle until arrival |
| 2026-12-25 | T031 starts before gate 3, like T030, T033a and T039a. Gates 2 and 3 have not passed | The owner asked for more work in parallel, and the game needs both power-ups whatever the test players say |
| 2026-12-25 | A rotating pane hangs 0.45 m beside the axis and turns around its own middle, once in 4 beats. Its opening is over the axis on the third beat, counted from the start of the run, and it stops turning when it first breaks. This settles the open entry on how the player falls through it | Around the axis, no opening could ever line up |
| 2026-12-25 | Open, settle in T029c, with the proposal of T035a: a strip of up to 0.45 m on one side of a rotating pane has no glass, and the pane reaches 0.45 m past the play zone on the other | It follows from the pane beside the axis. How it looks beside the frames is not known |
| 2026-12-25 | The gap of a door reaches the width of the camera exactly at `levels.doorOpenSeconds`, 1 s after the hit | It keeps rule R6 as it was |
| 2026-12-25 | R1 counts a door as open from the last useful moment for its button. After a hit that late, the whole way at the next obstacle can come into view about 0.3 s later than R1 says. The checker stays as it is | It needs a hit at the last moment, and `docs/levels.md` says so |
| 2026-12-25 | Rods are 3 level bars that swing aside together by one fixed curve at the first hit, for 2.5 s, and break at the second. A file gives them `turn`. This replaces "only `y`" for rods | Upright rods can hardly be seen from above, and a fixed curve is the same in every run |
| 2026-12-25 | Every ball counts as a hit on thick glass, also two of one throw | It settles the note left for T030 |
| 2026-12-25 | Doors and rods are reported through the events of panes, with `obstacle` | No new event class, so sounds and displays go on working |
| 2026-12-25 | The sizes of door, button and rod are under `sharedSizes` in `style.json` | They are checked against the balance |
| 2026-12-25 | T033a starts before gate 3 too, once the review of T030 confirmed its shapes | The owner asked for other work in parallel |
| 2026-12-25 | Loudness of the new effects: cracks -22, streaks -17, power-ups and new record -18, heartbeat, tap and back -28 LUFS | They sit between the approved ones, and the heartbeat repeats |
| 2026-12-25 | Streak chords are one C major chord that climbs: C5 E5 G5, E5 G5 C6, G5 C6 E6. Power-ups and menu sounds also stay in tune, without the 6% change of pitch | They sound over the music and the gem chimes |
| 2026-12-25 | `check.py` measures flat tops with the fade taken out (at most 0.21, breaks 0.08, crashes 0.12), and the first 10 ms may be at most 6 dB below the loudest part | It closes two gaps. A sound clipped to two thirds of its height can still pass: a stricter limit rejects clean tones |
| 2026-12-25 | 17 of the 18 older effects differ in bytes when rebuilt on another computer, by -41 dB or less. This replaces "3 files, -44 dB" | Measured in T039a |
| 2026-12-25 | T030 and T039a start before gates 2 and 3, neither of which is passed. The other tasks of stage 4 still wait | The owner asked for other work in parallel, and the rest of stage 3 waits for three branches that are not on GitHub. Both are needed whatever players say |
| 2026-12-25 | `RoomEnded` is sent only for a room that was passed. The room in which a run ends has none | `RunEnded` names that room, and its balls at the end are always 0 |
| 2026-12-25 | The step that reaches the next room belongs to that room, with its throws, gems and crashes. A power-up used in it counts for the room before | One rule, the order of events, places every event and every ball in exactly one room |
| 2026-12-25 | Why a run ended is `endReason` in the state: what took the last balls. "Out of balls" does not mean that crashes played no part | A field on `RunEnded` would have changed existing tests |
| 2026-12-25 | A pause drops every touch that is down on the run. Such a finger uses no power-up and throws no ball when it lifts | It was meant for the moment before the pause |
| 2026-12-25 | Any loss of focus, also a notification shade, pauses the run. It goes on only after Resume and 3 s. This replaces "then continues at once" of 2026-12-23 | The pause screen exists now, and a run that goes on by itself costs balls |
| 2026-12-25 | A run left with Restart or Home counts for nothing: best depth, world reached and the replay counts stay as they were. Open for the owner: a record passed before leaving is lost | Only runs that end by the rules count |
| 2026-12-25 | Touches in the first 0.4 s of a run do nothing, so the second tap of a double tap on Play, Play again or Restart throws no ball. The power-up button also ignores a press begun within 0.4 s of appearing | A ball or a power-up is never lost by accident |
| 2026-12-25 | Android back: playing and the countdown go to Paused, Paused to the countdown, game over to Home (not in its first 0.8 s), and Home leaves the app. Repeated presses count only after 0.4 s without one. The 0.8 s after a run ends cannot be paused | Before, back at game over left the app |
| 2026-12-25 | Streak dots show the progress to the next level. They are hidden at streak 0 and all filled at the top level | The spec only names them |
| 2026-12-24 | Music loops are 48 kHz stereo Ogg Vorbis. The effects stay mono | Music gets width from stereo, and effects are short and many |
| 2026-12-24 | A loop file starts and ends in the middle of the same Vorbis block, made by `closed` in `lib/music.py`. Never save a loop again with another program. The player must restart its decoder on each loop, or loop decoded samples | An ordinary Vorbis file of w01 clicks at the join |
| 2026-12-24 | Limits of music loops: -16 LUFS within 1 dB, at most 760 kB, peak at most -1 dBFS also between samples, at most -20 dB above 2 kHz, and at least 8 dB unlike the other loops. The rest is in `lib/music.py` | `docs/audio.md` gives targets but no tolerances. Glass must be heard over the music |
| 2026-12-24 | Settled in T039c, where worlds 8 to 12 measured -23 dB or less: bright, full loops of later worlds may break the limit above 2 kHz | Test versions with brass or more drums measured -15.8 to -21.2 dB |
| 2026-12-24 | Rebuilt sounds may differ slightly from the committed files on another computer. Keep the committed ones, and compare bytes only on one computer | `sfx_break_01`, `sfx_break_02` and `sfx_crash_02` differ by -44 dB or less, also with the old code. The cause is not proven |
| 2026-12-24 | The jade gem is a pointed diamond of 0.90 x 0.59 m with 8 sides, not a regular octagon | From above, amber's cropped square looks almost like an octagon, so 30 m away only colour would tell them apart |
| 2026-12-24 | A broken gem has 8 pieces of at most 32 triangles, split along its facets, that together are exactly the whole gem. Objects are named like shards, each with its origin at its centre of volume. No JSON | Nothing jumps at the hit, a piece costs less than an average flying shard (44), and the rules break a gem as a whole |
| 2026-12-24 | The shape of the Feather is a feather with a bent quill and splits. This replaces "Leaf" in the style | Early versions looked like a leaf, not a power-up |
| 2026-12-24 | Open, judge in play: a ball can hit up to 0.18 m beside the visible jade, 0.24 m in a notch of the star and 0.39 m beside the narrow side of the Feather | The rules use a 0.45 m ball shape for all. It only helps the player |
| 2026-12-24 | Open, settle with the next power-up model: nothing notices if the size of power-ups in the scripts and `physics.powerUpRadius` drift apart. Add it to `sharedSizes` in `style.json` | The Feather uses the radius of gems, which is the same today |
| 2026-12-24 | The world reached is the world where the last finished run ended, even if an earlier run got deeper. It is saved as `worldReached`, 1 by default and 0 for Endless. A run that broke down does not change it. The counters follow the running world, and game over the world of its own run | Simple, and the save stays at version 3 |
| 2026-12-24 | The screens of Endless have the look of world 24 until T029d | Endless looks do not exist yet |
| 2026-12-24 | Pictures of Home are `assets/home/wNN_home_01.webp`, listed in `ScreenLook.worldsWithHomePicture`. Without one, the first landmark is drawn flat in code. For the first picture, also add `- assets/home/` to `pubspec.yaml` | No picture is approved yet, and a missing one must not break Home |
| 2026-12-24 | The glow of a world's name at a new best depth is at most 27%, and only for panels over the haze of game over | With pure white straight behind the panel its contrast would fall to 3.6 |
| 2026-12-24 | With reduced motion the world on Home stands still. Before, it only moved slower | `docs/ui.md` asks for it |
| 2026-12-24 | Worlds 13 to 24 have 20 to 24 panes, 7 to 9 of them thick, and a net of +7 down to +4. World 24 has +4 like world 12, so Endless stays as generous | More panes or a third star gem made up to 11% of some rooms impossible to build with the test segments. The speed makes these worlds harder |
| 2026-12-24 | Worlds 13 to 18 feature 2 obstacles and worlds 19 to 24 feature 3. Two worlds in a row share none, and no mix comes twice. They are in `docs/levels.md` | Variety, and each fits its place in `docs/style.md` |
| 2026-12-24 | Endless is 12 m/s from its first room. `endlessSpeedStep` stays in `balance.json` at 0.2 but does nothing while start and most are equal | It can speed up again by changing one number |
| 2026-12-24 | The safe room of Endless is for 360 m at 12 m/s and the budget of world 24. The one made in T022 must be checked and probably made again | Endless now comes after world 24 |
| 2026-12-24 | T024b and T025 start before gate 2. Gate 2 is still not passed | The owner asked for it |
| 2026-12-24 | A ball passes the opening of a gap pane only if it fits whole, and touching the edge is a hit. The edge is that of the shards, also on a whole pane | It does not move when the pane breaks |
| 2026-12-24 | A gap pane draws a random turn and ignores it, and has the look of flat glass. The 0.01 tolerance of its place is a constant, for rounding in level files only | Other panes in the room keep their look |
| 2026-12-24 | Open worlds: a glowing part is small up to 0.6 m on near things, 0.15 m on frames and 7.5 m on the ground. Near a gem's colour means under 0.125 in OKLab. Overlapping halos do not add up | The loader can check it. Halos that add up hid jade in w02 |
| 2026-12-24 | The surroundings of an open world may take 70 draw calls and 26 props in view, until measured on a phone. All together stays at 200 | 8 halos need 8 calls, because they cannot be batched safely |
| 2026-12-24 | Corner colours of open kits, `COLOR_0`: red is the shadow as before, green the light received from glowing things, blue the colour slot (0, 1/3, 2/3 for the own colours, 1 for the glowing one), alpha 1. Faces of different slots share no corner | The modeller and the renderer can work at the same time |
| 2026-12-24 | In play, large glowing areas such as rivers and caps are at most 0.50 light in OKLCH, and spots, lines, rims and points at most 0.80. A light whose colour is near a gem's stays at 0.50. Every text lies on a dark fill | With 0.50 for all, the engine's pictures lost the look the owner chose, and gems and glass were hardly clearer (T026c) |
| 2026-12-24 | No blur or bloom. Glow is a surface colour, baked light or a halo. Halos add 0.5 to 0.8 of their light. First guess: at most 8, covering 40% of the picture together, none around frames nearer than 12 m | Covered area costs time, strength does not. Must be measured on the lowest-spec phone |
| 2026-12-24 | The opening of a gap pane has a thin glowing ring, which nothing else in a world looks like | It read clearly in the engine at every distance, and glass in the dark is too clear to show the opening alone |
| 2026-12-24 | Pieces of open worlds come from pools: place, turn and model follow from the piece number. Every world uses the same spacing | Nothing jumps at a world border (T026c) |
| 2026-12-24 | w02 is called Moss Valley and w04 Tide Lights | "Shaft" and "pipe" do not fit open places |
| 2026-12-24 | Open, judge in play: balls still bounce off an invisible wall at 3 m. Advice from T026c: let them fly on and fade outside the ring, with the ball budget checked again | It may look odd in an open place, but without the bounce 37 to 48% of the pane hits of those throws are lost |
| 2026-12-24 | Gap panes have one opening: radius 0.3 and distance 0.55 from the axis, as shares of the shaft radius, in any direction. Balls pass through it, the camera does not | One whole model and 4 breaks fit every gap pane. `docs/levels.md` already asks the player to break the middle |
| 2026-12-24 | Open, settle before the rotating pane is made: how the player falls through it. The opening of the gap pane never reaches the middle when it turns | It needs another opening or another rule |
| 2026-12-24 | A whole gap pane may have 420 triangles instead of 220 | The bevel and inner side of the opening need 202. The totals per frame must be counted again for open worlds |
| 2026-12-24 | Using a power-up while one is active ends the first, and their times do not add up. One collected meanwhile waits in the hand. A tap with nothing held is forgotten | Simple, and no use by accident |
| 2026-12-24 | A power-up has a hit radius of 0.45 m, from the balance, and lies wholly inside the shaft | Same as gems |
| 2026-12-24 | No `PowerUpEnded` is sent if the run ends during a Feather. If a Feather leaves a room in the middle of a step, the rest of the step counts in the next room | Displays and sounds listen to `RunEnded` as well. No time is lost |
| 2026-12-24 | Design direction B, "Light in the dark", replaces A for all 24 worlds: open places in the dark, lit by things that glow, and thin glowing buttons | The owner preferred B after seeing both at full size |
| 2026-12-24 | Design direction A, "Living places": bright, warm miniature worlds in the open, and buttons made of what the world is made of. It holds for all 24 worlds | The owner chose it from three directions shown as pictures |
| 2026-12-24 | The worlds become open places with a far view instead of a closed round shaft. The play zone and the round panes stay. The rules for walls in `docs/assets.md` hold only until the new design is chosen, and the wall kit of world 2 is stopped | Owner's decision: no pipe or cylinder as the background |
| 2026-12-24 | T023 starts before gate 2 too, after the owner said to move on. Gate 2 is still not passed | It does not depend on the look, which is being redone |
| 2026-12-24 | Each room has its own stream of random numbers, from the run seed, the world and the room. At most 63 worlds | A room does not depend on which rooms were built before |
| 2026-12-24 | No door stands in the first 4 s of a room | Doors are then 4 s apart across rooms, and neither room has to know the other |
| 2026-12-24 | R4 counts within one room. The same segment may end one room and begin the next | Otherwise rooms would depend on each other. At least 3 s of empty shaft lie between |
| 2026-12-24 | Room 1 has the new obstacle 4 or 5 times. With a featured mix, each of its obstacles comes first alone, then the mix at least 3 more times | `docs/levels.md` asks for once alone and 3 or 4 more |
| 2026-12-24 | Room 5 has at least 60% of its panes in the lower half. Room 6 has one pane more than the budget, and its star gem comes in the last 4 s | The spec gave no numbers. Judge them when real rooms can be played |
| 2026-12-24 | A room has no more gems of a kind than its budget, plus one amber, and panes and gems stay near an even spread | Without the spread most tries failed |
| 2026-12-24 | A safe room is a file with a world, a room and a list of segment ids, checked by the same rules. One file serves all of Endless | The segment loader can read it |
| 2026-12-24 | The look of the worlds and screens from T029a is rejected. Three new directions are made as pictures, and no more kits or world screens are started before the owner chooses one | Owner's decision. A look is cheap to change before the models are made |
| 2026-12-24 | `standOut` in `style.json` sets the least OKLab distance from the walls: glass 0.33, gems 0.14, ball 0.22. The loader refuses a world below it. From w13 on, no wall shape or prop comes twice, and main colours are at least 0.085 apart | Glass must stay the clearest thing in every world, and no two worlds may look alike |
| 2026-12-24 | The colours of the screens follow by rule from the main, dark and accent colour of the world, and each world has one ornament | Endless worlds then get their screens the same way |
| 2026-12-24 | The look of an endless world depends only on the seed and its number. It lasts one room. All 24 wall kits come once before one returns | Same seed, same world, and something new every 30 seconds |
| 2026-12-24 | Each world has its own music loop, 25 in all. After its first world, Endless plays the loop of the world whose walls it shows | About 33 MB of assets in all by estimate, inside 45 MB |
| 2026-12-24 | No more wall textures are made. The 12 planned entries stay in the manifest for now | The game does not use them |
| 2026-12-24 | Each world has 6 rooms instead of 4. The name stays "room". Endless then starts at 38,124 m | Owner's decision |
| 2026-12-24 | Default until the owner says otherwise: the rooms are 1 Meet, 2 Practise, 3 Calm, 4 Mix, 5 Push, 6 Test. Mix joins the new element with any earlier ones. Push has the normal budget, with its obstacles closer together towards the end. Calm stays the only easy one, and the Heart pane moves to the end of room 6 | A second calm room would give too many balls. The simulated player checks the budget in T022 |
| 2026-12-24 | The game gets 24 designed worlds instead of 12, each with its own walls, props and look of the screens. After them come endless worlds that a seed makes from shapes, props, colours and light. This work starts before gate 2, which is not passed. It replaces "12 worlds" in the scope and the answer to Q6 | Owner's decision. The owner wants a practically unlimited number of worlds |
| 2026-12-24 | Default until the owner says otherwise: worlds 13 to 24 bring no new obstacle. Each features a mix of 2 or 3 earlier ones | New rules for 12 more worlds would double the work on rules, glass and tests |
| 2026-12-24 | Default until the owner says otherwise: worlds 13 to 24 rise from 9.6 to 11.8 m/s by 0.2 a world, and Endless stays at 12 m/s. The Heart pane stays at the end of world 12 | The steps of the old endless well, so nothing gets faster than planned |
| 2026-12-24 | The limits stay: 45 MB of assets, 60 MB to download, 60,000 triangles, and only the kits near the camera are loaded | More worlds may not cost speed or space |
| 2026-12-24 | T021 starts before gate 2, after the owner said to move on. Gate 2 is not passed, and the other stage 3 tasks still wait | Rooms have to be built whatever the test says about difficulty |
| 2026-12-24 | Pane models have a rim of 72 sides, and the shard JSON keeps 24. This replaces "Pane edges have 24 sides". A whole pane may have 220 triangles and a shard 76 | Corners showed at 10 m with 24 and 48 sides. The rules and their stored runs do not change |
| 2026-12-24 | Whole flat panes have no side and no bottom. Panes with an opening (gap, iris) need the inner sides | The camera never sees them on a flat pane, but it does see into an opening |
| 2026-12-24 | Power-up models stay under 320 triangles | It leaves room for 10 broken panes in the fullest frame |
| 2026-12-24 | Open, settle in T033a: the bevel of a thick pane must start at height 0 in the file | The shader finds the edge band by that height |
| 2026-12-24 | Smooth edges use 4 samples through our own backend. If the device cannot do it, or a texture cannot be made, the game draws jagged edges as before. `SMOOTH_EDGES=false` turns it off | No phone may fail to start because of the look |
| 2026-12-24 | Stone is darker: 0.8 of its brightness in the open and 0.2 in full baked shadow. The fog has the dark colour at 40% | The well then matches the one on the screens, and glass and gems stand out |
| 2026-12-24 | Gem facets get brighter with depth, by 0.005 for each metre and at most 0.2 | Far gems were up to 8% weaker than before in the five darkest worlds |
| 2026-12-24 | 10 wall sections are drawn instead of 12. A wall may have 2,800 triangles, a prop 768, a gem 80 and the ball 432 | Richer shapes, and the worst frame stays under 60,000 triangles |
| 2026-12-24 | The name, titles and numbers are drawn from our own letters. Text with a letter we did not draw uses the font | The owner found the name cheap. No current title needs a missing letter |
| 2026-12-24 | The counters above the running game are painted once into a picture with 2 pixels for each pixel of the screen | They took 180 draw calls a frame, and stay sharp while they pulse |
| 2026-12-24 | A new best depth is judged in whole metres, and never claimed when the save cannot be read | The player sees whole metres |
| 2026-12-24 | The app has only an adaptive icon, without plain pictures for old versions | Android 10 is the minimum and always uses it |
| 2026-12-24 | Open, check on the phone at T017b: memory with smooth edges | An estimate says about 80 MB more. Gate 1 measured 163 MB and the limit is 300 MB |
| 2026-12-24 | The look is improved again before gate 2 (T018d to T018g), and the gate 2 build is made again after that | The owner found the graphics, the 3D shapes and the display of the name cheap |
| 2026-12-24 | Edges are smoothed after all, with a way to turn it off. This replaces "No edge smoothing for now" | The stair steps are a main cause of the cheap look. The cost on the phone is not measured yet |
| 2026-12-24 | Walls and props carry their baked shadow in the red channel of the vertex colour: 1 is open, 0 is fully shaded. A model without it counts as 1 | It gives depth to the joints for almost no cost |
| 2026-12-24 | The save stays at version 3. Best depth and settings are extra entries | The gate 2 build and newer builds can read the counts in each other's file |
| 2026-12-24 | Best depth is the deepest run that ended by the rules, one for the phone, also for the next test player | A run that broke can report a wrong depth |
| 2026-12-24 | Reduced motion is on if the player or the phone asks for it, and the game cannot turn off the choice of the phone | The phone setting is there for a reason |
| 2026-12-24 | A page that appears takes no touches until 0.4 s after the last touch. Taps from a screen reader always work | The second tap of a double tap changed a setting |
| 2026-12-24 | The music switch comes with T025, and World select with its own task | No control that does nothing |
| 2026-12-24 | The well on Home is painted, not the 3D scene | The 3D scene is still being prepared behind Home |
| 2026-12-24 | Open, check on the phone: the frame rate of Home with the moving well | Not measured |
| 2026-12-24 | The fairness numbers, ball budgets and first worlds of obstacles are in `levels` in `balance.json` | No balance number in code |
| 2026-12-24 | R1 to R7 are read as in `docs/levels.md`, "How the checker reads the rules". The least obvious: thick panes are compared separately, R4 skips spacers, and R3 counts only in room 1 | The rules left these points open |
| 2026-12-24 | The narrowest screen is 21:9, so `narrowestScreen` is 0.428 | `room_runs_test.dart` already assumed it, and no spec gives one |
| 2026-12-24 | A segment is refused if its `minWorld` is before the first world of one of its obstacles | An obstacle could otherwise appear before its introduction |
| 2026-12-24 | A door has `buttonX`, `buttonY` and `buttonZ`, and a power-up has `type: powerUp` with `kind`, `x` and `z`. Rods, wind and linked panes have only `y` until T030 and T032 | The spec gave no fields |
| 2026-12-24 | Events are one JSON object per line in `analytics.jsonl`, each with a version | A kill damages at most the last line, and versions can share the file |
| 2026-12-24 | When there would be more than 1,000 events, the newest 900 stay | The file is rewritten once in 100 events, not for every event |
| 2026-12-24 | Events are written in the background and not forced to disk. Events that cannot be written wait for the next one, and an event with a number that JSON cannot hold is dropped | No frame waits for the disk. Losing the last moment is acceptable |
| 2026-12-24 | `run_end` has the cause `crash`, `outOfBalls`, `left` or `failed`, and `continue_offer` is one event per offer with three yes or no values | `docs/release.md` does not list the causes, and can be read either way for the offer |
| 2026-12-24 | Open, settle when a service is chosen: events have no time and no app version | The table in `docs/release.md` lists none |
| 2026-12-24 | T020, T027a and T028a start before gate 2. The owner was asked and said to keep going. All other stage 3 tasks still wait, and gate 2 is not passed | They are useful even if the difficulty changes. Gate 2 uses the saved build of `e5fccfb`, without this work |
| 2026-12-24 | Wall light wraps around the shaft: `0.2 + 0.65 × wrap²` | The side away from the light was one flat colour. Lit walls are a little darker too, so that glass stays the clearest thing |
| 2026-12-24 | Worlds 2 to 12 use the wall and prop shapes of world 1 in their own colours until they have their own | It looks better than the stand-in grid and needs no extra files |
| 2026-12-24 | The wall, turn, prop and place of a section follow from its number alone, so every run has the same shaft | `GameState` holds no seed. It is the same at any frame rate and after a restart |
| 2026-12-24 | Three of four sections have one prop, drawn in the nearest 6 sections only | At most 6 more draw calls, and further away a prop is hardly visible |
| 2026-12-24 | Open, check on the phone at T017b: frame rate and load time with the new walls | Not measured |
| 2026-12-24 | Wall relief only goes outwards from the shaft radius. At every height at least 50% of the rim of a pane has the wall within 0.15 m, at most 20% is over 0.2 m away, and a deep place is at most 1.65 m wide | Balls bounce off a plain cylinder, and a pane can be at any height |
| 2026-12-24 | Wall section n is turned by n x 60 degrees plus any multiple of 120 | Sections join in any order, and the vertical joints do not line up down the well |
| 2026-12-24 | Each wall has a JSON file with the places for props | The renderer needs the niches, and they come from the same seed |
| 2026-12-24 | Props have the colour and finish of the wall, not the accent, and stand only in niches behind the shaft radius | The accent of w01 is close to the amber gem, and a prop must not look like something to hit |
| 2026-12-24 | The normals of a wall block come from one smooth rule, and `check.py` refuses normals that lean together on a block | Normals chosen corner by corner showed dents and streaks that are not in the shape |
| 2026-12-24 | The texture of w01 is made and approved, but the game does not load it | It is hardly visible at game distance and costs a texture read on most of the screen |
| 2026-12-24 | The walls, props and texture of world 1 are made before gate 2 (T019). Worlds 2 to 12 still wait | Owner's choice. The plain stand-in walls are the weakest part of the look, and the testers will see them |
| 2026-12-24 | One shader draws every surface, and `SceneLook.finish` picks matte, wall, glass, metal or gem | The choice is the same for a whole draw call, so there are no extra draw calls, passes or textures |
| 2026-12-24 | Walls darken from the camera on. Fog for glass, gems and balls still runs from 34 to 64 m, and gems take the square of it | The well looks deep, the clear 30 m of rule R1 stay, and gems can be seen from further away |
| 2026-12-24 | The ball mirrors the main colour of its world, not the accent | It ties the ball to the walls around it |
| 2026-12-24 | Only the near side of glass is drawn, and its reflection stripe adds 0.2 of light once and no opacity | Two blended faces made 25% glass hide 44%, and three panes 82%. It also halves the pixels and draw calls of glass. A single pane loses 35 to 43% of its contrast, but its white edge stays |
| 2026-12-24 | The opacity of glass does not fall with distance | Tried: it helped gems less, cost contrast at 30 m and did nothing for a near pane |
| 2026-12-24 | Glints are 24 pooled sparks in one batch, warm white in every world, with a shape made in code | One draw call, and the colour tells them apart from the edges of glass |
| 2026-12-24 | Reduced motion leaves out the glints as well as the shake | They are fast and only decoration. The shards still show the break |
| 2026-12-24 | Open, check on the phone at T017b: whether panes in w07 are clear in daylight | It has the faintest glass, 0.084 at 20 m |
| 2026-12-24 | Open, measure on the lowest-spec phone in the normal app: raster time with the new shader. If it is too slow, drop the stripe first | Raster took 10.9 ms of 16.7 ms before, and glass now costs more |
| 2026-12-24 | The start screen waits at most 1 s for the first sounds | A run without sound is better than no run |
| 2026-12-24 | After a normal end the last sounds play out, also over game over and the next run. A run that breaks down or is left goes quiet at once | The last crash was cut off while still loud |
| 2026-12-24 | The shake starts at its full sideways tilt in the first picture after the crash, and its delay is measured to the picture on the screen | It must be seen within 50 ms |
| 2026-12-24 | An error in the sounds is reported, and the run goes on | It must not cost a run or a replay count |
| 2026-12-24 | All screens share one cut-glass shape, in `lib/app/screens/screen_style.dart`. They use the colours of world 1 for now | "Look of the screens" in `docs/ui.md` asks for one style, and T027 can use it again |
| 2026-12-24 | The ball count is a drawn ball and a number, without the word. A screen reader still says "12 balls" | It can be read at a glance |
| 2026-12-24 | Only a change of the ball count moves, up to 6 px for 0.16 s. The depth does not | The depth changes several times a second and would jitter |
| 2026-12-24 | The counter panel is 87% dark and not blurred. Dialogs are not see-through | Text needs 4.5:1 on white glass, and blur over the 3D view is too slow |
| 2026-12-24 | The start and game over backgrounds are painted in code and stand still | They need no images and cost nothing per frame. The moving well belongs to Home (T027a) |
| 2026-12-24 | Open, check on the phone at T017b: the frame rate with the new counters | Not measured |
| 2026-12-24 | The look is improved before gate 2 (T018), to the quality bar in `docs/style.md` | The owner asked for a richer look and showed pictures of another game. Only general qualities are taken from them, not its art, colours or layout |
| 2026-12-23 | Measured on the Xiaomi 2201117TG while charging, build 3c6befd: 58.4 to 59.1 fps on average over four runs, lowest 53, first second 58 to 59, memory 152 MB. The longest run was 118 s, with one 107 ms frame | The first-second stall of the emulator did not appear in four cold starts |
| 2026-12-23 | Open, tune before gate 2: a scripted tap at the centre about every 2.5 s, without aiming, lasted 118 s and 5 rooms with only 2 crashes | One hit opens the centre of a pane, so aiming matters too little. Judge by playing first |
| 2026-12-23 | A load that takes over 10 s ends in game over and counts as a broken run | The player must never be stuck. The 10 s is an estimate, not measured on the phone |
| 2026-12-23 | The save file is version 3, with a `broken` count for each player. A broken run does not count as finished | Older files still load, with 0 broken |
| 2026-12-23 | Each run writes one `SMASHWELL RUN` line to the phone's log, when its last frame times are in or the player leaves the app | Real frame rates can be read from a release build without showing them to players |
| 2026-12-23 | Everything the game draws is drawn once behind the start screen | Building the graphics program at the first draw froze the first run for about 0.6 s on the emulator |
| 2026-12-23 | Open until measured on the phone: a rare 1 s stall on the emulator | One was traced to the emulator's own display service, but our drawing is not ruled out |
| 2026-12-23 | In the gesture areas at the screen edges a tap throws on lift, elsewhere on finger down | A back swipe must not cost a ball |
| 2026-12-23 | On a repeat, the gem with the closest neighbours goes first | No long empty stretch appears: at most 19 m without a gem or pane |
| 2026-12-23 | After the run ends, the well stays on screen for a short moment before game over | Otherwise a crash that ends the run is never seen |
| 2026-12-23 | A replay that follows a broken run is not counted, and broken runs are counted on their own | A failed load would otherwise look like a player who chose to play again |
| 2026-12-23 | Sounds play through our own small Android SoundPool code, not a package | `soundpool` and `oboe` are discontinued. The others add 20 to 30 packages, and we need our own rules for priority and audio focus |
| 2026-12-23 | Three fixed pitches, 0.94, 1.0 and 1.06, are made while loading. The first file of each sound loads first, then the rest, then the pitch copies | Changing pitch while playing loses Android's fast path. The first sounds are ready in under 1 s on the emulator |
| 2026-12-23 | At most one sound of each kind and one vibration, the strongest, per step. Cracks and breaks within 40 ms are joined. Throws in different steps are not | Many hits at once would only be loud. One throw is one sound |
| 2026-12-23 | When 8 sounds are playing, the least important gives way: throw, low balls, crack, break, gem, streak, power-up, crash | The crash must always be heard |
| 2026-12-23 | A silent loop runs while the game may play sound | The next sound does not wait for the output to wake. Its battery use is not measured yet |
| 2026-12-23 | The player's own music keeps playing under the game. The game is quiet in a call and in a short interruption. After another app takes the sound for good, the game plays on and no longer notices short interruptions until the next pause | A game that stays silent looks broken |
| 2026-12-23 | Game sounds follow the media volume, so a phone on silent still plays them. The owner may change this | This is usual for Android games |
| 2026-12-23 | The Kotlin tests are run by hand after an Android build: `./gradlew :app:testDebugUnitTest` in `android/`. They are not in `check.sh` | They would add an Android build to every check |
| 2026-12-23 | Each repeat of the gate 2 room has one gem fewer, down to 4. Both numbers are in the room's data file | Simulated runs with human-like players then last about 71 s (weak), 96 s (average) and 154 s (good). Without it a good player hardly ever loses. The players' skills are guesses, so judge by real play |
| 2026-12-23 | A room must be 1 to 10,000 m deep and last 1 second to 1 hour. Every gem must be wholly inside the shaft | Smaller rooms would need too many rooms ahead, and larger ones lose exactness. Real rooms are far inside these limits |
| 2026-12-23 | If the next room cannot be had, the step fails before anything moves, and the next step asks for the same room again | No room is skipped and the state stays valid |
| 2026-12-23 | A pane's pattern and turn depend only on the seed, the room's index in the run and its place in the room. Room n uses random stream 2^31 + n, so other uses of the seed must stay below 2^31 | Changing one room no longer changes how later rooms look |
| 2026-12-23 | The gem radius is `physics.gemRadius` in `balance.json`. `style.json` keeps a checked copy under `sharedSizes` | The rules and the models must use the same size |
| 2026-12-23 | In the gate 2 build the one room repeats until the balls run out. Each repeat falls at the next world's speed, up to world 12, and keeps the look of world 1 | Nothing ends a run at 120 m, and an empty shaft would distort the replay count |
| 2026-12-23 | Open, tune before gate 2: runs may last too long for a good player | A simple computer player with instant reactions still often lasted 40 rooms with the speed-up. Real players will do worse, so judge by playing first. Fewer gems per repeat is the simplest change |
| 2026-12-23 | A room's look and its fall speed are given separately, and a room lasts a whole number of steps | Endless can speed up while its look stays. The speed can be off by under 0.1% |
| 2026-12-23 | A gem is missed when the camera reaches the depth of its middle. A hit in that same step still counts | The spec says only that it leaves the top of the screen |
| 2026-12-23 | A ball that breaks a gem keeps 60% of its speed, as through glass | The spec says that a ball can hit something else |
| 2026-12-23 | Glass met in the second after a crash shatters at no cost and sends only `PaneBroken` with cause `crash`. The app then plays a normal break | No second crash counts in that second, but the pane must not break in silence |
| 2026-12-23 | In one step, a throw comes before a crash, and a missed gem before a crash | A last-moment tap still counts |
| 2026-12-23 | The run ends in the step where the count is 0 and the last ball has gone. A crash takes only the balls that are left | Follows the edge case table |
| 2026-12-23 | Measured for the open question on off-centre hits: one hit clears the camera's path always at up to 0.3 m off centre, 95% of the time at 0.5 m and 51% at 0.8 m | 400 simulated throws each. Judge at gate 2 if it feels fair |
| 2026-12-23 | Sound effects are 48 kHz mono Ogg Vorbis. Loudness targets: throw -30, break -20, gem -18, crash -14 LUFS. The other limits are in `tools/assets/lib/sounds.py` and `check.py` | The spec gives only the peak, the length and a 2 dB range. The owner judges the balance by listening |
| 2026-12-23 | Gem chimes and streak chords are played without pitch variation | 6% is about one semitone, which would put them out of tune and blur the rising steps |
| 2026-12-23 | The white gem rim is a slightly larger copy of the gem behind it, 0.06 m wide, turned on per world by the renderer. This settles both rows about the rim below | It costs one draw call per rimmed gem, and each gem keeps one model |
| 2026-12-23 | In the game, fog runs from 34 to 64 m, and balls within 0.75 m of the camera are hidden | The specs give only where fog starts. A ball that close would fill the screen |
| 2026-12-23 | The run stands still whenever the app is not in front, also under a notification shade, and then continues at once | `docs/product.md` F10. The pause screen comes with T027b |
| 2026-12-23 | The look of Endless rooms follows a fixed mixed order, the same in every run | The state has no seed for it. Look at it again in T038 |
| 2026-12-23 | Stand-ins until their models exist: `test_wall` for walls (until T019b), the amber shape for all gems, `test_ring` for power-ups, and flat pattern 1 for thick glass | Only a few models are made. Any other missing type and pattern stops the run with a clear error |
| 2026-12-23 | Open, check in T014b on the phone: the first second of the first run is slow | It fell to 9 to 12 fps on the emulator. The cause is not known |
| 2026-12-23 | Every ball counts as a hit on thick glass, also two balls of one throw, or one ball that bounces and falls back. A ball that only cracks glass bounces. After the first break, what remains breaks at the first hit | The spec says only that the second hit breaks it. Judge thick glass when it first appears (T030), because `docs/levels.md` budgets two throws for it |
| 2026-12-23 | The hit point is where the ball touches the glass. If it clips an edge, that is the point on the edge | The spec does not say |
| 2026-12-23 | Break patterns are chosen evenly from the shard files of that pane type, and glass that touches a circle within 1 nanometre counts as touching | Adding a pattern later changes how existing seeds look. The allowance stops rounding from deciding an exact touch |
| 2026-12-23 | A pane type without a shard file is refused when its room is asked for, which for later rooms is during the run | Thick glass has none until T033a, so the T014b room uses flat panes only |
| 2026-12-23 | A replay is a tap on Play again. Leaving and coming back through Play is counted separately as reopened | Only the first proves a choice to play again. The second can also mean that the owner forgot to tap Next player |
| 2026-12-23 | Play again needs 0.8 s since the run ended and 0.4 s since the last touch began or ended | Players are often still tapping when a run ends, and that must not count as a replay |
| 2026-12-23 | The start screen has a Play button until Home exists (T027a) | Without it, a player's first run would start from Play again and be counted |
| 2026-12-23 | Depth is shown in whole metres reached | A 110 m run must show 110 |
| 2026-12-23 | The save folder comes from `path_provider_android` 2.2.23, used directly | It is official and adds 4 packages. Plain `path_provider` adds 24 |
| 2026-12-23 | Android backup is off for the whole app. Look at it again before release (T052) | A restored backup would bring old replay counts into the fun test. Players' best depth is not backed up either |
| 2026-12-23 | At most 8 throws in any 60 steps, with no minimum gap. Refused taps are forgotten, and a tap without enough balls does not count | The spec says 8 per second and that extra taps are ignored. Two fingers can throw in the same step |
| 2026-12-23 | A bounce keeps 40% of the whole speed, not only of the part into the surface. Judge the feel at gate 2 | The spec does not say which. After a wall hit a ball falls much more slowly, and in later worlds a second hit lets the camera overtake it |
| 2026-12-23 | Extra balls start on a level circle at the camera's depth and fly parallel to the aim | A tilted circle could start a ball below a pane |
| 2026-12-23 | Ball speed is relative to the camera at the moment of the throw. A ball ends after 3 s, or when it is wholly above the camera | The spec does not define when a ball stops or leaves the view |
| 2026-12-23 | The random generator is PCG32, not mulberry32 | Its author publishes outputs to test against, and its streams can separate rooms. Mulberry32 was only an example, with no published outputs found |
| 2026-12-23 | `balance.json` also holds `lowBalls`, `throwCost`, `paneHits`, `worldRoomDepths`, `ballSpeedKept` and `extraBallSpread` | The specs gave these numbers only in prose or tables. World speed is room depth divided by `roomSeconds` |
| 2026-12-23 | Balls per throw being streak level + 1 is a fixed rule, not a balance value | The streak table is defined by its levels, and their thresholds are in the balance file |
| 2026-12-23 | A pane, gem or power-up named in an event stays in the state until the next step, already marked. A broken pane stays until the camera reaches it | Drawing and sound can always look it up by ID |
| 2026-12-23 | A crash sends `Crashed`, then `PaneBroken` with cause `crash` for the remaining shards | Shards have one path. Sound must not also play a normal break |
| 2026-12-23 | At most 24 balls are live. When the pool is full, a new ball replaces the oldest | It is a performance limit. The rules could ask for 96 at the highest streak, but the oldest balls are then far below the camera. Judge at gate 2 |
| 2026-12-23 | Open, judge at gate 2: a hit about 0.5 m off centre can leave glass in the camera's path | With pattern 1, glass stays 0.43 to 0.47 m from the middle, inside the 0.6 m camera circle |
| 2026-12-23 | No edge smoothing for now. This settles the two open rows about jagged edges below | Owner's choice at gate 1, after seeing it on the phone |
| 2026-12-23 | T004, mesh count: the lowest-spec phone holds 60 fps with about 200 draw calls and 51,000 triangles. This settles the open row below | Gate 1 result. UI takes 9.1 ms and raster 10.9 ms of 16.7 ms, so measure again when game rules, textures and close glass are added |
| 2026-12-23 | Build and check with Flutter 3.50.1 | The committed shader bundles were made with it. The shader step of `check.sh` fails with 3.50.0 |
| 2026-12-23 | The gate 1 test is a separate app entry point, `lib/main_engine_test.dart`, and shows the performance display in a release build | Gate 1 needs release speed. The normal app has none of its Dart code, but does contain its small Android helper and two test models (about 81 KB). Remove them when the engine test is no longer needed |
| 2026-12-23 | Lowest fps means the fewest frames finished in any 1-second window | The gate gives a limit of 45 but no way to measure it |
| 2026-12-23 | Leaving the app restarts the engine test from its warm-up. The export says whether a run is valid for gate 1, and why not | A break lets the phone cool. Battery saver, a charger or split screen would also change the result |
| 2026-12-23 | The engine test scene has its own copies of a few spec numbers, and its text is not translated | `balance.json` does not exist until T010, and only the owner sees the text. A test compares the numbers with the specs |
| 2026-12-23 | Limits of gate 1: the test scene has about 51,000 triangles, no wall textures and no glass closer than 7 m | A pass does not prove that glass filling the screen is fast enough. Measure that again once real rooms exist (T014b) |
| 2026-12-23 | Pane edges have 24 sides, the same for whole and broken panes | Fills 98.9% of the circle and leaves room for a bevel on every shard within 40 triangles |
| 2026-12-23 | Glass is bevelled on the top edge only, by the smaller of `bevelWidthM` and half the thickness | A 0.03 m bevel on both edges does not fit 0.05 m glass or 40 triangles |
| 2026-12-23 | Pattern numbers mean the same style for every pane type: 1 web, 2 burst, 3 mosaic, 4 slabs | Keeps the four clearly different |
| 2026-12-23 | Shard JSON uses game x and z in metres from the pane centre, with z = -Blender y | Matches a +Y up GLB, so the rules do no conversion. Confirm in T004b |
| 2026-12-23 | A hit releases every shard touching the filled 0.9 m circle, edge included. Neighbours share an edge, not only a corner | The spec did not say. A hit over 0.3 m off centre may leave glass in the camera's path, so judge at gate 2 if that feels fair |
| 2026-12-23 | Models are GLB without compression, under 65,535 vertices per mesh, with one object per shard and its origin at its centre | flame_3d fails on Draco files and wraps larger indices silently |
| 2026-12-23 | Glass, gems and walls use our own shader in `shaders/` | flame_3d's lit material always draws solid. A fade of 0.5 looks like about 75%, because both faces of a shape are drawn. Since T018c this no longer holds for glass |
| 2026-12-23 | Colours in the game come from the style data, not the GLB | The loader ignores alpha mode and rounds dark colours |
| 2026-12-23 | The renderer orders its own draws: solids first, then see-through parts far to near | flame_3d mixes them and sets depth writing once per pass |
| 2026-12-23 | Shards are drawn separately. Batches of 32 are the fallback if a phone is too slow | Overlapping shards in one batch can hide each other. On a shared emulator, 60 separate glass parts ran at 58 fps and 1,920 batched ones at 45 fps. These are not phone results |
| 2026-12-23 | Shader bundles are committed and rebuilt with `tools/build_shaders.sh` after a shader change or Flutter upgrade. `check.sh` fails if they are out of date, and it needs a computer that can run Flutter GPU | The engine rejects bundles made for another bundle format |
| 2026-12-23 | Open, judge at gate 1: jagged edges | flame_3d 0.3.2 has no anti-aliasing setting |
| 2026-12-23 | Shaft previews show the asset 10 m below the camera | No game camera distance is specified. 10 m is 2.5 s of falling in world 1 (rule R1) |
| 2026-12-23 | The minimum is Android 10 (API 29) | Owner's choice (Q9). Release builds cannot run flame_3d below it |
| 2026-12-23 | T004, GLB loading: Blender GLB files load directly, so we need no mesh format of our own | `test/render/real_models_test.dart` checks sizes and all 22 shards, and a release APK drew them on an Android 11 emulator |
| 2026-12-23 | T004, see-through glass: our own shader and draw order | GPU pixel tests, and the same colours on the emulator: red at fade 0.5 over green gave 183, 61, 0, drawn separately and batched |
| 2026-12-23 | T004, Android release: the `EnableFlutterGPU` manifest key works in release builds on API 29 or newer | The release APK ran with Impeller on OpenGL ES on the emulator. The API limit is read from the engine source. Vulkan on Android is not tested |
| 2026-12-23 | T004, open until gate 1: how many meshes a cheap phone draws at 60 fps | Only shared-emulator figures exist. A 22-shard pane with gem and ball costs 46 draw calls |
| 2026-12-23 | Glass edges come from the shape, not the viewing angle. This settles the open row below | Edges are now white from above and on tumbling shards. A coloured gem rim will need its own shader term by T014 |
| 2026-12-23 | Shard axes are confirmed: JSON x and z equal GLB x and z | Model and pixel tests fail if z is mirrored |
| 2026-12-23 | Shard JSON types are strict: measurements are never written as whole numbers, ids and counts always are, and no key repeats | The Dart reader can rely on them, and `check.py` refuses anything else |
| 2026-12-23 | Open, judge at gate 1: smooth the jagged edges with 4x multisampling in our own GPU backend, or with a smoothing pass over the finished image | Multisampling looks better, but some OpenGL ES devices lack it. Neither is built |
| 2026-12-23 | Shards have their origin at the area centre of their outline, halfway through the glass. This replaces "centre of volume" for shards below | The JSON and GLB must agree, and the bevel moves the centre of volume by up to 7 mm |
| 2026-12-23 | Open, settle in T004b: glass edges come from the shape, not the viewing angle | Seen from above, the current shader gives the bevel only about 2.5% white. `asset-checker` preferred the trial with edges by shape |
| 2026-12-23 | `preview.py` draws see-through assets with the game's shader formula, so change both together | Blender's own glass would show a look the game does not have |
| 2026-12-23 | Asset review of the light walls: a shader change alone cannot make glass clear in w07, and a 40% mix towards dark may not be enough there. Judge it on a whole pane | Pure white on the current w07 wall has a contrast of only 1.18 |
| 2026-12-23 | Gems and shards have their centre point at the centre of volume, and the amber pyramid points up at the camera | They spin evenly, and the specs give no direction |
| 2026-12-23 | The ball is a rounded cube of 300 triangles | It stays under 320 with a more even outline than a sphere with poles. `check.py` rejects a plain UV sphere, so a fallback ball needs the same kind of shape |
| 2026-12-23 | Default roughness is 0.5, in `asset_config.py` | The style file gives a value only for the ball |
| 2026-12-23 | Open, settle before T024: light walls in w01, w07, w09 and w12 hide glass. Proposed fix: mix the wall colour 40% towards dark, judged in a preview | Plain glass is only 0.006 to 0.033 in OKLab distance from those main colours, and glass must be the clearest thing on screen |
| 2026-12-23 | Open, settle by T014: the renderer must turn the gem rim on per world | Each gem has one model, but only some worlds need the rim |
| 2026-12-23 | A gem gets a white rim when its OKLab distance from the world's main colour is under 0.15: jade in w02 and w04, star in w11, amber in w12 | The style rule gave no number. The loader recalculates the list |
| 2026-12-23 | Wall sections are 6 m high | Every room depth is a whole number of 6 m sections |
| 2026-12-23 | Sizes missing from the specs are under `choices` in `style.json`. Sizes shared with the game are copies checked against the balance values | Scripts need them now, and a mismatch must fail loudly |
| 2026-12-23 | The 13th music loop is `music_w00`, for Endless | `docs/levels.md` lists w00, and no menu music is specified |
| 2026-12-23 | The 20 menu icons are those in `manifest.json`, with no separate "off" icons | `docs/assets.md` gives only the count |
| 2026-12-23 | Broken gems are named `gem_<type>_break` | Matches the broken pane names |
| 2026-12-23 | Material widgets and their translations come from `material_ui`, not `flutter/material.dart` | Flutter's own Material localization classes are deprecated. The generated delegate list still uses them, so `app.dart` lists its own |
| 2026-12-23 | Generated `app_localizations*.dart` files are committed but not analyzed | The app compiles from a fresh checkout, and the generator emits deprecated references we cannot edit |
| 2026-12-23 | The Android manifest declares `appCategory="game"` | Android 16 ignores portrait locks on large screens, except for games. Not yet tested on a tablet |
| 2026-12-22 | Agents make all assets with Blender scripts | Owner's choice |
| 2026-12-22 | 12 worlds, 48 rooms, then endless | Owner asked for more levels |
| 2026-12-22 | Gems give 3, 6 and 12 balls | With 2, 4 and 8, an average player ran out in world 1 |
| 2026-12-22 | Rules kept in a plain Dart package | flame_3d is experimental and may need replacing |
| 2026-12-22 | Name: Smashwell | Owner's choice |

## Gate results

| Gate | Date | Device or players | Measured result | Passed |
| --- | --- | --- | --- | --- |
| 1 | 2026-12-23 | Xiaomi 2201117TG, Snapdragon 680 (SM6225), Android 13, 60 Hz, unplugged, APK `82b3fbf`, look w03 | Valid 5-minute run: average 59.8 fps, lowest 56 in any second, slowest frame 36.0 ms, 34 of 17,937 frames over 22 ms, UI 9.1 ms, raster 10.9 ms, 163 MB, no heat warning, no errors. Blender models load | Yes. The owner confirmed on 2026-12-23 that this is the cheapest phone and that the glass looks right. An average of 59.8 is accepted as 60 fps on a 60 Hz display |
