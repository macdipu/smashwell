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

### Menu sounds

The screens play them through `MenuSounds` in `lib/app/audio/`. The buttons, rows and switches ask for it by themselves, so a new screen needs no call of its own.

- **Tap:** every button with a word, every switch and every row that opens a page. It sounds when the finger lifts, with what the press does.
- **Back:** the arrow, and Android back wherever it goes back, also from Paused to the countdown. A tap beside a dialog of the owner closes it like back, with the same sound. On Home it leaves the app, without a sound.
- **New record:** once, when Game over appears after a new best depth, 0.8 s after the end of the run. The last crash plays out below it and the music goes on fading out. It does not come again on the way back from Settings, nor later if another app was in front. It lasts 1.4 s, so it may still sound when the next run starts. It then fades out in 50 ms. Sounds of the last run may play out.
- **Silent:** a control that is off, and a press that does nothing.
- **In a run:** no menu sound at all. The pause button and Android back are silent, because a pause ends all sounds. The power-up button has only the sound of the power-up. Taps in the first 0.4 s make no sound.
- **Paused:** the sounds of the run end, but those of the panel can be heard. Resume, Restart and Home play out. A pause does not end a call or a short interruption, such as an assistant that speaks: the panel stays silent until that is over.
- **Sound switch:** it is heard when it goes on, not when it goes off.
- **Priority:** tap and back give way to every other sound, and a new record only to a crash and to a power-up that comes later.
- Android's own click for touches is turned off on every button, or it would sound beside ours, and in a run.
- **TalkBack:** Flutter tells it of a press together with that click, so `MenuSounds` does it instead, for each press that counts. That includes the silent round buttons of a run.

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

- Sound: the percentile from 8, plus the latency, plus one period. Leave out heartbeats if there were any, and the menu sounds, which have `step 0`.
- Vibration: the percentile from 9.
- Shake: the percentile from 10, plus the percentile from 7.

All times start at the beginning of the simulation step. Sound and vibration end when Android's call returns, and the shake when the first picture that shows it is drawn. This leaves out the speaker, Bluetooth, the vibration motor and how fast the screen lights up. A slow-motion video with sound shows the whole delay.

Loading gives up when no sound came for 10 s, not 10 s after it began: on an emulator that just started, the 21 other files took 16 s. The rest would be silent until the app starts again.

To see whether loading sounds slows the game, compare "lowest in the first 10 s" of the first run, while the copies at other pitches load, with the same number after Play again, when nothing loads.

## Music (25 loops)

Music must use Android's game audio type, not media. Otherwise the game takes its own music for another app's.

- 96 BPM, 4 beats per bar, 24 bars, exactly 60 seconds. A 30-second room is 48 beats.
- Soft pads, plucks and light percussion, which suit generated tones.
- All worlds use C major pentatonic or A minor pentatonic, so chimes always fit.
- Worlds 1 to 4 are sparse, 5 to 8 add rhythm, and 9 to 12 are full. Worlds 13 to 24 do the same again in groups of four, with one lead tone of their own each: soft bell, paper-like pluck, wooden tap, low string, buzz, stone chime, dry flute-like tone, glassy pad, pulse, music box, slow organ, bright brass-like tone.
- Room 1 of Endless plays `music_w00`. Each later room plays the loop of the world whose kit gives its ground, or `music_w00` if that world has no loop yet. A test run that starts in Endless (`WORLD=0`, never in a release build) begins with the loop of world 1, until that of Endless has loaded.
- Write loops at about 96 kbit/s, 0.72 MB each, so that 25 take 18 MB.
- Cross-fade over 2 s between worlds.
- Loops are 48 kHz stereo Ogg Vorbis of exactly 2,880,000 samples. `make_music.py` holds each world as data. `lib/instruments.py` mixes on a ring, so tails and echo go on at the start.
- An ordinary Vorbis file of a loop clicks quietly where it joins, because its two ends are in different blocks. `lib/music.py` cuts the file so that it starts and ends in the middle of the same block. Never save a loop again with another program: that brings the click back.
- Calm rooms lower the percussion by lowering the volume of the whole track by 4 dB, within 1 s. The calm room is room 3 of every world. Endless has none.

