"""Makes the music loops. Worlds 1 and 2 are written so far.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_music.py -- --world w01 --out build/assets

Every loop is 24 bars of 4 beats at 96 BPM, 2,880,000 samples. It is mixed on a ring, so notes
and echo that ring past the end continue at the start. See lib/instruments.py.

To add a world, add a World to WORLDS. It is a list of chords and a list of layers. Each layer
has an instrument from lib/instruments.py, says what to play and how loud, so a new lead tone is
one new function there. The checks in lib/music.py work for every world.

How notes are written:
    chords    "1-2 C3 G3 D4 E4" holds four notes in bars 1 and 2.
    tune      {9: "0 E4, 1.5 G4, 3 -"} plays E4 on beat 0 of bar 9 until G4 on beat 1.5, which
              ends at the rest on beat 3. A note without a next one lasts to the end of its bar.
    chord     The same with places in the bar's chord: 0 is its lowest note, 4 of four notes is
              the lowest again an octave up.
    beats     {5: "..x...X."} spreads the characters evenly over the bar. X is a loud beat.
A key such as "5-8" is several bars. With two patterns, "5-8": (a, b), bars take turns.
"""

import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import blender_tools as tools  # noqa: E402
import instruments as play  # noqa: E402
import music  # noqa: E402
import sounds  # noqa: E402

PEAK_DB = -1.6  # Leaves room for the changes Vorbis makes.
LETTERS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


@dataclass
class Layer:
    """One part of a loop. Exactly one of pads, tune, chord, beats and drops is set."""
    play: callable
    level: float  # Loudness in LUFS of this part alone, before the whole is set to -16.
    pads: str = ""  # Bars in which it holds the whole chord, such as "1-24".
    tune: dict = field(default_factory=dict)
    chord: dict = field(default_factory=dict)
    beats: dict = field(default_factory=dict)
    drops: dict = field(default_factory=dict)  # {"1-4": 3}: that many in random places.
    notes: str = ""  # What drops choose from.
    note: str = "C4"  # For beats.
    octave: int = 0  # Moves all notes.
    pan: float = 0.0
    spread: float = 0.0  # Each note is up to this much further left or right.
    echo: float = 0.3  # How much goes to the room.
    loose_ms: float = 6.0  # Notes come up to this much late. Never early.
    bright: dict = field(default_factory=dict)  # From which bar on. 0.4 before the first.
    gains: dict = field(default_factory=dict)  # The same in dB, 0 before the first.


@dataclass
class World:
    chords: list
    layers: list
    room_s: float
    room_dark_hz: float


# --- Worlds --------------------------------------------------------------------

