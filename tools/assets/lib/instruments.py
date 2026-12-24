"""The instruments and the mixer of make_music.py. Every tone is calculated, nothing is recorded.

An instrument is a function (dice, note, beats, bright) that returns samples of one channel. dice
is a numpy generator made from the manifest's seed, note is a MIDI number, beats is how long
the note is held and bright, from 0 to 1, opens the tone.

A Mix is a ring as long as the loop. What rings past the end continues at the start, and the
echo and the limiter work round the ring too, so the loop point is like any other place.
"""

import numpy as np

import music
import sounds

RATE = music.RATE
TOP_HZ = 15000  # No partial above this.


# --- Building blocks -----------------------------------------------------------

def seconds(length):
    return np.arange(round(length * RATE)) / RATE


def decay(times, fade):
    """Has dropped by 60 dB after `fade` seconds."""
    return 10 ** (-3 * times / fade)


def rise(times, attack):
    """A smooth start without a corner."""
    return np.sin(np.minimum(times / attack, 1) * np.pi / 2) ** 2


def held(times, hold, attack, release):
    """Rises, stays, and falls smoothly after `hold` seconds."""
    return rise(times, attack) * rise(np.maximum(hold + release - times, 0), release)


def noise(dice, length, low, high):
    """Noise between two frequencies, with an even level of 1."""
    raw = dice.normal(size=round(length * RATE))
    hz = np.fft.rfftfreq(len(raw), 1 / RATE)
    shape = 1 / np.sqrt((1 + (low / np.maximum(hz, 1)) ** 4) * (1 + (hz / high) ** 4))
    result = np.fft.irfft(np.fft.rfft(raw) * shape, len(raw))
    return result / np.std(result)


def struck(dice, hz, partials, length, attack=0.003):
    """A struck or plucked thing. partials: (ratio, level, seconds to fade)."""
    times = seconds(length)
    result = sum(level * np.sin(2 * np.pi * hz * ratio * times + dice.uniform(0, 2 * np.pi))
                 * decay(times, fade)
                 for ratio, level, fade in partials if hz * ratio < TOP_HZ)
    return result * held(times, length - 0.05, attack, 0.05)


def pad(dice, note, beats, bright, partials, attack, release, voices=3, cents=5):
    """Several slightly different voices that swell slowly. partials: levels from the first on."""
    hold = beats * 60 / music.BPM
    times = seconds(hold + release)
    result = np.zeros(len(times))
    for voice in range(voices):
        off = (voice - (voices - 1) / 2) * cents + dice.uniform(-1, 1)
        hz = sounds.note_hz(note) * 2 ** (off / 1200)
        # The middle voice leads. Equal voices would now and then cancel to a hole.
        share = 1 if voice == voices // 2 else 0.35
        for n, level in enumerate(partials, 1):
            if not level or hz * n > TOP_HZ:
                continue
            # Higher partials come and go slowly, so a held chord stays alive.
            swell = 1 + 0.35 * np.sin(2 * np.pi * dice.uniform(0.08, 0.3) * times
                                      + dice.uniform(0, 2 * np.pi)) * (n > 1)
            result += (share * level * (0.35 + 0.65 * bright) ** (n - 1) * swell
                       * np.sin(2 * np.pi * hz * n * times + dice.uniform(0, 2 * np.pi)))
    return result / voices * held(times, hold, attack, release)


# --- Instruments ---------------------------------------------------------------

def warm_pad(dice, note, beats, bright):
    """Like soft strings."""
    return pad(dice, note, beats, bright, [1, 0.5, 0.3, 0.16, 0.09, 0.05, 0.03], 1.1, 2.2)


def hollow_pad(dice, note, beats, bright):
    """Mostly odd partials, like a closed pipe, with a little breath."""
    result = pad(dice, note, beats, bright, [1, 0.06, 0.3, 0.03, 0.1, 0, 0.03], 1.6, 2.6,
                 cents=4)
    hz = sounds.note_hz(note)
    breath = noise(dice, len(result) / RATE, hz * 1.8, hz * 2.2)[:len(result)]
    return result + 0.012 * breath * held(seconds(len(result) / RATE), beats * 60 / music.BPM,
                                          1.6, 2.6)