### The loops so far

| World | Idea | Lead | Rhythm |
| --- | --- | --- | --- |
| w01 Dawn Well | Warm, rises once and sinks back | Harp, strings | Loose half beats, soft drum |
| w02 Moss Valley | Dark drone, a clearing in the middle | Thumb piano, wooden flute | Steps of 3, 3 and 2 half beats |
| w03 Lantern Deep | A boat that rocks by a village | Concertina over a gut guitar | Low on beats 1 and 3, chord on 2 and 4 |
| w04 Tide Lights | Chords and waves that come in and draw back every 2 bars. The emptiest | Vibes | No drum. Single notes, far apart |
| w05 Ember Core | Dry, low and driving over a pulsing drone | Dark lute that repeats notes fast | Quarter beats on tuned drums |
| w06 Star Floor | Floats over a very low tone | Theremin | Electric quarter beats that turn in threes over the bars |
| w07 Frost Vault | High, clear and brisk, with almost nothing low | Hammered dulcimer over plucked fiddles | Quick half beats, rolls |
| w08 Clockwork Drop | A machine that starts wheel by wheel. It jams in bars 11 and 12 | Bassoon in short, limping notes | Damped strings that repeat every 5, 7 and 3 steps against the bar, ticks, steam on beats 2 and 4 |
| w09 Mirror Hall | The tune and its reflection: right as written, left upside down. Bars 13 to 24 are bars 12 to 1 backwards | Two felt pianos | Even half beats that open and close, soft low beats |
| w10 Storm Throat | Dark, rough and full. In bars 17 to 19 it falls into the eye of the storm | Wild fiddle over rough low strings | Pushes a quarter beat before beat 3, great drums, thunder that rolls up to the bar |
| w11 Coral Night | Warm, with a lilt. Bars 17 to 20 dive to the bottom | Steel pan | Chords on every off beat, bubbles, a bass that leaves gaps |
| w12 Glass Heart | Grows every 4 bars from a heart and a choir to the great bars 17 to 20 | Choir on "ah" | A heart that beats twice and rests, harp in half beats |
| w00 Endless | Steady and light, with no climax, to bear many repeats. Chords last 2 or 3 bars, and the rhythm of the piano comes back after 5 | Electric piano, with a few words from a clarinet | A bass that walks on every beat, brushes |

### What the checks refuse

`check.py` measures the decoded file. Besides length, loudness, peaks, size, the loop point, repeats, the scale, the level above 2 kHz and likeness to other loops, these faults are refused anywhere in a loop:

| Fault | Limit | Worst of the 13 loops |
| --- | --- | --- |
| Click | A corner in the wave at most 6 times as sharp as the sharpest within 5 ms | 4.1 (w05) |
| Crackle, clicks that hide each other | A corner at most 8 times as sharp as the usual one within 10 ms | 6.0 (w05) |
| Short gap | One channel at most 20 dB under the sound on both sides, in 5 ms | 15.3 (w03) |
| Long gap | One channel at most 35 dB under the mean of the loop, in 5 ms | 29.1 (w08) |
| Off the beat | At least 50% of the attacks on a quarter beat at 96 BPM (from 10 ms before to 26 ms after it), and 40% in every 4 bars. Chance gives 27% | 61%, 53% (w04) |
| Wrong start | The strongest attacks of the bar are on beat 1 | Beat 1 |
| Lost in mono | At most 2 dB less on one speaker, and 6 dB in any third of an octave | 1.6, 4.5 (w04) |
| Wrong note | A tone out of the scale at most -17 dB compared with the loop within 0.6 s, and -28 dB held for 10 s. Tones between two notes count only when held | -21.5 (w02), -29.2 (w00) |

The loop is measured as a ring, so clicks and gaps at the loop point count too. The worst values hold wherever the loop starts.

What they cannot find:

