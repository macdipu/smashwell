"""Makes the 30 sound effects.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/make_sfx.py -- --event break --variant 1 --out build/assets

Samples are calculated here, because `aud` has no noise and cannot fade each tone by itself.
`aud` only saves the file. To add an event, write a function that takes (job, variant) and
returns samples, add it to EVENTS, and give the event a loudness in lib/sounds.py and its
rules in check.py. variant is a number, or a word for the events that take --kind.
"""

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import sounds  # noqa: E402

RATE = sounds.RATE
FADE_IN_S = 0.0005  # Too short to hear as a delay, long enough to avoid a click.
FADE_OUT_S = 0.03
END_SILENCE_S = 0.01  # aud and some players lose the last few samples.
PEAK_DB = -1.5  # Leaves room for the changes Vorbis makes.


# --- Building blocks -----------------------------------------------------------

def silence(seconds):
    return np.zeros(round(seconds * RATE))


def add(target, sound, at=0.0):
    """Mixes a sound into another, cutting off what does not fit."""
    start = round(at * RATE)
    part = sound[:max(0, len(target) - start)]
    target[start:start + len(part)] += part


def fade(seconds, length):
    """A natural decay that has dropped by 60 dB after `seconds`."""
    return 10 ** (-3 * np.arange(length) / RATE / seconds)


def tone(hz, seconds, phase=0.0, end_hz=None, glide_s=0.03):
    """A fading sine. With end_hz it slides from hz to end_hz, quickly at first."""
    length = round(seconds * RATE)
    times = np.arange(length) / RATE
    end_hz = hz if end_hz is None else end_hz
    cycles = end_hz * times + (hz - end_hz) * glide_s * (1 - np.exp(-times / glide_s))
    return np.sin(2 * np.pi * cycles + phase) * fade(seconds, length)


def noise(random, seconds, low, high):
    """A fading burst of noise between two frequencies."""
    length = round(seconds * RATE)
    raw = np.array([random.gauss(0, 1) for _ in range(length)]) * fade(seconds, length)

    def band(frequencies):
        with np.errstate(divide="ignore"):
            return 1 / np.sqrt((1 + (low / frequencies) ** 4) * (1 + (frequencies / high) ** 4))
    result = sounds.filtered(raw, band)
    return result / np.max(np.abs(result))


def uneven(random, count, low, high):
    """Frequencies spread over a range, each a random way into its own share of it."""
    ratio = (high / low) ** (1 / count)
    return [low * ratio ** (i + random.uniform(0.1, 0.9)) for i in range(count)]


# --- Glass ---------------------------------------------------------------------

def glass(random, length_s, count, register, fades, tinkles, times, tinkle_register,
          tinkle_level=0.35, hits=((0.0, 1.0),)):
    """The recipe in docs/audio.md: a 5 ms burst, uneven tones, then small falling tinkles.

    register and tinkle_register are (low, high) in Hz, fades and times are in seconds. hits
    lists (time, level), for glass that breaks in two steps.
    """
    result = silence(length_s)
    for at, level in hits:
        add(result, level * 0.9 * noise(random, 0.005, *register), at)
        for hz in uneven(random, count, *register):
            seconds = random.uniform(*fades)
            add(result, level * random.uniform(0.12, 0.3)
                * tone(hz, seconds, random.uniform(0, 2 * np.pi)), at)
    # Later pieces are quieter and mostly lower, so they seem to fall away below the player.
    # The order is loose, because a steady run downwards would sound like a tune.
    start, end = times
    step = (end - start) / tinkles
    pitches = uneven(random, tinkles, *tinkle_register)[::-1]
    places = [i + random.uniform(0, tinkles / 2) for i in range(tinkles)]
    pitches = [hz for _, hz in sorted(zip(places, pitches))]
    for i, hz in enumerate(pitches):
        level = tinkle_level * random.uniform(0.6, 1) * (1 - 0.5 * i / tinkles)
        at = start + step * (i + random.uniform(0, 0.9))
        seconds = random.uniform(0.08, 0.2)
        piece = tone(hz, seconds)
        add(piece, 0.5 * tone(hz * random.uniform(1.4, 1.7), seconds / 2))
        attack = round(0.001 * RATE)
        piece[:attack] *= np.linspace(0, 1, attack)
        add(result, level * piece, at)
    return result