# Dawn Well: above the clouds before sunrise. Warm C major. It rises to one bright place in bars
# 17 to 20, where the bass climbs, and sinks back.
RISING = "0.5 1, 1 2, 1.5 3, 2.5 4, 3 5"
FLOATING = "0 0, 1.5 2, 2 3, 3.5 5"
DAWN = World(
    chords=["1-2 C3 G3 D4 E4", "3-4 A2 G3 C4 E4", "5-6 C3 G3 D4 E4", "7-8 G2 G3 A3 D4",
            "9-10 C3 G3 C4 E4", "11-12 A2 G3 C4 E4", "13-14 D3 A3 D4 G4", "15-16 G2 G3 D4 A4",
            "17 A2 A3 C4 E4", "18 C3 G3 C4 E4", "19 D3 A3 D4 G4", "20 E3 G3 C4 G4",
            "21-22 A2 G3 C4 E4", "23-24 G2 G3 C4 D4"],
    layers=[
        Layer(play.warm_pad, -23, pads="1-24", spread=0.5, echo=0.5,
              bright={1: 0.45, 9: 0.5, 13: 0.65, 17: 0.9, 21: 0.55, 23: 0.45},
              gains={1: 1.5, 5: 1, 13: 0.5, 17: 0, 21: 1, 23: 1.5}),
        Layer(play.round_bass, -24, octave=0, echo=0.1,
              chord={"5-16": ("0 0", "0 0, 2.5 0, 3 -"), "17-20": "0 0, 2.5 0",
                     "21-22": "0 0, 3 -"},
              gains={5: -1, 9: 0, 17: -1, 21: -1}),
        Layer(play.harp, -23, spread=0.6, echo=0.45, pan=0.15,
              chord={"1-3": ("0 1, 1 2, 2.5 4", "1 3, 2 5"), 4: "0.5 1, 1.5 2, 3 4",
                     "5-8": (FLOATING, RISING), "9-16": ("1 1, 2 3, 3.5 4", "0.5 2, 1.5 3, 3 5"),
                     "17-20": ("0 0, 0.5 1, 1 2, 1.5 3, 2 4, 2.5 5, 3 6, 3.5 5",
                               "0 0, 0.5 2, 1 3, 1.5 4, 2 6, 2.5 5, 3 4, 3.5 3"),
                     "21-22": (FLOATING, RISING), "23-24": ("0 1, 1 2, 2.5 4", "0.5 3, 2 5, 3 4")},
              bright={1: 0.7, 2: 0.4, 17: 0.8, 21: 0.4},
              gains={1: 3.5, 5: 2.5, 9: -3, 17: -3, 21: 2}),
        Layer(play.harp, -19, echo=0.4, pan=-0.2, bright={9: 0.5, 17: 0.9, 21: 0.4},
              gains={13: -0.5, 17: -1.5, 21: 0},
              tune={9: "0 E4, 1.5 G4, 2.5 A4", 10: "0 G4, 3 D4",
                    11: "0 E4, 1.5 G4, 2.5 C5", 12: "0 A4, 2.5 G4, 3 E4",
                    13: "0 D4, 1.5 G4, 2.5 A4", 14: "0 D5, 2 C5, 3 A4",
                    15: "0 G4, 1.5 A4, 2.5 D5", 16: "0.5 C5, 2 G4",
                    17: "0 A4, 1.5 C5, 2.5 E5", 18: "0 D5, 1.5 C5, 2.5 G4",
                    19: "0 A4, 1.5 C5, 2.5 D5", 20: "0 E5, 2 D5, 3 C5",
                    21: "0 C5, 2 G4", 22: "0 E4", 23: "1 D4, 2.5 G4"}),
        Layer(play.strings, -25, echo=0.5, pan=0.25,
              tune={"13": "0 A4", "14": "0 G4", "15": "0 A4", "16": "0 G4, 2 A4",
                    "17": "0 C5", "18": "0 G4, 2 C5", "19": "0 D5", "20": "0 E5, 2 G4",
                    "21": "0 E4"},
              bright={13: 0.3, 17: 0.8, 21: 0.3}, gains={13: -1, 17: -1.5, 21: -3}),
        Layer(play.shaker, -41, echo=0.15, pan=0.3, loose_ms=8,
              beats={"7-16": ("..x...x.", "..x...xx"), "17-20": ".xXx.xXx", "21-22": "..x...x."}),
        Layer(play.soft_drum, -28, echo=0.05,
              beats={1: "x...", "9-16": "X...x...", "17-20": ("X...x..x", "X...x..."), 21: "X..."}),
    ],
    room_s=3.0, room_dark_hz=4500)

