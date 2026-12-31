# Product

## Goal

Prove that flying through open worlds and breaking glass is fun enough to replay. Players are casual Android users who want one-handed, offline sessions of 1 to 5 minutes.

| Measure | Proposed target |
| --- | --- |
| Average runs per session | 4 or more |
| Day 1 retention | 30% or more |
| Frame rate on the low-cost test phone | 60 fps, never below 45 |
| Crash-free sessions | 99.5% or more |
| Google Play rating | 4.3 or more |

## Version 1 scope

- Android 10 or newer, portrait only, playable offline
- 24 worlds of 6 rooms, each with its own open place, weather, view and look of the screens, then endless worlds made from a seed
- 3 gem types, a streak bonus, 3 power-ups
- Best depth and settings saved on the device
- Sound, music, vibration, reduced motion

**Later:** iOS, leaderboard, cloud save, daily challenge, ball skins, multiplayer, bosses.

**Never:** accounts, chat, pay-to-win items.

Do not build "Later" items or add hooks for them.

## Requirements

| ID | Requirement | Priority | Accepted when |
| --- | --- | --- | --- |
| F1 | Tap to throw | Must | The ball appears within 50 ms and passes through the tapped point |
| F2 | Breakable glass | Must | A pane breaks at the hit point and leaves a gap the camera can pass |
| F3 | Ball count | Must | The count matches the rules after every event |
| F4 | Gems and streak | Must | Streak and balls per throw show on screen and reset correctly |
| F5 | Crash | Must | One collision costs balls once, with a short shake and sound |
| F6 | Room builder | Must | The same seed always builds the same room |
| F7 | Worlds | Must | Moving to the next world shows no loading screen |
| F8 | Endless well | Must | Starts after world 24, shows a new world made from the seed in each room, and runs until the balls are gone |
| F9 | Game over | Must | Shows depth and best depth, and restarts in one tap |
| F10 | Pause | Must | Pauses when the app loses focus, resumes after a 3-second countdown |
| F11 | Local save | Must | Best depth and settings survive a restart |
| F12 | Settings | Must | Music, sound, vibration and reduced motion can each be turned off |
| F13 | Power-ups | Should | Each effect lasts for its listed duration |
| F14 | Music timing | Should | Moving panes stay on the beat to within 50 ms |
| F15 | World select | Should | A run can start from any world reached, without counting for best depth |
| F16 | Continue with a rewarded ad | Must, if ads are approved | One per run, reward only after the ad completes |
| F17 | Fairness check | Must | No generated room breaks a fairness rule |
| F18 | Analytics | Must | All listed events arrive, including those recorded offline |
| F19 | Translation file | Should | No player-facing text is written in code |
| F20 | Assets made by agents | Must | Every asset except font and screenshots traces to a script and seed |
| F21 | One-command asset build | Must | A clean machine rebuilds all assets with no manual step |
| F22 | Automatic asset checks | Must | A file that fails a check cannot enter the build |
| F23 | Fallback assets | Must | A failed asset is replaced by its plain version and listed in the report |
| F24 | Open worlds | Must | Every world is an open place with a horizon, and no two neighbours share hour, weather or view |
| F25 | Quality setting | Must | Low, medium and high, and a switch for each effect, are saved. Low holds 60 fps on the low phone |