- A shift of less than about 25 ms, of only 1 or 2 bars by 80 ms, or of 4 calm bars that have hardly any attacks.
- A dip that is no silence, such as 15 dB for 200 ms or 25 dB for 300 ms.
- A gap of less than about 15 ms, unless its ends click.
- Clicks of 0.01 to 0.02 of full scale in loops with many hard attacks or a full sound (w02, w04, w06, w07).
- Clicks about every 2.5 ms or faster. They are a buzz, and no longer stand out from each other.
- A short wrong note under 300 Hz without partials.
- A tone between two notes that lasts less than about 5 s, is more than 18 dB under the loop, or is less than about 30 cents off its note.
- A wrong note that is also the third or fifth partial of a louder note of the scale, such as B over E.
- Whether the music is pleasant.

A held tone without vibrato can lose one note to the echo of its own room, as the clarinet of Endless did: E4 was gone and its third partial, a B, was refused. Give such a lead less echo.

Deep drums must keep their pitch and ring for about a second. A short or sliding low beat spreads over the notes beside its own, and then too little of the loop is in the scale.

### Playing it

`MusicService` in `lib/app/audio/` decides what plays, and `MusicTrack.kt` plays it.

- **When:** only while a run goes on. Home, Settings, Paused, the countdown and game over have no music. At the end of a run it fades out in 2 s, over game over too. It is silent at once when the run is paused, given up or breaks down, or the app is left.
- **Where in the loop:** the first beat is the first step of a run, so a new run starts at the beginning, and after a pause the music goes on where the run does. A new world goes on at the same beat in its own loop.
- **Which loop:** `shippedLoops` lists the worlds that have a file. Another world has the loop of the last world before it that has one. The loop of the next world loads from room 5 on, 60 s before the border, and is not heard before it. If it is not ready at the border, the old one plays until all of it is, also after a pause.
- **Loops in Endless:** a room may be shorter than a load, so one loop loads at a time, for the room in which it will be ready by the time that the last load took. The rooms before that keep the loop that plays. In simulated runs with rooms of 30 s and another loop in each, every room had its own loop if a load took up to 27 s, about 5 of 6 rooms at 31 s, up to 15 s late, 2 of 3 at 40 s, half at 55 s and a third at 80 s. A loop that is ready after its room is freed and not heard. One that fails leaves the one before. Not measured on a phone.
- **Volume:** `MusicService.level`, -12 dB, on top of the files. Music is then at -28 LUFS, and its loudest 0.4 s between -24.5 (world 6) and -22 (world 2). In the same measure, mono effects from two speakers are 3 dB above their files: throw -27, break -17, gem -15, crash -11. Calculated from the files, not judged by ear yet.
- **Other apps:** a call or a short interruption makes music silent, like the sounds. If another app plays music when ours would start, or takes the sound for good, ours stays silent until the next start. The sounds go on.
- **Memory:** a loop is decoded once, 11.5 MB. Two are held from room 5 to the end of the change of worlds, or while the last one fades out after a run, and normally never three: the next loop waits until that of its own world is there. A review found three for a while only when a loop took about 2 minutes or more to load, and for up to 2 s in fade-outs. In Endless two are held most of the time, because the loop of the next room loads as soon as the last one has faded out. The old one is freed after the change, and the next one when the run ends or starts again. One is 4% of the limit of 300 MB, two are 7.7%. A decoder that runs along would need an exact restart in each round, and that differs between phones. Music that is off holds nothing, and a load that is no longer needed is given up.
- **Loading:** after everything that the first run needs. A run never waits for it. The first loop plays while it is still being decoded: it comes in when 2 s more than the run needs are there, and the decoder is fast enough to stay ahead. If the music still catches up, it fades out and comes back at the right place. A file that fails is tried again in the next run. On the emulator with Android 11, a loop takes 25 to 55 s at the start of the app and 31 s in a run. The loop of world 2 was ready about 28 s before the border. Not measured on a phone.

### Measuring the loop