# Moss Valley: a damp forest at night. Dark A minor over a drone. A thumb piano turns in steps of
# 3, 3 and 2 half beats. In bars 17 to 20 it stops, a clearing with a flute and drops of water,
# and then everything comes back.
TURNING = ("0 0, 1.5 2, 3 1", "0 0, 1.5 3, 2.5 2, 3 1")
ANSWER = ("0.5 6, 1 5, 2 7, 3.5 6", "0.5 5, 2 6, 2.5 7, 3.5 5")
MOSS = World(
    chords=["1-4 A2 E3 G3 A3", "5-6 A2 E3 G3 C4", "7-8 G2 D3 G3 C4", "9-10 A2 E3 A3 C4",
            "11-12 D3 A3 C4 D4", "13-14 G2 D3 A3 C4", "15-16 A2 E3 G3 A3", "17-18 C3 G3 A3 E4",
            "19-20 E3 A3 D4 E4", "21-22 A2 E3 A3 C4", "23 G2 D3 G3 C4", "24 A2 E3 G3 A3"],
    layers=[
        Layer(play.hollow_pad, -24, pads="1-24", spread=0.6, echo=0.5,
              bright={1: 0.2, 9: 0.5, 17: 0.9, 21: 0.5, 24: 0.2},
              gains={1: 0, 9: 0, 17: 3, 21: 0}),
        Layer(play.kalimba, -20, octave=1, pan=-0.25, echo=0.25, loose_ms=9, spread=0.1,
              chord={"1-16": TURNING, "21-24": TURNING}, bright={1: 0.2, 5: 0.5, 21: 0.7, 24: 0.2},
              gains={1: 2.5, 5: 1.5, 9: -1.5, 21: -0.5, 24: 1.5}),
        Layer(play.kalimba, -25, pan=0.4, echo=0.35, loose_ms=9, spread=0.1,
              chord={"5-8": ANSWER, "13-16": ANSWER, "21-23": ANSWER}),
        Layer(play.plucked_bass, -23, echo=0.08,
              chord={"5-16": ("0 0, 1.5 0, 3 1", "0 0, 3 0"), "21-23": ("0 0, 1.5 0, 3 1",
                                                                         "0 0, 1.5 0, 3 0"),
                     24: "0 0"}),
        Layer(play.flute, -19.5, echo=0.5, pan=0.1, loose_ms=12,
              tune={9: "0 E4, 2.5 G4, 3.5 A4", 10: "0 A4, 3 -",
                    11: "0 G4, 1 E4, 2 D4", 12: "0 E4, 3.5 -",
                    13: "0 D4, 1.5 E4, 2.5 G4", 14: "0 A4, 2 D4, 3.5 -",
                    15: "0 E4, 1.5 D4, 2.5 C4", 16: "0 A3, 3.5 -",
                    17: "1 C5", 18: "0 A4, 2 G4", 19: "0 E4, 3 -", 20: "1 D4, 2 E4",
                    21: "0 E4, 1.5 G4, 2.5 A4", 22: "0 C5, 1.5 A4, 3.5 -",
                    23: "0 G4, 1.5 E4, 2.5 D4", 24: "0 A3, 3 -"},
              bright={17: 0.7, 21: 0.5}, gains={17: -0.5}),
        Layer(play.water_drop, -33, echo=0.8, spread=0.8, loose_ms=20, notes="G4 A4 C5 D5",
              drops={"1-4": 1, "7-8": 1, "17-20": 3, 24: 1}),
        Layer(play.shaker, -44, echo=0.2, pan=0.3, loose_ms=10,  # Leaves that move a little.
              beats={"7-16": (".x..x..x", ".x..x.x."), "21-23": ".x.xx.x."}),
        Layer(play.log_tap, -33, note="G4", echo=0.25, pan=0.5, loose_ms=8,
              beats={"5-8": "...x..x.", "9-16": ("...x..x.", "...x.xx."), "21-23": "..xx.xx."}),
        Layer(play.frame_drum, -27, echo=0.12, pan=-0.1,
              beats={"9-16": ("X..x..x.", "X.....x."), "21-23": "X..x..x.", 24: "X..."}),
    ],
    room_s=1.9, room_dark_hz=4000)

WORLDS = {"w01": DAWN, "w02": MOSS}


# --- From text to notes --------------------------------------------------------

def number(name):
    """60 for C4. Only notes that fit the gem chimes are allowed."""
    match = re.fullmatch(r"([A-G])(\d)", name)
    if not match or LETTERS[match[1]] not in music.SCALE:
        sys.exit(f"ERROR: {name!r} is not a note of the scale")
    return 12 * (int(match[2]) + 1) + LETTERS[match[1]]


def bars_of(key):
    """Bars counted from 0: "5-8" is 4, 5, 6 and 7."""
    first, _, last = str(key).partition("-")
    result = range(int(first) - 1, int(last or first))
    if not 0 <= result.start < result.stop <= music.BARS:
        sys.exit(f"ERROR: there are no bars {key}")
    return result


def by_bar(patterns):
    """{bar: pattern}. Bars take turns if there are several patterns."""
    result = {}
    for key, value in patterns.items():
        turns = (value,) if isinstance(value, (str, int)) else value
        for i, bar in enumerate(bars_of(key)):
            result[bar] = turns[i % len(turns)]
    return result


def chords_of(world):
    """[(first bar, bars, notes)], which must fill the loop exactly."""
    result = []
    for text in world.chords:
        key, *names = text.split()
        bars = bars_of(key)
        result.append((bars.start, len(bars), [number(name) for name in names]))
    if [bar for start, count, _ in result for bar in range(start, start + count)] != list(
            range(music.BARS)):
        sys.exit("ERROR: the chords do not fill the loop exactly once")
    return result


def steps(text):
    """[(beat, name, beats to the next one)] without the rests."""
    found = [(float(part.split()[0]), part.split()[1]) for part in text.split(",")]
    ends = [beat for beat, _ in found[1:]] + [music.BEATS]
    return [(beat, name, end - beat) for (beat, name), end in zip(found, ends) if name != "-"]


def at_bar(values, bar, otherwise):
    """The value of the last bar in `values` that is not after `bar`."""
    known = [key for key in values if key - 1 <= bar]
    return values[max(known)] if known else otherwise