def harp(dice, note, beats, bright):
    """A soft plucked string. High partials fade first."""
    hz = sounds.note_hz(note)
    ring = 2.6 * (262 / hz) ** 0.4
    return struck(dice, hz, [(n * (1 + 0.00012 * n * n), (0.45 + 0.25 * bright) ** (n - 1),
                              ring / (0.7 + 0.45 * (n - 1))) for n in range(1, 9)],
                  ring, attack=0.004)


def kalimba(dice, note, beats, bright):
    """A thumb piano: a short round note with a dull wooden knock."""
    hz = sounds.note_hz(note)
    result = struck(dice, hz, [(1, 1, 1.1), (2, 0.16, 0.5), (3, 0.07, 0.3),
                               (5.333, 0.10 + 0.1 * bright, 0.12)], 1.2, attack=0.002)
    knock = noise(dice, 0.04, 250, 700) * decay(seconds(0.04), 0.03) * rise(seconds(0.04), 0.002)
    result[:len(knock)] += 0.12 * knock
    return result


def flute(dice, note, beats, bright):
    """A low wooden flute: nearly a sine, with breath and a late, slow vibrato."""
    hold = beats * 60 / music.BPM * 0.96
    times = seconds(hold + 0.3)
    hz = sounds.note_hz(note)
    wave = 0.0035 * rise(np.maximum(times - 0.35, 0), 0.6) * np.sin(
        2 * np.pi * dice.uniform(4.6, 5.2) * times)
    scoop = -0.012 * decay(times, 0.25)  # The note starts a little low.
    turn = 2 * np.pi * hz * np.cumsum(1 + wave + scoop) / RATE
    tone = sum(level * np.sin(n * turn) for n, level in
               ((1, 1), (2, 0.22 + 0.15 * bright), (3, 0.12), (4, 0.03)))
    breath = noise(dice, len(times) / RATE, hz * 1.5, hz * 3)[:len(times)]
    return ((tone + breath * (0.03 + 0.12 * decay(times, 0.25)))
            * held(times, hold, 0.09, 0.3) * (0.8 + 0.2 * rise(times, 0.7)))


def strings(dice, note, beats, bright):
    """A slow, high line behind the tune."""
    return pad(dice, note, beats, bright, [1, 0.4, 0.2, 0.08, 0.03], 0.5, 1.0, voices=3, cents=6)


def round_bass(dice, note, beats, bright):
    """Low and long. The second and third partials carry it on a small speaker."""
    hold = beats * 60 / music.BPM
    times = seconds(hold + 0.6)
    turn = 2 * np.pi * sounds.note_hz(note) * times
    tone = np.sin(turn) + 0.5 * np.sin(2 * turn) + 0.22 * np.sin(3 * turn) + 0.1 * np.sin(4 * turn)
    return tone * held(times, hold, 0.05, 0.6) * (0.45 + 0.55 * decay(times, 4))


def plucked_bass(dice, note, beats, bright):
    """Short and dry, like a gut string."""
    return struck(dice, sounds.note_hz(note),
                  [(1, 1, 1.0), (2, 0.6, 0.7), (3, 0.3, 0.45), (4, 0.15, 0.3), (5, 0.08, 0.2)],
                  1.0, attack=0.005)


def shaker(dice, note, beats, bright):
    times = seconds(0.12)
    return noise(dice, 0.12, 4000, 8000) * rise(times, 0.02) * decay(times, 0.14)


def soft_drum(dice, note, beats, bright):
    """One round low beat, sliding down to a steady tone."""
    times = seconds(0.5)
    turn = 2 * np.pi * (65 * times + 45 * 0.03 * (1 - np.exp(-times / 0.03)))
    tone = np.sin(turn) + 0.3 * np.sin(2 * turn)
    return tone * held(times, 0.4, 0.004, 0.1) * decay(times, 0.6)