# Each break is its own kind of glass. All values stay inside the recipe's ranges.
BREAKS = {
    1: dict(length_s=0.45, count=12, register=(4500, 9000), fades=(0.08, 0.18),
            tinkles=5, times=(0.06, 0.24), tinkle_register=(5000, 9000)),  # Dry snap.
    2: dict(length_s=0.9, count=9, register=(2000, 3800), fades=(0.35, 0.6),
            tinkles=6, times=(0.2, 0.65), tinkle_register=(2200, 4200)),  # Heavy slab.
    3: dict(length_s=1.3, count=10, register=(3000, 9000), fades=(0.08, 0.2), tinkles=10,
            times=(0.12, 1.05), tinkle_register=(4000, 9000), tinkle_level=0.6),  # Long rain.
    4: dict(length_s=0.95, count=8, register=(4500, 8000), fades=(0.45, 0.6),
            tinkles=5, times=(0.35, 0.75), tinkle_register=(5500, 8500)),  # Ringing crystal.
    5: dict(length_s=0.7, count=10, register=(2200, 6000), fades=(0.08, 0.2), tinkles=7,
            times=(0.2, 0.5), tinkle_register=(2500, 6000),
            hits=((0, 0.7), (0.09, 1.0))),  # Two steps.
    6: dict(length_s=1.1, count=14, register=(2000, 9000), fades=(0.1, 0.3), tinkles=8,
            times=(0.2, 0.9), tinkle_register=(2000, 4500), tinkle_level=0.6),  # Low pieces last.
}


def break_sound(job, variant):
    return glass(job.random, **BREAKS[variant])


# --- Other events --------------------------------------------------------------

def throw_sound(job, variant):
    """A soft click: a dull tick, and a short low blip that phones can still play."""
    random = job.random
    start, end, dark = {1: (900, 520, 1800), 2: (1250, 760, 2600)}[variant]
    result = silence(0.11)
    add(result, 0.5 * noise(random, 0.012, 500, dark * random.uniform(0.9, 1.1)))
    shift = random.uniform(0.97, 1.03)
    add(result, tone(start * shift, 0.07, end_hz=end * shift, glide_s=0.01))
    return result


def gem_sound(job, variant):
    """A chime. The lowest tone is the note and the loudest, so the tune is clear."""
    random = job.random
    note = sounds.note_hz(sounds.CHIME_NOTES[variant - 1])
    result = silence(1.2)
    add(result, tone(note, 1.15))
    # Overtones like a small bell's. The random part changes the colour, never the note.
    for ratio, level, seconds in ((2, 0.35, 0.7), (3.01, 0.22, 0.4), (4.2, 0.16, 0.25),
                                  (5.43, 0.1, 0.15)):
        add(result, level * random.uniform(0.8, 1.2)
            * tone(note * ratio * random.uniform(0.997, 1.003), seconds))
    add(result, 0.12 * noise(random, 0.006, 3000, 9000))
    return result


def crash_sound(job, variant):
    """A low thud, a knock that small speakers can play, and a lot of glass.

    The ear hears a low thud from its overtones alone, so the thud is driven hard to make
    them, and the knock fills 300 to 1000 Hz.
    """
    random = job.random
    high, low, knock, length_s = {1: (170, 58, 340, 1.35), 2: (210, 78, 430, 1.1)}[variant]
    result = silence(length_s)
    shift = random.uniform(0.96, 1.04)
    thud = np.tanh(3 * tone(high * shift, 0.55, end_hz=low * shift, glide_s=0.04))
    add(result, 0.55 * thud * fade(0.7, len(thud)))
    for ratio in (1, 1.42, 1.93, 2.6):
        add(result, 0.6 / ratio ** 0.5 * tone(knock * ratio * random.uniform(0.97, 1.03),
                                               random.uniform(0.22, 0.4)))
    add(result, 0.5 * noise(random, 0.03, 250, 1500))
    pieces = {1: dict(count=14, register=(2000, 7000), fades=(0.2, 0.6), tinkles=10,
                      times=(0.12, 1.1), tinkle_register=(2500, 7000)),
              2: dict(count=11, register=(3000, 9000), fades=(0.1, 0.3), tinkles=7,
                      times=(0.2, 0.85), tinkle_register=(4000, 9000))}[variant]
    add(result, 0.7 * glass(random, length_s, tinkle_level=0.4, **pieces))
    return result


def crack_sound(job, variant):
    """Thick glass that holds: a dull knock and a few low crunches, with no ring and no tinkles."""
    random = job.random
    low, high, fades, crunches = {
        1: (380, 1100, (0.07, 0.12), (0.018, 0.034, 0.057)),  # Deep, crumbling.
        2: (620, 1700, (0.04, 0.07), (0.07,))}[variant]  # Drier, in two steps.
    result = silence(0.24)
    add(result, 0.7 * noise(random, 0.02, low, high))
    for hz in uneven(random, 6, low, high):
        add(result, random.uniform(0.25, 0.4) * tone(hz, random.uniform(*fades),
                                                     random.uniform(0, 2 * np.pi)))
    for at in crunches:
        level = random.uniform(0.45, 0.6)
        at += random.uniform(-0.003, 0.003)
        add(result, level * noise(random, 0.025, low, high), at)
        add(result, 0.5 * level * tone(random.uniform(low, high), 0.05), at)
    return result


