# Audio and vibration

A break must be heard and felt within 50 ms of impact. Sounds are made by scripts with Blender's `aud` module. It can generate sine, square, sawtooth and triangle tones, apply filters and volume envelopes, mix, and write files. See the [aud reference](https://docs.blender.org/api/current/aud.html).

If `aud` cannot make a sound well, calculate the samples in the same Blender Python script and save them as WAV. Do not use recorded samples.

## Sound effects (30 files)

| Event | Files | Character | Vibration |
| --- | --- | --- | --- |
| Throw | 2 | Soft click | None |
| Pane breaks | 6 | Bright burst, then small falling tinkles | Light |
| Thick glass cracks | 2 | Dull crack | Light |
| Gem breaks | 8 | Chime, one note higher per streak step | Light |
| Streak level gained | 3 | Short chord, higher per level | Medium |
| Crash | 2 | Low thud and glass | Strong |
| Power-up used | 3 | Rising tone, one per type | Medium |
| Balls at 5 or fewer | 1 | Soft heartbeat, repeated | None |
| Menu | 3 | Tap, back, new record | None |

**Glass recipe to start from:** a 5 ms noise burst, plus 8 to 14 sine tones between 2 and 9 kHz with uneven spacing, each fading over 80 to 600 ms, plus 5 to 10 quiet delayed tinkles. Vary every value by seed.

**Playback:** vary pitch by up to 6% each time, except for gem chimes and streak chords, which must stay in tune. Never play the same break file twice in a row, and play at most 8 sounds at once. Gem chimes use a pentatonic scale in the current music's key.

### Measuring the delay

1. Run `adb shell setprop log.tag.SmashwellSound DEBUG`. It works in release builds and lasts until the phone restarts.
2. Play, then run `adb logcat -d -s SmashwellSound`. The first time in each line runs from the start of the simulation step to Android's play call returning. Ignore heartbeats.
3. While sounds play, run `adb shell dumpsys media.audio_flinger`. On the output thread with the game's active tracks, read `Latency`, preferring rows marked `t`, and work out one period: HAL frame count divided by sample rate.
4. The delay is the 95th percentile from point 2, plus the latency, plus one period. An `F` in a track's type means the fast path is used.
5. This leaves out the speaker, Bluetooth and the vibration motor. A slow-motion video with sound shows the whole delay.

For vibration, only point 2 applies.

The shake of a crash has its own line, which needs no setting: `adb logcat -d -s flutter | grep "shake drawn"`. It runs from the start of the simulation step to the end of drawing the first picture that shows the shake. To add the way to the screen:

1. While a run plays, find the game's layer with `adb shell dumpsys SurfaceFlinger --list | grep SurfaceView`. Take the name that contains `(BLAST)`, up to and including the `#` and its number.
2. Still in the run, run `adb shell "dumpsys SurfaceFlinger --latency '<name>'"`. Each row is one of the last pictures, in nanoseconds: handed over, shown, and finished by the GPU.
3. The delay is the 95th percentile of the log lines, plus the 95th percentile of the second column minus the first. This leaves out how fast the screen itself lights up.

To see whether loading sounds slows the game, close the app, open it and tap Play at once. With the setting above, `adb logcat -d -v time -s flutter SmashwellSound` shows when the copies at other pitches were loaded ("copies: true"). Compare "lowest in the first 10 s" of that run with the same number after Play again, when nothing loads.

## Music (13 loops)

Music must use Android's game audio type, not media. Otherwise the game takes its own music for another app's.


- 96 BPM, 4 beats per bar, 24 bars, exactly 60 seconds. A 30-second room is 48 beats.
- Soft pads, plucks and light percussion, which suit generated tones.
- All worlds use C major pentatonic or A minor pentatonic, so chimes always fit.
- Worlds 1 to 4 are sparse, 5 to 8 add rhythm, and 9 to 12 are full.
- Cross-fade over 2 s between worlds.
- Calm rooms lower the percussion by lowering the volume of the whole track by 4 dB.

## Beat timing

- Beats come from simulation time, not from the audio player.
- If music drifts more than 50 ms from the simulation, correct it at the next bar.
- Pausing stops both. Feather does not change the tempo.

## Levels

Aim for -16 LUFS for music and peaks at or below -1 dBFS for all files. Music lowers by 6 dB for 0.5 s on a crash.