def frame_drum(dice, note, beats, bright):
    """A skin drum with a soft slap. A real skin rings out of tune, this one on A, E and D."""
    result = struck(dice, 110 * dice.uniform(0.995, 1.005),
                    [(1, 1, 0.5), (1.5, 0.5, 0.35), (2, 0.35, 0.25), (2.667, 0.2, 0.2)],
                    0.5, attack=0.004)
    slap = noise(dice, 0.06, 300, 1200) * decay(seconds(0.06), 0.05) * rise(seconds(0.06), 0.003)
    result[:len(slap)] += 0.12 * slap
    return result


def log_tap(dice, note, beats, bright):
    """A tap on hollow wood. Lower than the sound of a throw, so that the two stay apart."""
    hz = sounds.note_hz(note) * dice.uniform(0.995, 1.005)
    return struck(dice, hz, [(1, 1, 0.13), (2.667, 0.25, 0.05)], 0.16, attack=0.002)


def water_drop(dice, note, beats, bright):
    """A drop that slides up to its note. A throw slides down."""
    times = seconds(0.35)
    hz = sounds.note_hz(note)
    turn = 2 * np.pi * hz * (times - 0.35 * 0.025 * (1 - np.exp(-times / 0.025)))
    return np.sin(turn) * held(times, 0.3, 0.006, 0.05) * decay(times, 0.35)


# --- Mixer ---------------------------------------------------------------------

def round_the_ring(track, gain):
    """Applies gain(frequencies in Hz) to a track that goes round."""
    spectrum = np.fft.rfft(track, axis=0)
    shape = gain(np.fft.rfftfreq(len(track), 1 / RATE))
    return np.fft.irfft(spectrum * shape[:, None], len(track), axis=0)


def add(track, sound, start, pan=0.0):
    """Mixes one channel into a ring of two at sample `start`. pan goes from -1 to 1."""
    angle = (pan + 1) * np.pi / 4
    places = (start + np.arange(len(sound))) % len(track)
    # No sound is longer than the ring, so no place is there twice.
    track[places] += sound[:, None] * np.sqrt(2) * np.array([np.cos(angle), np.sin(angle)])


def room(dice, fade, dark_hz):
    """The echo of a wide place: noise that fades by 60 dB in `fade` seconds, highs sooner."""
    times = seconds(fade * 1.2)
    bands = ((120, 500, 1.0), (500, 2000, 0.85), (2000, 6000, 0.5))
    sides = []
    for _ in range(2):
        side = sum(noise(dice, len(times) / RATE, low, high)[:len(times)]
                   * decay(times, fade * share) * np.sqrt(high - low) for low, high, share in bands)
        sides.append(side * held(times, times[-1] - 0.1, 0.012, 0.1))
    result = np.stack(sides, axis=1)
    hz = np.fft.rfftfreq(len(times), 1 / RATE)
    soft = 1 / np.sqrt(1 + (hz / dark_hz) ** 4)
    result = np.fft.irfft(np.fft.rfft(result, axis=0) * soft[:, None], len(times), axis=0)
    return result / np.sqrt(np.sum(result ** 2, axis=0))


def with_room(send, echo, delay=0.018):
    """The echo of a ring. It goes round too, which hides the loop point."""
    late = np.roll(send, round(delay * RATE), axis=0)
    return np.fft.irfft(np.fft.rfft(late, axis=0) * np.fft.rfft(echo, len(send), axis=0),
                        len(send), axis=0)


def limited(track, top):
    """Turns the ring down smoothly around each peak above `top`, both channels together."""
    reach = RATE // 200  # 5 ms each way.
    size = np.abs(track).max(axis=1)
    need = np.minimum(1, top / np.maximum(size, 1e-9))
    lowest = np.lib.stride_tricks.sliding_window_view(
        np.pad(need, reach, mode="wrap"), 2 * reach + 1).min(axis=1)
    shape = np.hanning(2 * reach + 3)[1:-1]
    smooth = np.convolve(np.pad(lowest, reach, mode="wrap"), shape / shape.sum(), mode="valid")
    return track * smooth[:, None]