So far this was only measured on an emulator, never on a phone. Do not call the loop free of gaps on a phone before its log shows `2880000 of 2880000 frames`.

Prepare as in steps 1 to 3 above, wait 20 s on Home, then play a run of over 2 minutes. Then:

`adb shell "logcat -d -s SmashwellSound | grep -E 'join|music|frames'"`

- `join`: compares the samples that Android took with the loop. Good are 0 samples that differ, 0 underruns, and from the second join on 2880000 frames after the last and an output within 1000 us of the clock. `frames decoded` must be 2880000: with fewer, the rest of the loop is a real gap, which the comparison cannot see.
- `ms ahead`: how far the music is from the run before each beat. `corrected: true` should be rare: it means that the run lost steps in a frame of more than 83 ms, that the sound started later or earlier than expected, or that the two clocks of the phone differ. In the simulation that made 1 jump in 5.5 minutes at a difference of 0.01%, one in about 2 minutes at 0.02%, and 3 in 5.5 minutes at 0.03%, the first after 40 s.
- `answers ... us apart`: how uneven Android's times for the sound are in the first 1.2 s of a start. Over 60000 us they may cause needless jumps.
- `decoded in`: how long the loop took to load, and how many frames it gave. A warning with `frames decoded, not 2880000` means that this phone's decoder leaves some out.
- `music comes in`: how long after the start of the run the music is heard. Aim for 2 s, also when Play is tapped right after the app starts.
- `music waits for the decoder`: should never come.

## Beat timing

- Beats come from simulation time, not from the audio player.
- Moving panes stay within 50 ms of the beat that is heard. To keep that, music that is more than 25 ms from the simulation is corrected. The other 25 ms are for the parts of a step that the player is not told of, up to 17 ms, and for what drifts until the correction is heard.
- It jumps 78 ms before the next beat, half of a quarter beat, with a fade of 20 ms. Most notes begin on quarter beats, so a short jump there seldom repeats one. Measured with jumps of 26 ms, a note came twice at 0 to 6% of the places in w05, w06, w07, w08 and w10, at 11 to 40% in w00 to w03, w09, w11 and w12, and at 61% in w04, which has many notes between the quarter beats. On the beat itself it was 68 to 98%. A jump of more than 50 ms may also repeat a quarter beat.
- The time counts when it is heard, by Android's own measure. Each answer may be wrong: on the emulator some were, by up to 0.5 s and for up to half a second. So the middle one of the last 61 answers counts, which are those of about 1.2 s. If the sound really comes later from some time on, that is noticed after 0.6 s, and the music is right again after 1 to 1.3 s in all, or 2.6 to 3.8 s on a phone too busy to ask as often. A time that is wrong for longer than that moves the music. The time of the simulation is that of the frame, not that of the call, which comes later on a busy phone.
- A frame that takes more than 83 ms makes the run lose steps. The music is told at once, or for a single step within half a second, and is back within 50 ms after the 0.25 s that the player holds ready, the delay of the sound output and at most one beat: about 1 second. It may also be further off after a change of the sound delay, as above, and in the first 1.5 seconds after a start: how long the sound takes to start is a guess the first time, and measured for the next. That works up to 0.5 s; a slower output, as on the emulator, is off after each start.
- Panes are drawn one step (17 ms) late, and the phone needs some more time to show a picture. This is not taken into account, because only a phone can tell how long it takes. Android's measure may also leave out Bluetooth headphones.
- There is no limit to the number of jumps, only one for each beat. A phone that keeps losing steps makes many. Fewer were tried, with one in a bar unless the music is 50 ms off: with one lost step a second that saved 15% of the jumps, but the music was too far off for 7% of the time instead of 0.02%.
- One lost step a second may bring the music up to 67 ms away for less than a tenth of the time, if other frames are late too. A run that loses a step in every frame, at 10 frames a second, is never in time.
- Pausing stops both. Feather does not change the tempo.

## Levels

Aim for -16 LUFS for music and peaks at or below -1 dBFS for all files. Music lowers by 6 dB for 0.5 s on a crash.
