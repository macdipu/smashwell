# Ads, analytics and release

## Ads

Ads are proposed but not yet approved by the owner. Build them behind `adsEnabled` in `assets/config/features.json`, with `false` as the default.

- Only one ad type: a rewarded ad for the continue. No ads during play, no banners, no forced ads.
- One continue per run, worth 15 balls.
- Load the ad during the run. If none is ready, skip the offer.
- Give the reward only after the ad reports completion.
- If the ad fails or is closed early, go to Game over with no error message.
- Depth after a continue counts for best depth.
- Use Google's test ad IDs until release. Show a consent screen where required.

## Analytics

No service is chosen yet. Build an `AnalyticsSink` interface with a version that writes to a local file. Collect no names, contacts or location.

| Event | Data |
| --- | --- |
| `run_start` | Start world, run number |
| `room_end` | World, room, balls at start and end |
| `crash` | World, room, obstacle type, named as in the level files |
| `run_end` | World, room, depth, duration, cause |
| `powerup_used` | Type, world |
| `continue_offer` | Shown, accepted, completed |
| `perf_sample` | Average and lowest fps, phone model |

- `room_end` is sent only for a room that was passed. A run that ends, is left or fails sends none for its last room.
- `run_end` names the room in which the run ended.
- Each run has one `run_start` and at most one `run_end`. Without a `run_end`, the app was closed or killed during the run. Leaving the app and coming back sends nothing.
- The run number counts every run on this phone, whoever plays and however it ends. It is in the save as `runs`. Numbers can repeat: they start again at 1 if the save cannot be read, or after the gate 2 build has written it.
- The world and room of an event come from the order of the events, not from the state after the step.
- The duration is game time from the steps, without pauses.
- `perf_sample` comes once for each run, just before its `run_end`. Pauses do not count, and lowest is the fewest frames in any second. Flutter reports frames up to a second late, so the last ones are missing, and a run with less than a second of them sends none. The phone model is Android's `Build.MODEL`, the same for every phone of that kind.
- The cause of `run_end` is `crash`, `outOfBalls`, `left` or `failed`. `docs/gameplay.md` says which of the first two it is, and to which room a crash belongs.
- World 0 is Endless. A debug or profile build with `--dart-define=WORLD=n` starts in world n, and its depths count from there.

Until a service is chosen, the events are lines in `analytics.jsonl` in the app's private folder, and nothing is sent. The Privacy page in the app says what is kept, so change it with this table. There is no switch for analytics.

Keep events on the device when offline and send them later, at most 1,000 stored. If more than 40% of runs end in one room, rebalance it.

## Store listing

- Title: `Smashwell: Glass Smash 3D`
- Short description: `Drop down a glass well, throw balls, smash glass and see how deep you can fall.`
- Icon, feature graphic and screenshots show the downward portrait view.
- Screenshots come from the running game.
- Do not mention other games or claim awards, rankings or downloads.

## Release checklist

- [ ] Name cleared on Google Play and in trademark databases (owner)
- [ ] Every Must requirement accepted
- [ ] Current Google Play target API level met (look it up at release time)
- [ ] Privacy policy published and data safety form completed (owner)
- [ ] Content rating questionnaire completed (owner)
- [ ] Ad consent tested, if ads are on
- [ ] Font licence saved, every other asset traced to its script and seed
- [ ] Icon, feature graphic, 6 screenshots and a gameplay video ready
- [ ] Crash reporting confirmed with a test crash
- [ ] Release build signed (owner)
- [ ] Staged rollout: 10%, 50%, 100% (owner)
