"""Makes the music loops. Worlds 1 to 12 and Endless are written so far.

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


def steps(text):
    """[(beat, name, beats to the next one)] without the rests."""
    found = [(float(part.split()[0]), part.split()[1]) for part in text.split(",")]
    ends = [beat for beat, _ in found[1:]] + [music.BEATS]
    return [(beat, name, end - beat) for (beat, name), end in zip(found, ends) if name != "-"]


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

# Lantern Deep: a village on stilts over a black lake, late in a warm evening. A gut guitar rocks
# like a boat, low on beats 1 and 3 and with the chord on 2 and 4, and a concertina sings over
# it. Somebody walks over the boards now and then. In bars 13 to 16 little but the bellows is left.
ROCKING = ("0 0, 2 1", "0 0, 2 1, 3.5 1")
CHORDS_LOW, CHORDS_HIGH = ("1 2, 3 2", "1 2, 3 2, 3.5 2"), ("1 3, 3 3", "1 3, 2.5 3, 3 3")
LANTERN = World(
    chords=["1-2 A2 E3 A3 C4", "3-4 G2 D3 G3 C4", "5-6 C3 G3 C4 E4", "7-8 G2 D3 A3 D4",
            "9-10 A2 E3 G3 C4", "11 D3 A3 D4 E4", "12 G2 D3 G3 D4", "13-14 C3 G3 A3 E4",
            "15-16 E3 A3 D4 E4", "17-18 A2 E3 A3 E4", "19 C3 G3 C4 E4", "20 G2 D3 G3 D4",
            "21-22 D3 A3 C4 E4", "23 C3 G3 D4 E4", "24 G2 D3 G3 A3"],
    layers=[
        Layer(play.guitar, -20, echo=0.2, pan=-0.2, bright={1: 0.6, 5: 0.4, 13: 0.3, 17: 0.6},
              chord={"1-12": ROCKING, "13-16": "0 0", "17-24": ROCKING},
              gains={1: 1, 5: 0, 13: 0, 17: 0.5}),
        Layer(play.guitar, -24, echo=0.25, pan=0.3, loose_ms=9,
              chord={"1-12": CHORDS_LOW, "17-24": CHORDS_LOW}),
        Layer(play.guitar, -25, echo=0.25, pan=0.35, loose_ms=9,
              chord={"1-12": CHORDS_HIGH, "17-24": CHORDS_HIGH}),
        Layer(play.concertina, -27, pads="1-24", echo=0.35, spread=0.4, loose_ms=0,
              bright={1: 0.4, 5: 0.1, 13: 0.6, 17: 0.15}, gains={1: 5, 5: 0, 13: 6, 17: 0}),
        Layer(play.concertina, -20, echo=0.4, pan=0.1, loose_ms=9,
              bright={5: 0.3, 17: 0.55, 21: 0.4}, gains={13: -3, 17: 0},
              tune={5: "0 E4, 1 G4, 2 A4", 6: "0 G4, 3 E4", 7: "0 D4, 2 A4, 3 G4", 8: "0 D4, 3 -",
                    9: "0 C4, 1 E4, 2 G4", 10: "0 A4, 2 G4, 3 E4", 11: "0 A4, 1 G4, 2 E4",
                    12: "0 D4, 3 -", 16: "2 E4, 3 G4",
                    17: "0 C5, 2 A4", 18: "0 E5, 2 C5, 3 A4", 19: "0 G4, 1 A4, 2 C5",
                    20: "0 D5, 2 A4, 3 G4", 21: "0 A4, 2 C5", 22: "0 A4, 1 G4, 2 E4",
                    23: "0 D4, 1 E4, 2 C4", 24: "0 D4, 3 -"}),
        Layer(play.concertina, -26, echo=0.4, pan=-0.35, loose_ms=12, bright={17: 0.3},
              tune={17: "0 E4", 18: "0 A4, 2 E4", 19: "0 E4, 2 G4", 20: "0 G4, 2 D4",
                    21: "0 E4", 22: "0 D4, 2 C4"}),
        Layer(play.log_tap, -34, note="A3", echo=0.5, pan=0.6, spread=0.2, loose_ms=12,
              beats={"4": "..x.x.x.", "7-8": ("....x.x.", "x.x....."), "13-16": ("x.x.x...",
                                                                               "..x.x..."),
                     "23-24": ("....x.x.", "x.x.....")}),
        Layer(play.soft_drum, -29, echo=0.05, beats={"5-12": "X...x...", "17-23": "X...x..."}),
    ],
    room_s=1.5, room_dark_hz=3500)

# Tide Lights: a wide shore under a full moon, with the sea far out. No drum at all. Chords come
# in and draw back every two bars, a small wave with each, and single notes of vibes stand far
# apart. The emptiest loop of all.
TIDE = World(
    chords=["1-2 D3 A3 D4 E4", "3-4 C3 G3 D4 E4", "5-6 G2 D3 A3 D4", "7-8 A2 E3 A3 D4",
            "9-10 D3 A3 C4 E4", "11-12 G2 G3 C4 E4", "13-14 E3 G3 D4 A4", "15-16 A2 E3 C4 G4",
            "17-18 C3 G3 E4 A4", "19-20 D3 A3 E4 G4", "21-22 G2 D3 G3 E4", "23-24 A2 E3 A3 D4"],
    layers=[
        Layer(play.tide_pad, -20, pads="1-24", spread=0.6, echo=0.5,
              bright={1: 0.3, 9: 0.5, 13: 0.8, 21: 0.4},
              gains={1: 0, 13: -0.5, 21: 0}),
        Layer(play.deep, -24, echo=0.1, chord={f"{bar}": "0 0" for bar in range(1, 25, 2)}),
        Layer(play.vibes, -20, echo=0.6, pan=-0.15, spread=0.35, loose_ms=8,
              bright={1: 0.4, 13: 0.8, 21: 0.4},
              tune={1: "0 A4, 3 E4", 2: "2 D4", 3: "0 G4, 2 E5", 4: "1 D5",
                    5: "0 D5, 3 A4", 6: "2 G4", 7: "0 E4, 1 A4", 8: "0 D5",
                    9: "0 E5, 2 C5", 10: "1 A4, 3 E4", 11: "0 C5, 3 G4", 12: "2 E4",
                    13: "0 D5, 1 G5", 14: "0 E5, 3 D5", 15: "0 C5, 2 G5", 16: "1 E5, 3 A4",
                    17: "0 A5, 3 G5", 18: "1 E5", 19: "0 G5, 2 D5", 20: "0 A4, 3 E5",
                    21: "0 D5, 2 G4", 22: "2 E4", 23: "0 A4, 1 D5", 24: "2 E4"}),
        Layer(play.vibes, -26, echo=0.7, pan=0.45, spread=0.2, loose_ms=8, octave=1,
              chord={"13-20": ("2.5 1, 3 2", "0 3, 1.5 1")}),
        Layer(play.surf, -31, echo=0.3, spread=0.7, loose_ms=0, note="C4",
              tune={bar: "0 C4" for bar in range(1, 25, 2)},
              gains={1: 0, 9: -2, 13: 1, 21: 0}),
        Layer(play.water_drop, -36, echo=0.8, spread=0.8, notes="A4 D5 E5",
              drops={3: 1, 8: 2, 12: 1, 16: 1, 22: 2}),
    ],
    room_s=3.6, room_dark_hz=3800)

# Ember Core: a cracked lava plain at night. Low, dry and driving: deep tuned drums in quarter
# beats, a drone that pulses, and a dark lute that repeats notes fast. In bars 13 to 16 the
# drums stop but for one, and the embers crackle.
RUNNING = ("0 0, 0.5 0, 0.75 1, 1.5 0, 2 2, 2.5 1, 3 0, 3.5 1",
           "0 0, 0.5 0, 0.75 1, 1.5 3, 2.25 2, 2.5 1, 3 0, 3.25 0, 3.5 1")
EMBER = World(
    chords=["1-4 A2 E3 A3 D4", "5-6 A2 E3 A3 C4", "7-8 G2 D3 G3 A3", "9-10 A2 E3 G3 C4",
            "11-12 D3 A3 C4 D4", "13-14 E3 A3 D4 E4", "15-16 D3 A3 D4 E4", "17-18 A2 E3 A3 C4",
            "19 C3 G3 C4 D4", "20 D3 A3 C4 D4", "21-22 G2 D3 G3 C4", "23-24 A2 E3 A3 D4"],
    layers=[
        Layer(play.embers, -22.5, pads="1-24", octave=0, spread=0.35, echo=0.15,
              bright={1: 0.2, 5: 0.3, 13: 0.1, 17: 0.5, 23: 0.2}, gains={13: 2, 17: 0}),
        Layer(play.lute, -20, echo=0.12, pan=-0.2, loose_ms=4,
              chord={"1-12": RUNNING, "15-16": "0 0, 0.5 0, 0.75 0, 1.5 1", "17-24": RUNNING},
              bright={1: 0.5, 5: 0.35, 13: 0.4, 17: 0.5}, gains={1: 2.5, 5: 0}),
        Layer(play.lute, -21, echo=0.3, pan=0.25, loose_ms=4, bright={5: 0.4, 13: 0.3, 17: 0.7},
              tune={5: "0 A4, 0.75 A4, 1 A4, 1.5 G4, 2 E4", 6: "0 G4, 0.5 E4, 1 D4, 1.5 C4, 3 D4",
                    7: "0 D4, 0.75 D4, 1 D4, 1.5 E4, 2 G4", 8: "0 A4, 0.5 G4, 1.5 D4",
                    9: "0 C5, 0.75 C5, 1 C5, 1.5 A4, 2 G4", 10: "0 A4, 0.5 G4, 1 E4, 1.5 G4, 3 E4",
                    11: "0 D5, 0.75 D5, 1 C5, 1.5 A4, 2.5 C5", 12: "0 A4, 0.5 G4, 1.5 D4",
                    14: "0 E4, 2 D4", 16: "0 A4, 2 G4, 3 A4, 3.25 A4, 3.5 C5, 3.75 C5",
                    17: "0 E5, 0.75 E5, 1 E5, 1.5 D5, 2 C5, 3 A4",
                    18: "0 C5, 0.5 A4, 1 G4, 1.5 E4, 2.5 G4, 3 A4",
                    19: "0 G4, 0.75 G4, 1 C5, 1.5 D5, 2 E5, 3 D5",
                    20: "0 D5, 0.25 D5, 0.5 C5, 1 A4, 1.5 C5, 3 A4",
                    21: "0 G4, 0.75 G4, 1 G4, 1.5 A4, 2 C5", 22: "0 D5, 0.5 C5, 1 A4, 1.5 G4"}),
        Layer(play.tom, -22, note="A2", echo=0.1, pan=-0.1, loose_ms=3,
              beats={"1-4": ("X.........x.....", "X.........x.x..."),
                     "5-12": ("X.....x...x.....", "X.....x...x.x..."), "13-16": "X...............",
                     "17-22": ("X.....x...x...x.", "X.....x...x.x.xx"),
                     "23-24": "X.........x....."}),
        Layer(play.tom, -26, note="D3", echo=0.15, pan=0.4, loose_ms=4,
              beats={"5-12": ("...x....x......x", "...x....x....x.x"),
                     "17-22": ("...x..x.x....x.x", "...x....x..x.x..")}),
        Layer(play.chain, -35, note="D5", echo=0.35, pan=0.55, loose_ms=5,
              beats={"3-4": "....x.......x...", "7-12": "....x.......x...",
                     "17-22": "....x.......x.x."}),
        Layer(play.log_tap, -39, echo=0.4, spread=0.9, loose_ms=3, note="A4",  # Embers.
              beats={"13-16": ("..x..x.....x.x..", ".....x.x..x....x")}),
    ],
    room_s=1.0, room_dark_hz=3000)

# Star Floor: no air and no ground, only a slow spiral of stars. An electric pattern of quarter
# beats turns in threes over the bars, so it meets the first beat only every three bars. A pure
# gliding voice floats above. No drums but one deep heart beat at the start of a bar.


def turning(first, last, places, step=0.25):
    """Repeats a pattern of chord places from bar to bar without starting again at the bars."""
    count = round(music.BEATS / step)
    return {bar: ", ".join(f"{i * step} {places[((bar - first) * count + i) % len(places)]}"
                           for i in range(count) if places[((bar - first) * count + i)
                                                           % len(places)] != "-")
            for bar in range(first, last + 1)}


STARS = World(
    chords=["1-3 C3 G3 D4 E4", "4-6 A2 E3 C4 G4", "7-9 D3 A3 E4 G4", "10-12 G2 D3 A3 E4",
            "13-15 A2 G3 C4 D4", "16-18 C3 A3 D4 G4", "19-21 E3 A3 D4 G4", "22-24 G2 G3 C4 D4"],
    layers=[
        Layer(play.sequence, -20, octave=1, echo=0.35, pan=-0.3, spread=0.3, loose_ms=0,
              chord={**turning(1, 12, "012321042310"), **turning(13, 15, "0-2-1-3-2-1-"),
                     **turning(16, 24, "014325140312")},
              bright={1: 0.1, 4: 0.4, 10: 0.6, 13: 0.2, 16: 0.8, 22: 0.3},
              gains={1: -1, 4: 0, 13: 1, 16: 0, 22: 0}),
        Layer(play.sequence, -27, octave=2, echo=0.6, pan=0.5, spread=0.2, loose_ms=0,
              chord={**turning(7, 12, "-3--1-"), **turning(16, 23, "-3--1-")}, bright={1: 0.2}),
        Layer(play.warm_pad, -27, pads="1-24", spread=0.8, echo=0.6,
              bright={1: 0.2, 13: 0.5, 16: 0.4, 22: 0.2}, gains={13: 3, 16: 0}),
        Layer(play.deep, -21, echo=0.1, loose_ms=0,
              chord={"1-24": ("0 0", "0 0, 3.5 0", "0 0, 2.5 1")}),
        Layer(play.theremin, -20.5, echo=0.6, pan=0.15, loose_ms=10,
              bright={4: 0.2, 16: 0.6, 22: 0.2},
              tune={4: "0 G4", 5: "0 E4, 2 G4", 6: "0 A4, 3 -", 7: "0 D5, 3 C5", 8: "0 A4",
                    9: "0 G4, 2 E4", 10: "0 D4", 11: "0 E4, 2 A4", 12: "0 G4, 2 -",
                    16: "0 E5", 17: "0 D5, 2 A4", 18: "0 C5, 3 -", 19: "0 D5, 2 E5",
                    20: "0 G5, 3 E5", 21: "0 D5, 2 A4", 22: "0 C5", 23: "0 G4, 2 D4",
                    24: "0 E4, 2 -"}),
        Layer(play.vibes, -34, octave=1, echo=0.9, spread=0.9, loose_ms=5, notes="E5 G5 A5 D5",
              drops={"1-3": 1, "13-15": 3, "22-24": 1}),
        Layer(play.soft_drum, -26, echo=0.1,
              beats={"4-12": "X.......", "16-23": ("X.......", "X.....x.")}),
    ],
    room_s=4.0, room_dark_hz=4500)

# Frost Vault: moonlight on a frozen lake between needles of ice. High, clear and brisk. Plucked
# fiddles step in short half beats, and a hammered dulcimer plays quick runs and rolls. Almost
# nothing low. In bars 9 to 12 everything freezes to one trembling chord.
STEPPING = ("0 0, 0.5 2, 1 1, 2 0, 2.5 3, 3.5 2", "0 0, 0.5 2, 1.5 3, 2 1, 3 2, 3.5 3")
FROST = World(
    chords=["1-2 E3 A3 E4 G4", "3-4 D3 A3 D4 G4", "5-6 C3 G3 E4 A4", "7-8 G3 D4 E4 A4",
            "9-10 A3 E4 G4 D5", "11-12 G3 D4 A4 C5", "13-14 A3 C4 E4 G4", "15-16 D3 A3 E4 G4",
            "17-18 E3 G3 D4 A4", "19-20 C3 G3 C4 E4", "21-22 D3 A3 D4 A4", "23-24 E3 A3 D4 G4"],
    layers=[
        Layer(play.pizzicato, -20, echo=0.2, pan=-0.3, spread=0.15, loose_ms=4,
              chord={"1-8": STEPPING, "13-24": STEPPING, "9-12": "0 0"}, octave=0),
        Layer(play.pizzicato, -25, echo=0.3, pan=0.4, spread=0.15, loose_ms=4, octave=1,
              chord={"5-8": ("1.5 1, 3 2", "1 2, 2.5 1"), "13-24": ("1.5 1, 3 2", "1 2, 2.5 1")}),
        Layer(play.dulcimer, -20, echo=0.35, pan=0.1, loose_ms=3,
              bright={1: 0.1, 5: 0.3, 17: 0.6, 21: 0.3},
              tune={3: "0 G4, 0.25 A4, 0.5 D5, 2 A4", 4: "0 G4, 0.5 E4, 1.5 D4",
                    5: "0 E4, 0.25 G4, 0.5 A4, 0.75 C5, 1 E5, 2.5 C5",
                    6: "0 A4, 1 G4, 1.5 A4, 2 E4", 7: "0 D5, 0.5 A4, 1 G4, 1.5 A4, 2 D5, 3 E5",
                    8: "0 A4, 2 G4", 10: "2 D5, 2.25 D5, 2.5 D5, 2.75 D5, 3 D5",
                    12: "2 C5, 2.25 C5, 2.5 C5, 2.75 C5, 3 A4, 3.5 G4",
                    13: "0 E4, 0.25 A4, 0.5 C5, 1 E5, 2 D5, 2.5 C5, 3 A4",
                    14: "0 G4, 0.5 A4, 1.5 C5, 2.5 A4, 3 G4",
                    15: "0 A4, 0.25 D5, 0.5 E5, 1 G5, 2 E5, 3 D5", 16: "0 E5, 1 D5, 1.5 A4, 2 G4",
                    17: "0 D5, 0.25 D5, 0.5 D5, 0.75 D5, 1 E5, 2 G5, 3 E5",
                    18: "0 D5, 0.5 A4, 1 G4, 2 A4, 3 D5",
                    19: "0 C5, 0.25 C5, 0.5 C5, 0.75 C5, 1 E5, 2 D5, 2.5 C5, 3 G4",
                    20: "0 A4, 0.5 C5, 1.5 G4, 2.5 E4", 21: "0 D4, 0.25 A4, 0.5 D5, 1.5 E5, 2.5 D5",
                    22: "0 A4, 1 G4, 2 D4", 23: "0 E4, 0.5 G4, 1 A4, 2 D5"}),
        Layer(play.shiver, -27, pads="1-24", octave=1, spread=0.7, echo=0.4,
              bright={1: 0.1, 9: 0.5, 13: 0.1}, gains={1: 0, 9: 5, 13: 0}),
        Layer(play.plucked_bass, -25, echo=0.05, loose_ms=3,
              chord={"5-8": "0 0, 2 0", "13-22": ("0 0, 2 0", "0 0, 1.5 0")}),
        Layer(play.ice_tick, -43, echo=0.3, pan=-0.5, spread=0.3, loose_ms=3,
              beats={"5-8": "x.x.x.xx", "13-22": ("x.x.x.xx", "x.xxx.x.")}),
        Layer(play.frame_drum, -30, echo=0.2, beats={"5-8": "X...x...", "13-22": "X...x.x."}),
    ],
    room_s=2.4, room_dark_hz=6000)

# Clockwork Drop: a yard of machines on the night shift. Three wheels of damped strings with 5, 7
# and 3 teeth turn against the bar, with ticks, steam on beats 2 and 4, and a bassoon that limps
# about its work. In bars 11 and 12 the machine jams, and starts again wheel by wheel.
CLOCK = World(
    chords=["1-2 G2 D3 G3 A3", "3-4 C3 G3 A3 D4", "5-6 G2 D3 G3 C4", "7-8 D3 A3 C4 E4",
            "9-10 E3 G3 A3 D4", "11-12 D3 G3 A3 C4", "13-14 G2 D3 A3 C4", "15-16 C3 G3 C4 E4",
            "17-18 A2 E3 G3 D4", "19-20 E3 G3 C4 D4", "21-22 D3 G3 A3 E4", "23-24 G2 D3 G3 A3"],
    layers=[
        Layer(play.muted, -21, echo=0.12, pan=-0.35, loose_ms=2, bright={1: 0.7, 5: 0.4, 17: 0.7},
              chord={**turning(1, 10, "02132", 0.5), **turning(13, 24, "02132", 0.5)},
              gains={1: 3, 5: 0, 13: 2, 17: 0, 23: 2}),
        Layer(play.muted, -25, echo=0.15, pan=0.4, loose_ms=2, octave=1, bright={1: 0.4, 17: 0.6},
              chord={**turning(3, 10, "0-1-2-1", 0.25), **turning(14, 23, "0-1-2-1", 0.25)}),
        Layer(play.muted, -25, echo=0.2, pan=0.1, loose_ms=2,
              chord={**turning(7, 10, "32-", 0.5), **turning(15, 22, "32-", 0.5)}),
        Layer(play.walking_bass, -23, echo=0.05, loose_ms=3,
              chord={"1-10": ("0 0, 2 1", "0 0, 2 1, 3.5 0"), 11: "0 0", "13-14": "0 0",
                     "15-22": ("0 0, 1.5 0, 2 1", "0 0, 2 1, 3 0, 3.5 1"), "23-24": "0 0, 2 1"}),
        Layer(play.bassoon, -19, echo=0.2, pan=-0.05, loose_ms=6, bright={1: 0.5, 17: 0.8, 21: 0.5},
              gains={11: 1, 13: 0},
              tune={2: "2.5 D3, 3 E3, 3.5 G3", 3: "0 A3, 2 -", 4: "2 G3, 2.5 E3, 3 D3",
                    5: "0 G3, 0.75 D4, 1.5 C4, 2 A3, 2.5 -, 3 D3",
                    6: "0 E3, 0.5 G3, 1.25 A3, 2 G3, 2.75 -",
                    7: "0 A3, 0.75 E4, 1.5 D4, 2 C4, 2.5 -, 3 A3",
                    8: "0 D4, 0.5 C4, 1.25 A3, 2 D3, 3 -",
                    9: "0 G3, 0.75 E4, 1.5 D4, 2 G4, 2.5 -, 3 E4",
                    10: "0 D4, 0.25 E4, 0.5 D4, 1.25 A3, 2 C4, 2.75 -",
                    11: "0 D3, 3 -", 12: "0 D3, 2 A3, 3 -",
                    15: "0 E3, 0.5 G3, 1 -, 2 C4, 2.5 G3, 3 -", 16: "0 D4, 0.75 C4, 1.5 G3, 2.5 -",
                    17: "0 A3, 0.75 G4, 1.5 E4, 2 D4, 2.5 -, 3 E4",
                    18: "0 A4, 0.5 G4, 1.25 E4, 2 A3, 3 -",
                    19: "0 G3, 0.75 E4, 1.5 G4, 2 D4, 2.5 -, 3 C4",
                    20: "0 E4, 0.25 G4, 0.5 E4, 1.25 C4, 2 G3, 2.75 -",
                    21: "0 A3, 0.75 D4, 1.5 E4, 2 A3, 2.5 -, 3 G3",
                    22: "0 E3, 0.5 A3, 1.25 G3, 2 D3, 3 -", 24: "1 G3, 1.5 D3, 2 -"}),
        Layer(play.bassoon, -26, echo=0.3, pan=0.45, loose_ms=9, bright={1: 0.3},
              tune={17: "2.5 A3, 3.5 G3", 18: "2.5 E3, 3 G3, 3.5 A3", 19: "2.5 E3, 3.5 G3",
                    20: "2.75 D3, 3.5 E3", 21: "2.5 D3, 3.5 E3", 22: "3 A3, 3.5 G3"}),
        Layer(play.cog, -37, note="G6", echo=0.2, pan=0.5, loose_ms=2,
              beats={"1-10": "x.x.x.x.", "13-24": "x.x.x.x."}),
        Layer(play.cog, -36, note="D6", echo=0.2, pan=-0.5, loose_ms=2,
              beats={"1-10": ".x.x.x.x", 12: "x.x.x.x.x.x.xxxx", "15-22": (".x.x.x.x",
                                                                           ".x.x.xxx")}),
        Layer(play.hollow_pad, -26, pads="11-12", echo=0.3, spread=0.5),  # The motors hum on.
        Layer(play.puff, -39, echo=0.3, pan=0.2, loose_ms=4,
              beats={"3-10": "..x...x.", "12": "..X.....", "15-22": "..x...x."}),
        Layer(play.spring, -31, note="D3", echo=0.4, pan=0.3,
              beats={11: "X.......", 12: "....x...", 22: "......x."}),
        Layer(play.tom, -25, note="D2", echo=0.08, loose_ms=3,
              beats={"1-10": "X...x...", 13: "X.......", "14-24": "X...x..."}),
    ],
    room_s=1.1, room_dark_hz=4000)

# Mirror Hall: glass slabs on a still lake. Everything has a reflection. A felt piano plays on
# the right, and on the left the same line upside down round D4. Bars 13 to 24 are bars 12 to 1
# backwards, for the pianos and the chords, so the loop has no direction.
MIRROR_D4 = dict(zip("C3 D3 E3 G3 A3 C4 D4 E4 G4 A4 C5 D5 E5".split(),
                     "E5 D5 C5 A4 G4 E4 D4 C4 A3 G3 E3 D3 C3".split()))


def upside_down(tune):
    return {bar: ", ".join(f"{beat:g} {MIRROR_D4[name]}" for beat, name, _ in steps(text))
            for bar, text in tune.items()}


def and_back(tune):
    """Adds bars 13 to 24, which are bars 12 to 1 backwards. The tune must have no rests."""
    return {**tune, **{25 - bar: ", ".join(f"{music.BEATS - beat - beats:g} {name}"
                                           for beat, name, beats in reversed(steps(text)))
                       for bar, text in tune.items()}}


REFLECTED = and_back({
    1: "0 G4, 1.5 E4, 2 A4", 2: "0 D4, 1 E4, 2.5 G4", 3: "0 A4, 1 D5, 1.5 C5, 3 G4",
    4: "0 E4, 2 G4, 3 A4", 5: "0 C5, 1 G4, 2 E5, 3 D5", 6: "0 D5, 1.5 A4, 2 C5",
    7: "0 G4, 0.5 A4, 1 D5, 2.5 E4", 8: "0 A4, 2 E4, 3 D4", 9: "0 E5, 1.5 C5, 2 D5, 3.5 A4",
    10: "0 A4, 1 E5, 2.5 D5", 11: "0 C5, 0.5 D5, 1.5 G4, 3 A4", 12: "0 E5, 2 D5, 3 C5"})
OPENING = "0 0, 0.5 1, 1 2, 1.5 3, 2 4, 2.5 3, 3 2, 3.5 1"
CLOSING = "0 4, 0.5 3, 1 2, 1.5 1, 2 0, 2.5 1, 3 2, 3.5 3"
HALL = World(
    chords=["1-2 E3 G3 A3 D4", "3-4 C3 G3 C4 D4", "5-6 A2 E3 A3 D4", "7-8 G2 D3 A3 C4",
            "9-10 D3 A3 D4 E4", "11-14 C3 G3 A3 E4", "15-16 D3 A3 D4 E4", "17-18 G2 D3 A3 C4",
            "19-20 A2 E3 A3 D4", "21-22 C3 G3 C4 D4", "23-24 E3 G3 A3 D4"],
    layers=[
        Layer(play.felt_piano, -18.5, echo=0.4, pan=0.4, loose_ms=5, bright={1: 0.6, 9: 0.8,
                                                                             17: 0.6},
              tune=REFLECTED),
        Layer(play.felt_piano, -21, echo=0.4, pan=-0.45, loose_ms=9, bright={1: 0.5, 9: 0.7,
                                                                             17: 0.5},
              tune=upside_down(REFLECTED)),
        Layer(play.felt_piano, -25, echo=0.3, pan=0.6, loose_ms=4, bright={1: 0.3, 9: 0.5, 17: 0.3},
              chord={"3-22": OPENING}, octave=0),
        Layer(play.felt_piano, -25, echo=0.3, pan=-0.6, loose_ms=4, bright={1: 0.3, 9: 0.5,
                                                                            17: 0.3},
              chord={"3-22": CLOSING}),
        Layer(play.mirror_note, -28, echo=0.4, spread=0.5, loose_ms=0, octave=1,
              chord={bar: "2 3" for bar in range(2, 25, 2)}),
        Layer(play.strings, -26, pads="1-24", echo=0.5, spread=0.8, bright={1: 0.4, 9: 0.7,
                                                                            17: 0.4},
              gains={1: -1, 5: 0, 9: 1.5, 17: 0, 21: -1}),
        Layer(play.round_bass, -23, echo=0.1,
              chord={"1-2": "0 0", "3-22": "0 0, 2 0", "23-24": "0 0"}),
        Layer(play.heart, -27, note="A2", echo=0.1, beats={"5-20": "X...x..."}),
        Layer(play.brush, -40, echo=0.3, spread=0.5, loose_ms=5, beats={"5-20": ".x.x.x.x"}),
    ],
    room_s=2.7, room_dark_hz=4500)

# Storm Throat: over the dark eye of a storm. Rough low strings drive on in half beats with
# pushes before the beat, thunder rolls up to the bar, and a fiddle runs in turns above.
# In bars 17 to 19 the loop falls into the eye: wind and one long note.
DRIVING = ("0 0, 0.5 0, 1 1, 1.75 0, 2.5 0, 3 1, 3.5 0",
           "0 0, 0.5 0, 1 1, 1.75 0, 2.5 2, 3 1, 3.5 2")
STORM = World(
    chords=["1-4 D3 A3 D4 E4", "5-6 C3 G3 C4 D4", "7-8 D3 A3 C4 E4", "9-10 A2 E3 A3 C4",
            "11-12 E3 A3 D4 E4", "13-14 G2 D3 G3 C4", "15-16 A2 E3 A3 D4", "17-20 D3 A3 D4 G4",
            "21-22 C3 G3 D4 E4", "23-24 D3 A3 C4 D4"],
    layers=[
        Layer(play.bow_stroke, -19.5, echo=0.15, pan=-0.3, loose_ms=4, bright={1: 0.5, 21: 0.7,
                                                                               23: 0.5},
              chord={"1-16": DRIVING, "20-24": DRIVING}, gains={1: 1.5, 5: 0}),
        Layer(play.bow_stroke, -25, echo=0.2, pan=0.45, loose_ms=5, bright={1: 0.3},
              chord={"1-16": ("0 2, 1.75 2, 3 3", "0 2, 1.75 3, 3 2"),
                     "20-24": ("0 2, 1.75 2, 3 3", "0 2, 1.75 3, 3 2")}),
        Layer(play.fiddle, -20.5, echo=0.35, pan=0.12, loose_ms=6, bright={1: 0.4, 11: 0.55,
                                                                           17: 0.2,
                                                                        20: 0.5, 23: 0.3},
              gains={17: -5, 20: 0},
              tune={3: "0 D4, 3 C4, 3.5 D4", 4: "0 A4, 2 G4, 2.5 E4, 3 D4",
                    5: "0 D5, 1.5 E5, 2 D5, 2.5 C5, 3 A4", 6: "0 C5, 1 A4, 1.5 G4, 2 E4, 3 G4",
                    7: "0 A4, 0.25 C5, 0.5 A4, 0.75 G4, 1 A4, 3 D5",
                    8: "0 E5, 2 D5, 2.5 C5, 3 A4, 3.5 C5",
                    9: "0 D5, 0.25 E5, 0.5 D5, 0.75 C5, 1 D5, 2.5 A4, 3 C5",
                    10: "0 A4, 1.5 G4, 2 E4, 3 D4", 11: "0 E4, 0.5 G4, 1 A4, 2 C5, 3 D5",
                    12: "0 E5, 1 G5, 2 E5, 2.5 D5, 3 C5", 13: "0 D5, 0.5 A4, 1 D5, 1.5 E5, 2 D5",
                    14: "0 C5, 0.5 G4, 1 C5, 1.5 D5, 2 A4, 3 G4",
                    15: "0 A4, 0.25 G4, 0.5 A4, 0.75 C5, 1 D5, 2 E5, 3 G5", 16: "0 E5, 1 D5, 3 A4",
                    17: "0 A4", 18: "0 G4, 2 E4", 19: "0 D4",
                    20: "0 D4, 1 E4, 1.5 G4, 2 A4, 2.5 C5, 3 D5, 3.5 E5",
                    21: "0 G5, 1.5 E5, 2 D5, 3 E5", 22: "0 D5, 0.5 E5, 1 D5, 1.5 C5, 2 A4, 3 C5",
                    23: "0 D5, 1 A4, 1.5 C5, 2 G4, 3 E4", 24: "0 D4, 2.5 -"}),
        Layer(play.gust, -29, echo=0.5, spread=0.7, loose_ms=0,
              tune={1: "0 A4", 2: "0 D5", 8: "0 A4", 12: "0 E5", 16: "0 D5", 17: "0 E5", 18: "0 D5",
                    19: "0 A4", 24: "0 D5"}, gains={17: 3, 20: 0}),
        Layer(play.thunder, -25, note="D3", echo=0.2, loose_ms=0, octave=-1,
              tune={2: "2 D3", 6: "2 D3", 10: "2 D3", 14: "2 D3", 16: "2 D3", 19: "0 D3",
                    22: "2 D3",
                    24: "1 D3"}),
        Layer(play.warm_pad, -28, pads="1-24", echo=0.5, spread=0.7, bright={1: 0.3, 17: 0.5,
                                                                             20: 0.3},
              gains={1: 0, 17: 4, 20: 0}),
        Layer(play.tom, -21.5, note="D2", echo=0.15, pan=-0.05, loose_ms=3,
              beats={"1-16": ("X......x..x.....", "X......x..x.x.x."), 17: "X.......",
                     "20-24": ("X......x..x.x...", "X......x..x.x.xx")}),
        Layer(play.frame_drum, -28, echo=0.2, pan=0.35, loose_ms=4,
              beats={"3-16": ("....x..x....x...", "....x..x....x.xx"),
                     "20-23": "....x..x....x.xx"}),
        Layer(play.shaker, -42, echo=0.25, spread=0.4, loose_ms=6,  # Rain.
              beats={"5-16": "x.xxx.xxx.xxx.xx", "20-23": "x.xxx.xxx.xxx.xx"}),
    ],
    room_s=2.2, room_dark_hz=3500)

# Coral Night: a warm reef that glows. The only loop with a lilt: chords pushed on every off
# beat, a round bass that leaves gaps, bubbles, and a steel pan that comes in ahead of the beat.
# Bars 17 to 20 dive to the bottom, where the pan is low and the water swells.
PUSHED = "0.5 {0}, 1 -, 1.5 {0}, 2 -, 2.5 {0}, 3 -, 3.5 {0}"
REEF = World(
    chords=["1-2 C3 G3 A3 E4", "3-4 A2 G3 C4 E4", "5-6 D3 A3 C4 E4", "7-8 G2 G3 A3 D4",
            "9-10 A2 A3 C4 E4", "11-12 E3 G3 A3 D4", "13-14 D3 A3 C4 D4", "15-16 G2 G3 C4 D4",
            "17-18 A2 E3 G3 C4", "19-20 D3 G3 A3 D4", "21-22 C3 G3 C4 E4", "23-24 G2 G3 A3 D4"],
    layers=[
        Layer(play.steel_pan, -18.5, echo=0.35, pan=0.15, spread=0.15, loose_ms=7,
              bright={1: 0.5, 9: 0.8, 17: 0.2, 21: 0.6}, gains={9: -0.5, 17: 1, 21: 0},
              tune={1: "0 G4, 0.75 A4, 1.75 E4, 2.5 C5", 2: "0.5 A4, 1.25 G4, 2 D4",
                    3: "0 E4, 0.75 G4, 1.75 D5, 2.5 C5", 4: "0.5 A4, 1.5 C5, 2 G4",
                    5: "0 C5, 0.75 D5, 1.5 A4, 2.5 G4, 3 E4", 6: "0.5 G4, 1 A4, 1.75 E4",
                    7: "0 D4, 0.75 G4, 1.5 C5, 2.5 D5, 3 A4", 8: "0.5 C5, 1.25 A4, 2 G4",
                    9: "0 E5, 1.5 D5, 3 C5", 10: "0 A4, 2.5 C5", 11: "0 D5, 1.75 G4, 3 A4",
                    12: "0 E4, 1.25 A4, 2.5 G4", 13: "0 E5, 0.75 C5, 1.5 A4, 2.5 D5",
                    14: "0.5 C5, 1 G4, 2 A4", 15: "0 D5, 0.75 E5, 1.5 C5, 2.5 A4",
                    16: "0.5 G4, 1.5 D4, 2.5 E4", 17: "0 C4, 1.75 A3, 2.5 E4", 18: "0 G4, 2 D4",
                    19: "0 A3, 1.75 D4, 2.5 G4", 20: "0.5 E4, 1.5 C4, 3 D4",
                    21: "0 G4, 0.75 C5, 1.75 A4, 2.5 E5", 22: "0.5 D5, 1.25 C5, 2 A4",
                    23: "0 E4, 0.75 A4, 1.5 G4, 2.5 D4", 24: "0.5 E4, 1.5 G4, 2 D4"}),
        Layer(play.steel_pan, -26, echo=0.5, pan=-0.5, loose_ms=9, bright={1: 0.3},
              tune={9: "0 C5, 1.5 A4, 3 G4", 10: "0 E4, 2.5 A4", 11: "0 A4, 1.75 E4, 3 D4",
                    12: "0 C4, 1.25 E4, 2.5 D4", 13: "0 C5, 0.75 A4, 1.5 E4, 2.5 A4",
                    14: "0.5 A4, 1 E4, 2 D4", 15: "0 A4, 0.75 C5, 1.5 G4, 2.5 E4",
                    16: "0.5 D4, 1.5 A3, 2.5 C4"}),
        *(Layer(play.offbeat_reed, level, echo=0.25, pan=pan, loose_ms=5, bright={1: 0.4},
                chord={"1-16": PUSHED.format(place), "21-24": PUSHED.format(place)})
          for place, level, pan in ((1, -27, -0.3), (2, -27.5, -0.35), (3, -28.5, -0.4))),
        Layer(play.round_bass, -20, echo=0.08, loose_ms=4,
              chord={"1-16": ("0 0, 1 -, 1.5 0, 2.25 -, 2.5 1, 3.25 -",
                              "0 0, 1 -, 2.5 1, 3 0, 3.75 -"),
                     "17-20": "0 0, 3 0", "21-24": ("0 0, 1 -, 1.5 0, 2.25 -, 2.5 1, 3.25 -",
                                                    "0 0, 1 -, 2.5 1, 3 0, 3.75 -")}),
        Layer(play.swell_pad, -25, pads="1-24", echo=0.5, spread=0.8, bright={1: 0.4, 17: 0.7,
                                                                              21: 0.4},
              gains={1: 0, 17: 4, 21: 0}),
        Layer(play.bubble, -30, note="D4", echo=0.4, pan=0.55, spread=0.3, loose_ms=5,
              beats={"1-16": ("...x..x....x....", "......x....x.x.."),
                     "21-24": "...x..x....x...."}),
        Layer(play.bubble, -33, echo=0.6, spread=0.9, notes="A3 C4 E4 G4", drops={"4-16": 1,
                                                                                  "17-20": 4}),
        Layer(play.frame_drum, -29, echo=0.15, pan=0.1, loose_ms=3, beats={"1-24": "X......."}),
        Layer(play.tom, -23, note="C2", echo=0.05, loose_ms=3,
              beats={"1-16": "X...x...", "17-20": "X.......", "21-24": "X...x..."}),
        Layer(play.shaker, -42, echo=0.2, pan=0.35, loose_ms=6,
              beats={"5-16": "x.xxx.xxx.xxx.xx", "21-23": "x.xxx.xxx.xxx.xx"}),
        Layer(play.brush, -37, echo=0.2, pan=-0.1, loose_ms=5,
              beats={"1-16": "..x...x.", "21-24": "..x...x."}),
    ],
    room_s=2.5, room_dark_hz=3200)

# Glass Heart: an eclipse over a heart of glass, the end of the journey. The heart beats twice
# and rests, all the way through. A choir sings long notes over it, and every 4 bars more comes
# in: a harp, then low strings, then drums, up to the great bars 17 to 20.
WAVES = ("0 0, 0.5 1, 1 2, 1.5 3, 2 4, 2.5 5, 3 6, 3.5 5",
         "0 0, 0.5 2, 1 3, 1.5 4, 2 6, 2.5 4, 3 3, 3.5 2")
HEART = World(
    chords=["1-2 A2 E3 A3 E4", "3-4 G2 D3 G3 E4", "5-6 A2 E3 C4 E4", "7 C3 G3 C4 E4",
            "8 G2 D3 A3 D4",
            "9-10 A2 E3 C4 G4", "11 D3 A3 D4 G4", "12 G2 D3 A3 E4", "13 C3 G3 D4 G4",
            "14 A2 G3 C4 E4",
            "15 D3 A3 C4 E4", "16 G2 G3 D4 G4", "17 C3 G3 E4 G4", "18 A2 A3 C4 E4",
            "19 D3 A3 E4 A4",
            "20 G2 G3 D4 A4", "21 C3 G3 C4 E4", "22 A2 E3 A3 C4", "23 G2 D3 G3 D4",
            "24 E3 G3 A3 E4"],
    layers=[
        Layer(play.heart, -20, note="A2", echo=0.12, loose_ms=2,
              beats={"1-24": "X..x....x..x...."}, gains={1: 1, 9: 0}),
        Layer(play.choir, -21.5, echo=0.5, pan=0.08, loose_ms=5, bright={1: 0.4, 9: 0.6, 17: 0.9,
                                                                       21: 0.4},
              tune={1: "0 A4, 3 G4", 2: "0 E4", 3: "0 D4, 2 G4, 3 A4", 4: "0 E4", 5: "0 C5, 3 D5",
                    6: "0 A4, 2 E4", 7: "0 G4, 1 C5, 2 E5", 8: "0 D5", 9: "0 E5, 1 C5, 2 G4",
                    10: "0 A4, 3 C5", 11: "0 D5, 1 A4, 2 G4", 12: "0 A4, 2 E4",
                    13: "0 G4, 1 D5, 2 C5",
                    14: "0 E5, 3 C5", 15: "0 A4, 2 E5, 3 C5", 16: "0 D5, 2 G4",
                    17: "0 E5, 1.5 G5, 3 D5", 18: "0 C5, 2 E5", 19: "0 A5, 2 E5, 3 G5",
                    20: "0 D5, 3 A4",
                    21: "0 C5, 2 G4", 22: "0 E4, 3 G4", 23: "0 D4, 2 A4",
                    24: "0 E4, 3 G4"}),
        Layer(play.choir, -27, pads="1-24", echo=0.6, spread=0.8, loose_ms=0,
              bright={1: 0.2, 9: 0.4, 17: 0.7, 21: 0.2}, gains={1: 1, 5: 0, 13: 0.5, 17: 0.5,
                                                                21: 0}),
        Layer(play.harp, -23, echo=0.35, pan=-0.4, spread=0.2, loose_ms=5, bright={1: 0.4, 17: 0.7,
                                                                                   21: 0.4},
              chord={"5-22": WAVES, "23-24": "0 0, 1 1, 2 2, 2.5 3, 3 4, 3.5 5"}),
        Layer(play.bow_stroke, -25, echo=0.25, pan=0.4, loose_ms=4, bright={1: 0.2, 17: 0.5},
              chord={"9-12": "0 1, 2 1", "13-20": ("0 1, 1 1, 2 2, 3 1, 3.5 2",
                                                   "0 1, 1 1, 2 2, 2.5 1, 3 2, 3.5 1")}),
        Layer(play.round_bass, -22, echo=0.1,
              chord={"1-4": "0 0", "5-12": "0 0, 2 0", "13-20": "0 0, 2 0, 3 1", "21-24": "0 0"}),
        Layer(play.thunder, -29, note="A2", echo=0.2, loose_ms=0,
              tune={8: "2 A2", 12: "2 A2", 16: "0 A2", 20: "2 A2"}),
        Layer(play.splinter, -33, echo=0.7, spread=0.9, loose_ms=4, notes="A5 D6 E6 G5",
              drops={"1-4": 1, "9-16": 2, "17-20": 4, "21-24": 1}),
        Layer(play.frame_drum, -27, echo=0.25, pan=0.1, loose_ms=4,
              beats={"13-16": "....x.......x...", "17-20": "....x..x....x.x."}),
    ],
    room_s=3.4, room_dark_hz=3800)

# Endless: one fall that never stops, heard longer than any other. A bass walks one step on each
# beat, brushes keep it going, and an electric piano drops chords in places that come back only
# after 5 bars. The chords last 2 or 3 bars, and a clarinet says something short now and then.
# There is no climax and nothing to wait for.
DROPPED = ("0 {0}, 1 -, 2.5 {0}, 3.25 -", "1.5 {0}, 3 -, 3.5 {0}", "0.5 {0}, 2 {0}, 3 -",
           "1 {0}, 2.5 {0}, 3 -",
           "0 {0}, 0.75 -, 1.5 {0}, 2 -, 3 {0}")
FALL = World(
    chords=["1-3 A2 G3 C4 D4", "4-5 D3 A3 C4 E4", "6-8 G2 G3 A3 D4", "9-10 C3 G3 A3 E4",
            "11-13 E3 G3 A3 D4", "14-15 A2 G3 C4 E4", "16-18 D3 G3 C4 E4", "19-20 G2 A3 C4 D4",
            "21-22 C3 G3 A3 D4", "23-24 E3 G3 C4 D4"],
    layers=[
        Layer(play.walking_bass, -20.5, echo=0.08, loose_ms=4,
              tune={1: "0 A2, 1 C3, 2 E3, 3 G3", 2: "0 A3, 1 G3, 2 E3, 3 C3",
                    3: "0 A2, 1 E3, 2 G2, 3 C3",
                    4: "0 D3, 1 E3, 2 G3, 3 A3", 5: "0 D3, 1 C3, 2 A2, 3 E2",
                    6: "0 G2, 1 A2, 2 D3, 3 E3",
                    7: "0 G3, 1 E3, 2 D3, 3 A2", 8: "0 G2, 1 D3, 2 E3, 3 D3",
                    9: "0 C3, 1 G2, 2 A2, 3 C3",
                    10: "0 E3, 1 G3, 2 A3, 3 G3", 11: "0 E3, 1 D3, 2 A2, 3 G2",
                    12: "0 E2, 1 G2, 2 A2, 3 D3",
                    13: "0 E3, 1 A3, 2 G3, 3 E3", 14: "0 A2, 1 G2, 2 A2, 3 E3",
                    15: "0 A3, 1 E3, 2 C3, 3 E3",
                    16: "0 D3, 1 A2, 2 C3, 3 D3", 17: "0 G3, 1 A3, 2 E3, 3 D3",
                    18: "0 D3, 1 C3, 2 G2, 3 A2",
                    19: "0 G2, 1 A2, 2 C3, 3 E3", 20: "0 G3, 1 D3, 2 E3, 3 G2",
                    21: "0 C3, 1 D3, 2 G3, 3 E3",
                    22: "0 C3, 1 D3, 2 G2, 3 D3", 23: "0 E3, 1 G3, 2 D3, 3 C3",
                    24: "0 E3, 1 C3, 2 G2, 3 E3, 3.5 G2"}),
        *(Layer(play.electric_piano, level, echo=0.3, pan=pan, loose_ms=6, bright={1: 0.5, 9: 0.3,
                                                                                   16: 0.6},
                chord={"1-24": tuple(text.format(place) for text in DROPPED)})
          for place, level, pan in ((1, -22, -0.3), (2, -22, -0.2), (3, -22, -0.1), (5, -26, 0))),
        # More echo would cancel the held E4 and G4 of this pure tone.
        Layer(play.clarinet, -21, echo=0.1, pan=0.3, loose_ms=10, bright={1: 0.4, 16: 0.6},
              tune={2: "2 E4, 3 G4", 3: "0 D4, 2.5 -", 5: "1.5 A4, 2.5 E4, 3.5 -",
                    7: "1 D4, 1.5 G4, 2.5 E4", 8: "0 A3, 3 -", 10: "2 G4, 2.5 C5",
                    11: "0 A4, 1.5 E4, 3 -",
                    13: "0.5 G4, 1.5 D4, 3 C4", 14: "0 E4, 2 -", 16: "1 C5, 2.5 A4",
                    17: "0 G4, 1 D4, 3 -",
                    19: "1.5 D4, 2 E4, 3 A4", 20: "0 G4, 2 -", 22: "0.5 E4, 2 D4",
                    23: "0 G3, 2 -"}),
        Layer(play.hollow_pad, -30, pads="1-24", echo=0.6, spread=0.7, octave=0, bright={1: 0.3}),
        Layer(play.brush, -36, echo=0.12, pan=0.15, loose_ms=4,
              beats={"1-24": ("..x...x...x...x.", "..x...x...x..xx.", "..x...x..x....x.")}),
        Layer(play.shaker, -43, echo=0.12, pan=-0.35, loose_ms=5,
              beats={"1-24": ("x.x.x.x.", "x.x.x.xx", "x.xxx.x.", "x.x.x.x.", "x.x.xxx.")}),
        Layer(play.soft_drum, -26, echo=0.05, loose_ms=3,
              beats={"1-24": ("X.........x.....", "X.....x.........", "X.........x...x.")}),
    ],
    room_s=1.4, room_dark_hz=3800)

WORLDS = {"w01": DAWN, "w02": MOSS, "w03": LANTERN, "w04": TIDE, "w05": EMBER, "w06": STARS,
          "w07": FROST, "w08": CLOCK, "w09": HALL, "w10": STORM, "w11": REEF, "w12": HEART,
          "w00": FALL}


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
