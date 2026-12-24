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
| `crash` | World, room, obstacle type |
| `run_end` | Depth, duration, cause |
| `powerup_used` | Type, world |
| `continue_offer` | Shown, accepted, completed |
| `perf_sample` | Average and lowest fps, phone model |

- `room_end` is sent only for a room that was passed. A run that ends, is left or fails sends none for its last room.
- So a run ends in the room after its last `room_end`, or in its first room without one. Its depth says the same.
- The cause of `run_end` is `crash`, `outOfBalls`, `left` or `failed`. `docs/gameplay.md` says which of the first two it is, and to which room a crash belongs.
- World 0 is Endless. In a build that repeats one room, each repeat has the next room number.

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
