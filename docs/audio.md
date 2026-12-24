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

**Playback:** vary pitch by up to 6% each time, except for gem chimes, streak chords, power-ups and menu sounds, which must stay in tune. Never play the same break file twice in a row, and play at most 8 sounds at once. Gem chimes use a pentatonic scale in the current music's key.

### Measuring the delay

The commands work in PowerShell, cmd and Git Bash. Use a release build on the lowest-spec phone.

**Prepare**

1. `adb shell setprop log.tag.SmashwellSound DEBUG`. It works in release builds and lasts until the phone restarts.
2. `adb logcat -G 8M`, then `adb logcat -c`.
3. `adb shell am force-stop com.chowdhuryelab.smashwell`, then `adb shell am start -n com.chowdhuryelab.smashwell/.MainActivity`. Tap Play at once.
4. Play several runs, one of them with Play again. Crash about 20 times.

**While a run plays and sounds are heard**

5. `adb shell "dumpsys media.audio_flinger | grep -E 'Output thread|HAL frame count|Sample rate:|Latency| yes '"`. On the output thread with the game's active tracks, read `Latency`, preferring rows marked `t`, and work out one period: HAL frame count divided by sample rate. An `F` in a track's type means the fast path is used.
6. `adb shell "dumpsys SurfaceFlinger --list | grep SurfaceView | grep BLAST"`. The name goes up to and including the `#` and its number. Leave out `RequestedLayerState{` in front, which newer Android versions add.
7. `adb shell "dumpsys SurfaceFlinger --latency '<name>' | awk 'BEGIN{while((getline l)>0){split(l,a);if(a[2]>a[1]&&a[2]<9e18)print (a[2]-a[1])/1000000}}' | sort -n"`. These are the milliseconds from handing over each of the last pictures to showing it.

**After the last game over, wait 2 s**

8. Sound, in microseconds: `adb shell "logcat -d -s SmashwellSound | grep 'sound .* after it began' | sed -E 's/.*, ([0-9]+) us after it began.*/\1/' | sort -n"`
9. Vibration, in microseconds: the same with `vibration` for `sound`.
10. Shake, in milliseconds: `adb shell "logcat -d -s flutter | grep 'shake drawn' | sed -E 's/.*drawn ([0-9.]+) ms.*/\1/' | sort -n"`
11. Loading: `adb shell "logcat -d -v time -s flutter SmashwellSound | grep -E 'copies: true|SMASHWELL RUN'"`

**Work out**

The lists are sorted. The 95th percentile of n lines is the line n/20 + 1 from the end, rounded down. Each of these must be at most 50 ms:

- Sound: the percentile from 8, plus the latency, plus one period. Leave out heartbeats if there were any.
- Vibration: the percentile from 9.
- Shake: the percentile from 10, plus the percentile from 7.

All times start at the beginning of the simulation step. Sound and vibration end when Android's call returns, and the shake when the first picture that shows it is drawn. This leaves out the speaker, Bluetooth, the vibration motor and how fast the screen lights up. A slow-motion video with sound shows the whole delay.

To see whether loading sounds slows the game, compare "lowest in the first 10 s" of the first run, while the copies at other pitches load, with the same number after Play again, when nothing loads.

## Music (25 loops)

Music must use Android's game audio type, not media. Otherwise the game takes its own music for another app's.


- 96 BPM, 4 beats per bar, 24 bars, exactly 60 seconds. A 30-second room is 48 beats.
- Soft pads, plucks and light percussion, which suit generated tones.
- All worlds use C major pentatonic or A minor pentatonic, so chimes always fit.
- Worlds 1 to 4 are sparse, 5 to 8 add rhythm, and 9 to 12 are full. Worlds 13 to 24 do the same again in groups of four, with one lead tone of their own each: soft bell, paper-like pluck, wooden tap, low string, buzz, stone chime, dry flute-like tone, glassy pad, pulse, music box, slow organ, bright brass-like tone.
- Endless plays its own loop, `music_w00`, in its first world. After that it plays the loop of the world whose walls it shows.
- Write loops at about 96 kbit/s, 0.72 MB each, so that 25 take 18 MB.
- Cross-fade over 2 s between worlds.
- Loops are 48 kHz stereo Ogg Vorbis of exactly 2,880,000 samples. `make_music.py` holds each world as data. `lib/instruments.py` mixes on a ring, so tails and echo go on at the start.
- An ordinary Vorbis file of a loop clicks quietly where it joins, because its two ends are in different blocks. `lib/music.py` cuts the file so that it starts and ends in the middle of the same block. Never save a loop again with another program: that brings the click back.
- Calm rooms lower the percussion by lowering the volume of the whole track by 4 dB.

## Beat timing

- Beats come from simulation time, not from the audio player.
- If music drifts more than 50 ms from the simulation, correct it at the next bar.
- Pausing stops both. Feather does not change the tempo.

## Levels

Aim for -16 LUFS for music and peaks at or below -1 dBFS for all files. Music lowers by 6 dB for 0.5 s on a crash.
