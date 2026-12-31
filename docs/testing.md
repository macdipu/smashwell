# Testing and gates

## Automatic tests

| Test | Method | Pass |
| --- | --- | --- |
| Game rules | A unit test for every row of the event and edge case tables | All pass |
| Random generator | Compare with stored known outputs | Exact match |
| Room builder | 10,000 rooms per world | No fairness rule broken, under 1% safe rooms used |
| Ball budget | Simulated player hitting 70% of gems and all needed panes, 1,000 runs | Average net per room within 2 balls of the table |
| Replay | Same seed and same inputs, run twice | Identical event list |
| Old runs | Play fixed seeds and compare with runs written down before (`old_runs_test.dart`) | Events and whole numbers equal, sum of decimals within the tolerance |
| Level files | Load every segment | No errors |
| Screens | Widget tests for each screen at 130% font size | No overflow |
| Assets | `tools/assets/check.py` | No failures |

Sine, cosine and arctangent differ in the last digit from one computer to the next. A test must not compare decimal numbers with ones from another computer to the last digit: use a tolerance, as in `packages/smashwell_core/test/support/run_record.dart`. Two runs on the same computer must be equal to the last digit.

## Phone tests

These need a real phone, so an agent prepares them and the owner runs them.

| Test | Method | Pass |
| --- | --- | --- |
| Performance | 15 minutes on low, mid and high phones, in a release build | 60 fps, never below 45 on the low phone |
| Memory | 30 minutes in the endless well | Under 300 MB, no steady growth |
| Interruptions | Call, notification, lock, app switch, in play and during an ad | The game pauses and loses nothing |
| Offline | Full run in airplane mode | No errors, no waiting |
| Screens | Small, tall, cut-out, tablet | Nothing hidden or cut off |

The app has a hidden performance display (debug and profile builds) showing average fps, lowest fps, memory and live shards. It can export the numbers as text.

The gate 1 engine test is a separate app that shows this display in a release build. It has the same app ID as the game, so installing one replaces the other. Build it with Flutter 3.50.1:

`flutter build apk --release -t lib/main_engine_test.dart --dart-define=COMMIT=$(git rev-parse --short HEAD)`

Run it unplugged, with battery saver off, and do not open the notification shade or take screenshots. The first lines of its export say whether the run is valid for gate 1.

## Stage gates

Work on the next stage starts only after the gate is recorded in `docs/decisions.md` with real numbers.

| Gate | Pass | Who |
| --- | --- | --- |
| 1. Engine test | Blender models load or the fallback works, glass looks right, 60 fps for 5 minutes on the cheapest phone, never below 45 | Owner runs it |
| 2. Fun test | 7 of 10 new players choose to play again without being asked | Owner runs it |
| 3. First two worlds | About half of new players reach world 2 within 5 runs | Owner runs it |
| R1. Open valley | The owner likes w01 as an open valley on the phone, and it holds 60 fps, never below 45. Comes before the open tasks of stage 4 | Owner |
| 4. Full content | Every Must requirement accepted, all automatic tests pass | Agents, then owner |
| 5. Closed test | 99.5% crash-free sessions, no blocking bugs | Owner |
| 6. Release | Crash rate within target at 10%, 50% and 100% | Owner |

### Running gate 2

Build the game on the computer that built the version already on the phone. Another computer signs it with a different key, and Android then refuses the update. In Git Bash:

`flutter build apk --release --dart-define=COMMIT=$(git rev-parse --short HEAD)`

Install it with `adb install -r build/app/outputs/flutter-apk/app-release.apk`, which keeps the saved counts. After the app has started, `adb logcat -d -s flutter` shows its commit after `SMASHWELL BUILD`. Turn the media volume up, and turn off "Remove animations" in the phone's accessibility settings, because it stops the shake.

1. Before the first player, open the app and hold the title "Smashwell" for 3 seconds. The list should show player 1 with 0 replays and no warning. If anyone has played on this phone before, even one run, tap **Next player** and **Start player 2** first.
2. Hand over the phone on the screen with the Play button. Do not suggest playing again.
3. When the player stops, take the phone back at game over. Wait a second, then hold the title "Game over" for 3 seconds. If the player left the app, open it. It shows Home if the phone closed it, or else the screen where the player stopped. On Home, hold the title "Smashwell" instead. If Paused is open, tap **Home**. If a run is still moving, press Back once, which opens Paused, wait a second and tap **Home**. This gives the run up, and it counts for nothing. Back on Paused goes on with the run instead: if that happens, press Back again. Do not tap **Restart** or **Play**.
4. Write down the player's line. 1 or more replays means they chose to play again, unless someone asked them to. If "reopened" or "broken" is above 0, decide from what you saw. "Reopened" counts taps on Play on Home after a finished run. Game over, Home, Play counts there and not as a replay, although the player may have chosen to play again. Runs given up with Home or Restart in Paused count for nothing, and the new run that Restart begins is not a replay. "Broken" counts runs that ended because something failed, and Play again after one is not a replay.
5. Tap **Next player**, then **Start player N**.
6. Do not uninstall the app or clear its data before all counts are written down. If the list shows a warning, write the counts down before going on.

If gate 1 fails, stop and ask the owner about Unity or Godot. `core` rules, level files and asset scripts are kept as the reference for the port.

### Music check on a phone (T025b, still open)

1. Install a release build: `flutter build apk --release`, then `flutter install --release`.
2. Run `adb shell setprop log.tag.SmashwellSound DEBUG`, `adb logcat -G 8M` and `adb logcat -c`.
3. Close the app fully, open it and tap Play at once. Music should come in within about 2 s.
4. Close it, open it, wait 20 s on Home, then play one run of over 2 minutes. Listen for a gap or click after each minute.
5. Run `adb shell "logcat -d -s SmashwellSound | grep -E 'join|music|frames'"`. It is good if it shows `2880000 of 2880000 frames`, 0 different samples and 0 underruns at each `join`, few lines with `corrected: true`, and no `waits for the decoder`.
6. Throws, breaks, gems and crashes must be easy to hear over the music.
7. Pause and resume, press Home and come back, and switch Music off and on in Paused.
8. Start music in another app, then play: ours must be silent, with its effects still heard.
9. Take a call during a run: music must stop and come back. Then try Bluetooth headphones.

## Reporting

State the command, the device and the measured result. Write "not run" for anything not run.