def notes_of(layer, chords, dice):
    """Yields (bar, beat, note, beats held, loudness from 0 to 1) for a layer."""
    chord_at = {bar: notes for start, count, notes in chords
                for bar in range(start, start + count)}
    if layer.pads:
        wanted = bars_of(layer.pads)
        for start, count, notes in chords:
            if start in wanted:
                yield from ((start, 0, note, count * music.BEATS, 1) for note in notes)
    for bar, text in by_bar(layer.tune).items():
        yield from ((bar, beat, number(name), beats, 1) for beat, name, beats in steps(text))
    for bar, text in by_bar(layer.chord).items():
        notes = chord_at[bar]
        for beat, place, beats in steps(text):
            up, index = divmod(int(place), len(notes))
            yield bar, beat, notes[index] + 12 * up, beats, 1 if beat == 0 else 0.8
    for bar, text in by_bar(layer.beats).items():
        for i, mark in enumerate(text.ljust(8, ".")):
            if mark != ".":
                yield (bar, i * music.BEATS / max(8, len(text)), number(layer.note), 0.5,
                       1 if mark == "X" else 0.6)
    for bar, count in by_bar(layer.drops).items():
        names = layer.notes.split()
        for place in sorted(dice.choice(16, count, replace=False)):
            yield bar, place / 4, number(names[dice.integers(len(names))]), 0.5, 1


# --- Mixing --------------------------------------------------------------------

def track_of(layer, chords, dice):
    """One layer on a ring, at its own loudness."""
    track = np.zeros((music.LENGTH, 2))
    for bar, beat, note, beats, loud in notes_of(layer, chords, dice):
        sound = layer.play(dice, note + 12 * layer.octave, beats, at_bar(layer.bright, bar, 0.4))
        gain = loud * dice.uniform(0.85, 1) * 10 ** (at_bar(layer.gains, bar, 0) / 20)
        late = 0 if layer.pads else dice.uniform(0, layer.loose_ms / 1000)
        start = bar * music.BAR + round(beat * music.BEAT + late * music.RATE)
        side = layer.pan + dice.uniform(-layer.spread, layer.spread)
        play.add(track, sound * gain, start, max(-1, min(1, side)))
    return track * 10 ** ((layer.level - music.loudness(track)) / 20)


def mix(world, dice):
    chords = chords_of(world)
    dry, send = np.zeros((2, music.LENGTH, 2))
    for layer in world.layers:
        track = track_of(layer, chords, dice)
        dry += track
        send += layer.echo * track
    whole = dry + play.with_room(send, play.room(dice, world.room_s, world.room_dark_hz))
    # Nothing under 40 Hz, which only costs loudness, and no hiss above 14 kHz.
    return play.round_the_ring(whole, lambda hz: 1 / np.sqrt(
        (1 + (40 / np.maximum(hz, 0.01)) ** 8) * (1 + (hz / 14000) ** 8)))


def finish(job, loop):
    """Saves at -16 LUFS with low peaks, both measured in the saved file, in at most 0.72 MB."""
    path = job.output(".ogg")
    gain, top_db = 10 ** ((music.LOUDNESS - music.loudness(loop)) / 20), PEAK_DB
    rates = iter(music.BITRATES)
    bitrate = next(rates)
    for _ in range(40):
        try:
            music.write(path, play.limited(loop * gain, 10 ** (top_db / 20)), bitrate)
        except sounds.SoundError as error:
            sys.exit(f"ERROR: {job.name}: {error}")
        clip = sounds.read(path)
        if clip.size > music.WANTED_BYTES:
            bitrate = next(rates)
            continue
        loud, peak = music.loudness(clip.every), music.true_peak_db(clip.every)
        if abs(loud - music.LOUDNESS) <= 0.1 and peak <= sounds.MAX_PEAK_DB - 0.1:
            print(f"Wrote {path}: {music.describe(clip)}")
            return
        gain *= 10 ** ((music.LOUDNESS - loud) / 20)
        top_db -= max(0, peak - (sounds.MAX_PEAK_DB - 0.1))
    path.unlink()
    sys.exit(f"ERROR: {job.name}: cannot reach {music.LOUDNESS} LUFS with peaks under "
             f"{sounds.MAX_PEAK_DB} dBFS in {music.WANTED_BYTES} bytes")


def main():
    job = tools.start(__file__, lambda parser: parser.add_argument("--world", required=True))
    if job.args.world not in WORLDS:
        sys.exit(f"ERROR: {job.name}: make_music.py cannot make {job.args.world} yet, "
                 f"only {', '.join(WORLDS)}")
    dice = np.random.default_rng(job.random.getrandbits(64))
    finish(job, mix(WORLDS[job.args.world], dice))


main()