def plucked(note, seconds, overtones):
    """A plucked note. overtones lists the levels of the 2nd, 3rd... tone, all exactly in tune."""
    hz = sounds.note_hz(note)
    result = tone(hz, seconds)
    for number, level in enumerate(overtones, 2):
        add(result, level * tone(hz * number, seconds / number ** 0.7))
    return result


def streak_sound(job, variant):
    """The chord of its level, strummed quickly. Rounder than the bell of the gem chimes."""
    result = silence(0.85)
    for i, note in enumerate(sounds.STREAK_CHORDS[variant]):
        level = (1 - 0.12 * i) * job.random.uniform(0.95, 1.05)
        add(result, level * plucked(note, 0.8, (0.45, 0.25, 0.12, 0.06)), 0.022 * i)
    add(result, 0.1 * noise(job.random, 0.008, 1500, 5000))
    return result


def slide(notes, step_s, glide_s, length_s):
    """The frequency of each sample, for one voice that slides from note to note."""
    length = round(length_s * RATE)
    steps = np.minimum(np.arange(length) / RATE // step_s, len(notes) - 1).astype(int)
    pitch = np.array(notes, dtype=float)[steps]
    # An average over glide_s turns each step into a slide. It starts and ends on its notes.
    reach = round(glide_s * RATE)
    padded = np.concatenate([np.full(reach - 1, pitch[0]), pitch])
    total = np.cumsum(np.append(0, padded))
    return sounds.note_hz((total[reach:] - total[:-reach]) / reach)


def feather_sound(random):
    """One soft voice that floats up the scale without a break, with a little air around it."""
    length_s = 1.2
    cycles = np.cumsum(slide((64, 67, 69, 72, 74, 76), 0.1, 0.07, length_s)) / RATE
    size = len(cycles)
    voice = sum(level * np.sin(2 * np.pi * cycles * number)
                for number, level in ((1, 1.0), (2, 0.16), (3, 0.05)))
    times = np.arange(size) / RATE
    # It breathes in slow waves, and falls away from the last note on.
    swell = (np.minimum(1, 0.35 + times / 0.006) * (0.85 + 0.15 * np.cos(2 * np.pi * 5.3 * times))
             * 10 ** (-0.35 * times) * np.where(times < 0.6, 1, 10 ** (-2.4 * (times - 0.6) / 0.6)))
    air = noise(random, 6.0, 2500, 7000)[:size]
    return swell * (voice + 0.1 * air)


def burst_sound(random):
    """Four hard, buzzing notes that leap up in 0.2 s, and a small blast on the last."""
    result = silence(0.5)
    buzz = [1 / number for number in range(2, 9)]
    for i, note in enumerate((57, 64, 69, 76)):
        last = i == 3
        add(result, (1.0 if last else 0.75) * plucked(note, 0.38 if last else 0.12, buzz),
            0.055 * i)
    add(result, 0.25 * noise(random, 0.02, 600, 3000))
    add(result, 0.6 * noise(random, 0.16, 500, 4000), 0.165)
    return result


def rain_sound(random):
    """Separate drops that climb the scale high up. Each one bends up into its note."""
    result = silence(0.9)
    at = 0.0
    for i, note in enumerate((76, 79, 81, 84, 86, 88, 91, 93)):
        hz, seconds = sounds.note_hz(note), 0.25 if i == 7 else 0.09
        drop = tone(hz * 0.72, seconds, end_hz=hz, glide_s=0.006)
        add(drop, 0.12 * tone(hz * 2, seconds / 3))
        add(result, random.uniform(0.85, 1) * drop, at)
        at += random.uniform(0.07, 0.1)
    return result


def power_sound(job, kind):
    return {"feather": feather_sound, "burst": burst_sound, "rain": rain_sound}[kind](job.random)


def low_sound(job, variant):
    """One heartbeat of two soft beats. The game repeats it every second.

    A small speaker cannot play the 80 Hz of a real one, so most of each beat is between 200
    and 500 Hz.
    """
    result = silence(0.42)
    for at, level, pitch in ((0.0, 1.0, 1.0), (0.2, 0.75, 1.12)):
        beat = silence(0.2)
        for hz, share, seconds in ((95, 0.35, 0.2), (215, 0.5, 0.16), (330, 0.8, 0.13),
                                   (470, 0.45, 0.1)):
            hz *= pitch * job.random.uniform(0.98, 1.02)
            add(beat, share * tone(hz * 1.35, seconds, end_hz=hz, glide_s=0.02))
        attack = round(0.003 * RATE)
        beat[:attack] *= np.sin(np.linspace(0, np.pi / 2, attack)) ** 2
        add(result, level * beat, at)
    return result


def menu_sound(job, kind):
    random = job.random
    if kind == "tap":
        result = silence(0.09)
        add(result, plucked(81, 0.08, (0.2, 0.08)))
        add(result, 0.15 * noise(random, 0.004, 1500, 5000))
    elif kind == "back":
        result = silence(0.2)
        add(result, plucked(76, 0.09, (0.2, 0.08)))
        add(result, 0.9 * plucked(69, 0.12, (0.2, 0.08)), 0.065)
    else:  # A new record: a skipping run up, then an open chord with a glitter of high bells.
        result = silence(1.42)
        for i, (note, at) in enumerate(((67, 0), (74, 0.1), (72, 0.2), (79, 0.3))):
            add(result, 0.9 * plucked(note, 0.35, (0.4, 0.2, 0.1)), at)
        for note, level in ((72, 0.4), (79, 0.45), (84, 0.9)):
            add(result, level * plucked(note, 1.0, (0.4, 0.2, 0.1)), 0.42)
        for i, note in enumerate((91, 96, 93, 98)):
            add(result, 0.12 * tone(sounds.note_hz(note), 0.4),
                0.5 + 0.09 * i + random.uniform(0, 0.03))
    return result


EVENTS = {"throw": throw_sound, "break": break_sound, "crack": crack_sound, "gem": gem_sound,
          "streak": streak_sound, "crash": crash_sound, "power": power_sound, "low": low_sound,
          "menu": menu_sound}


# --- Finishing -----------------------------------------------------------------

def limited(samples, top):
    """Turns the sound down smoothly around each peak above `top`, without clipping it."""
    reach = RATE // 500  # 2 ms each way.
    need = np.minimum(1, top / np.maximum(np.abs(samples), 1e-9))
    padded = np.pad(need, reach, mode="edge")
    lowest = np.lib.stride_tricks.sliding_window_view(padded, 2 * reach + 1).min(axis=1)
    shape = np.hanning(2 * reach + 3)[1:-1]
    smooth = np.convolve(np.pad(lowest, reach, mode="edge"), shape / shape.sum(), mode="valid")
    return samples * smooth


def finish(job, samples):
    """Fades both ends, then saves at the event's loudness, measured in the saved file."""
    start, end = round(FADE_IN_S * RATE), round(FADE_OUT_S * RATE)
    samples = samples.copy()
    samples[:start] *= np.linspace(0, 1, start)
    samples[-end:] *= np.linspace(1, 0, end)
    samples = np.concatenate([samples, silence(END_SILENCE_S)])
    path, want = job.output(".ogg"), sounds.wanted_loudness(job.name)
    gain = 10 ** ((want - sounds.loudness(samples)) / 20)
    top_db = PEAK_DB
    for _ in range(12):
        sounds.write(path, limited(samples * gain, 10 ** (top_db / 20)))
        found = sounds.read(path).samples
        loud, peak = sounds.loudness(found), sounds.peak_db(found)
        if abs(loud - want) <= 0.2 and peak <= sounds.MAX_PEAK_DB - 0.1:
            print(f"Wrote {path}: {len(samples) / RATE:.2f} s, {loud:.1f} LUFS, {peak:.1f} dBFS")
            return
        gain *= 10 ** ((want - loud) / 20)
        top_db -= max(0, peak - (sounds.MAX_PEAK_DB - 0.1))
    path.unlink()
    sys.exit(f"ERROR: {job.name}: cannot reach {want} LUFS with peaks under "
             f"{sounds.MAX_PEAK_DB} dBFS, got {loud:.1f} LUFS and {peak:.1f} dBFS")


def add_args(parser):
    parser.add_argument("--event", required=True, choices=sorted(asset_config.SOUNDS))
    which = parser.add_mutually_exclusive_group(required=True)
    which.add_argument("--variant", type=int)
    which.add_argument("--kind")


def main():
    job = tools.start(__file__, add_args)
    which = job.args.variant if job.args.kind is None else job.args.kind
    finish(job, EVENTS[job.args.event](job, which))


main()
