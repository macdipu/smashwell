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


def concertina(dice, note, beats, bright):
    """Two reeds a little apart, so they tremble slowly, pushed by a bellows."""
    hold = max(0.15, beats * 60 / music.BPM * 0.94)
    times = seconds(hold + 0.25)
    result = np.zeros(len(times))
    for off, share in ((-0.6, 1), (0.6, 0.45)):  # In Hz: it trembles about once a second.
        hz = sounds.note_hz(note) + off
        for n, level in enumerate((1, 0.62, 0.36, 0.24, 0.2, 0.1, 0.08, 0.04), 1):
            if hz * n < TOP_HZ:
                result += (share * level * (0.45 + 0.55 * bright) ** (n - 1)
                           * np.sin(2 * np.pi * hz * n * times + dice.uniform(0, 2 * np.pi)))
    push = 0.75 + 0.25 * np.sin(np.pi * np.minimum(times / hold, 1))
    return result * push * held(times, hold, 0.06, 0.25)


def guitar(dice, note, beats, bright):
    """A string of gut, plucked near its middle: weak even partials and a short warm ring."""
    hz = sounds.note_hz(note)
    ring = 1.5 * (196 / hz) ** 0.3
    result = struck(dice, hz, [(n * (1 + 0.00006 * n * n),
                                abs(np.sin(np.pi * n * 0.4)) * (0.42 + 0.2 * bright) ** (n - 1),
                                ring / (0.6 + 0.4 * n)) for n in range(1, 8)],
                    ring, attack=0.004)
    body = seconds(0.09)
    result[:len(body)] += (0.1 * np.sin(2 * np.pi * 110 * body) * decay(body, 0.08)
                           * rise(body, 0.004))
    return result


def tide_pad(dice, note, beats, bright):
    """A clear held chord that comes in and draws back like water, once in every two bars."""
    result = pad(dice, note, beats, bright, [1, 0.28, 0.05, 0.1, 0, 0.03], 1.4, 2.4, cents=3)
    turn = seconds(len(result) / RATE)[:len(result)] * music.BPM / 60 / 8
    return result * (0.3 + 0.7 * np.sin(np.pi * (turn % 1)) ** 2)


def surf(dice, note, beats, bright):
    """A small wave that runs up the sand and back: noise that opens and closes again."""
    times = seconds(beats * 60 / music.BPM + 1)
    place = times / times[-1]
    low, high = noise(dice, len(times) / RATE, 250, 700), noise(dice, len(times) / RATE, 700, 1800)
    top = 0.38  # It comes faster than it goes.
    shape = np.where(place < top, place / top, (1 - place) / (1 - top))
    return (low[:len(times)] * shape ** 1.5 + 0.6 * high[:len(times)] * shape ** 3)


def vibes(dice, note, beats, bright):
    """Metal bars over open pipes: a round note with a slow tremble and a short clear strike."""
    hz = sounds.note_hz(note)
    ring = 4.2 * (440 / hz) ** 0.5
    result = struck(dice, hz, [(1, 1, ring), (2, 0.06, ring / 2), (4, 0.16 + 0.12 * bright, 0.9),
                               (10, 0.03 * bright, 0.12)], ring, attack=0.003)
    times = seconds(ring)
    return result * (1 - 0.22 * (0.5 - 0.5 * np.cos(2 * np.pi * 4 * times)))


def lute(dice, note, beats, bright):
    """A dark short-necked lute: a hard pluck, full in the middle and soon gone."""
    hz = sounds.note_hz(note)
    ring = 1.2 * (196 / hz) ** 0.3
    levels = (0.65, 1, 0.7, 0.55, 0.3, 0.25, 0.14, 0.1, 0.05)
    result = struck(dice, hz, [(n * (1 + 0.0001 * n * n), level * (0.5 + 0.4 * bright) ** (n - 1),
                                ring / (0.7 + 0.3 * n)) for n, level in enumerate(levels, 1)],
                    ring, attack=0.003)
    click = noise(dice, 0.02, 500, 1500) * decay(seconds(0.02), 0.02) * rise(seconds(0.02), 0.004)
    result[:len(click)] += 0.12 * click
    return result


def tom(dice, note, beats, bright):
    """A deep drum that is tuned.

    It keeps its pitch and rings long for a drum: a short low beat spreads over the notes beside
    its own.
    """
    times = seconds(1.1)
    hz = sounds.note_hz(note)
    turn = 2 * np.pi * hz * times
    tone = (np.sin(turn) + 0.4 * np.sin(2 * turn) * decay(times, 0.3)
            + 0.2 * np.sin(3 * turn) * decay(times, 0.2))
    slap = noise(dice, 0.05, 250, 900) * decay(seconds(0.05), 0.04) * rise(seconds(0.05), 0.003)
    result = tone * held(times, 0.8, 0.008, 0.3) * decay(times, 1.6)
    result[:len(slap)] += 0.14 * slap
    return result


def embers(dice, note, beats, bright):
    """A low drone of reeds that glows and dims twice in each beat."""
    result = pad(dice, note, beats, bright, [1, 0.7, 0.55, 0.35, 0.25, 0.15, 0.1], 0.6, 0.9,
                 cents=5)
    turn = seconds(len(result) / RATE)[:len(result)] * music.BPM / 60 * 2
    # An even wave. A sharper one adds tones between the notes.
    return result * (0.6 - 0.4 * np.cos(2 * np.pi * (turn - 0.1)))


def chain(dice, note, beats, bright):
    """A link of iron, damped. All its partials are notes of the scale if `note` is an A or D."""
    return struck(dice, sounds.note_hz(note), [(1, 1, 0.22), (2.25, 0.7, 0.16), (3, 0.5, 0.14),
                                               (4, 0.3, 0.1)], 0.28, attack=0.003)


def sequence(dice, note, beats, bright):
    """A short electric note that closes at once, for fast even patterns."""
    hz = sounds.note_hz(note)
    return struck(dice, hz, [(n, 0.8 ** (n - 1) / n, 0.5 / (0.5 + 0.55 * n) * (0.7 + 0.6 * bright))
                             for n in range(1, 7)], 0.5, attack=0.004)


def theremin(dice, note, beats, bright):
    """A voice from nowhere: a pure tone that glides up to its note and then trembles."""
    hold = beats * 60 / music.BPM * 0.97
    times = seconds(hold + 0.45)
    glide = 2 ** (-2 * np.exp(-times / 0.045) / 12)
    wave = 1 + 0.006 * rise(np.maximum(times - 0.3, 0), 0.8) * np.sin(
        2 * np.pi * dice.uniform(5.2, 5.7) * times)
    turn = 2 * np.pi * sounds.note_hz(note) * np.cumsum(glide * wave) / RATE
    tone = np.sin(turn) + (0.12 + 0.12 * bright) * np.sin(2 * turn) + 0.05 * np.sin(3 * turn)
    return tone * held(times, hold, 0.14, 0.45)


def deep(dice, note, beats, bright):
    """A very low held tone with a soft start. Its octave and twelfth carry it on a phone."""
    hold = beats * 60 / music.BPM
    times = seconds(hold + 1.2)
    turn = 2 * np.pi * sounds.note_hz(note) * times
    tone = np.sin(turn) + 0.45 * np.sin(2 * turn) + 0.3 * np.sin(4 * turn)
    return tone * held(times, hold, 0.015, 1.2) * (0.5 + 0.5 * decay(times, 2.5))


def dulcimer(dice, note, beats, bright):
    """Two wires under a small hammer, slightly apart. Clear, hard and quick."""
    hz, ring = sounds.note_hz(note), 1.7 * (440 / sounds.note_hz(note)) ** 0.4
    return sum(struck(dice, hz * 2 ** (cents / 1200),
                      [(n * (1 + 0.0002 * n * n), (0.5 + 0.18 * bright) ** (n - 1),
                        ring / (0.5 + 0.6 * n)) for n in range(1, 9)], ring, attack=0.0015)
               for cents in (-2.5, 2.5))


def pizzicato(dice, note, beats, bright):
    """A plucked fiddle: a short, round ring."""
    return struck(dice, sounds.note_hz(note),
                  [(1, 1, 0.7), (2, 0.5, 0.45), (3, 0.22, 0.25), (4, 0.1, 0.15)], 0.6,
                  attack=0.0025)


def shiver(dice, note, beats, bright):
    """High fiddles that tremble four times in a beat, thin and cold."""
    result = pad(dice, note, beats, bright, [1, 0.3, 0.2, 0.08], 0.9, 1.4, cents=7)
    turn = seconds(len(result) / RATE)[:len(result)] * music.BPM / 60 * 4
    return result * (0.55 + 0.45 * np.cos(2 * np.pi * turn))


def ice_tick(dice, note, beats, bright):
    """A tiny crack in ice."""
    times = seconds(0.05)
    return noise(dice, 0.05, 2500, 6000) * rise(times, 0.003) * decay(times, 0.05)


# In a chord, the third partial of an E and the fifth of a G or D are notes out of the scale. In a
# reed or a voice the wood or the throat can make them louder than the note itself, so here they
# are held back.
SOFTER = {3: 0.4, 5: 0.35, 6: 0.6, 7: 0.35, 9: 0.5}


def muted(dice, note, beats, bright):
    """A string that a finger damps: a dry, round knock with a pitch. Low ones ring longer."""
    hz = sounds.note_hz(note)
    ring = 0.75 * (262 / hz) ** 0.8
    return struck(dice, hz,
                  [(n, SOFTER.get(n, 1) * (0.5 + 0.2 * bright) ** (n - 1), ring / (0.7 + 0.35 * n))
                   for n in range(1, 7)], ring + 0.05, attack=0.004)


def bassoon(dice, note, beats, bright):
    """A low reed in short dry notes. The wood sounds best near 480 Hz, whatever the note."""
    hold = max(0.12, beats * 60 / music.BPM * (0.62 if beats < 1.5 else 0.85))
    times, hz = seconds(hold + 0.12), sounds.note_hz(note)
    result = np.zeros(len(times))
    for n in range(1, int(3000 / hz) + 1):
        level = (0.6 * np.exp(-((hz * n - 480) / 240) ** 2)
                 + 0.2 * np.exp(-((hz * n - 1150) / 260) ** 2)
                 + 0.6 / n) * (0.4 + 0.6 * bright) ** (hz * n / 1000) * SOFTER.get(n, 1)
        result += level * np.sin(2 * np.pi * hz * n * times + dice.uniform(0, 2 * np.pi))
    return result * held(times, hold, 0.028, 0.12) * (0.7 + 0.3 * decay(times, 0.5))


def cog(dice, note, beats, bright):
    """The tick of a small steel tooth."""
    return struck(dice, sounds.note_hz(note), [(1, 1, 0.09), (1.5, 0.45, 0.07), (2, 0.2, 0.05)],
                  0.14, attack=0.003)


def puff(dice, note, beats, bright):
    """Steam from a valve."""
    times = seconds(0.3)
    return noise(dice, 0.3, 1100, 1900) * held(times, 0.2, 0.015, 0.1) * decay(times, 0.4)


def spring(dice, note, beats, bright):
    """A coil that is let go: its pitch shakes round the note and comes to rest."""
    times = seconds(1.0)
    shake = 0.03 * decay(times, 0.7) * np.sin(2 * np.pi * 9 * times)
    turn = 2 * np.pi * sounds.note_hz(note) * np.cumsum(1 + shake) / RATE
    return ((np.sin(turn) + 0.4 * np.sin(2 * turn) + 0.25 * np.sin(3 * turn))
            * held(times, 0.8, 0.006, 0.2) * decay(times, 1.1))


def felt_piano(dice, note, beats, bright):
    """A piano with felt between hammers and strings. The key ends the note, softly."""
    hz, hold = sounds.note_hz(note), beats * 60 / music.BPM
    ring = 3.4 * (262 / hz) ** 0.5
    result = struck(dice, hz, [(n * (1 + 0.0003 * n * n), (0.34 + 0.26 * bright) ** (n - 1),
                                ring / (0.6 + 0.4 * n)) for n in range(1, 8)],
                    max(hold, 0.3) + 0.5, attack=0.008)
    return result * held(seconds(len(result) / RATE)[:len(result)], max(hold, 0.3), 0.001, 0.45)


def mirror_note(dice, note, beats, bright):
    """A piano note backwards: it grows out of nothing and is gone where it would begin."""
    hold, hz = beats * 60 / music.BPM, sounds.note_hz(note)
    times = seconds(hold + 0.06)
    back = np.maximum(hold - times, 0)
    result = sum((0.4 + 0.2 * bright) ** (n - 1) * decay(back, 2.6 / (0.6 + 0.4 * n))
                 * np.sin(2 * np.pi * hz * n * times + dice.uniform(0, 2 * np.pi))
                 for n in range(1, 6))
    return result * held(times, hold, 0.3, 0.06)


def fiddle(dice, note, beats, bright):
    """One bowed fiddle, played wildly: each note is pulled up and shakes when it is held."""
    hold = beats * 60 / music.BPM * 0.97
    times, hz = seconds(hold + 0.16), sounds.note_hz(note)
    shake = 0.006 * rise(np.maximum(times - 0.15, 0), 0.35) * np.sin(
        2 * np.pi * dice.uniform(5.6, 6.3) * times)
    turn = 2 * np.pi * hz * np.cumsum(1 + shake - 0.025 * decay(times, 0.12)) / RATE
    tone = sum(level * (0.45 + 0.55 * bright) ** (n - 1) * np.sin(n * turn)
               for n, level in enumerate((0.8, 1, 0.5, 0.42, 0.25, 0.12, 0.08), 1)
               if hz * n < TOP_HZ)
    return tone * held(times, hold, 0.045, 0.16) * (0.75 + 0.25 * decay(times, 0.6))


def bow_stroke(dice, note, beats, bright):
    """Many low strings with one short, rough stroke."""
    times, hz = seconds(0.42), sounds.note_hz(note)
    result = np.zeros(len(times))
    for cents, share in ((0, 1), (-7, 0.4), (6, 0.4)):
        for n in range(1, 10):
            result += (share * SOFTER.get(n, 1) * (0.55 + 0.3 * bright) ** (n - 1) * np.sin(
                2 * np.pi * hz * 2 ** (cents / 1200) * n * times + dice.uniform(0, 2 * np.pi)))
    return result * held(times, 0.2, 0.014, 0.2) * decay(times, 0.9)


def thunder(dice, note, beats, bright):
    """A roll on a great drum that grows until it breaks off. Tuned, like tom."""
    hold = beats * 60 / music.BPM
    times = seconds(hold + 0.7)
    turn = 2 * np.pi * sounds.note_hz(note) * times
    tone = np.sin(turn) + 0.6 * np.sin(2 * turn) + 0.3 * np.sin(3 * turn)
    strokes = 0.85 + 0.15 * np.cos(2 * np.pi * music.BPM / 60 * 8 * times)
    grows = 0.12 + 0.88 * np.minimum(times / hold, 1) ** 2
    return tone * strokes * grows * held(times, hold, 0.05, 0.7)


def gust(dice, note, beats, bright):
    """Wind that howls round one note, and sinks again."""
    hold, hz = beats * 60 / music.BPM, sounds.note_hz(note)
    times = seconds(hold)
    air = noise(dice, hold, 1, 14)[:len(times)]  # It wavers slowly, so it stays near its note.
    turn = 2 * np.pi * hz * times + 0.8 * np.cumsum(air) * 2 * np.pi / RATE
    howl = noise(dice, hold, hz * 0.97, hz * 1.03)[:len(times)]
    return (np.sin(turn) + 0.5 * howl) * np.sin(np.pi * times / hold) ** 2


def steel_pan(dice, note, beats, bright):
    """A tuned steel drum. The octave blooms just after the stroke."""
    hz, times = sounds.note_hz(note), seconds(1.3)

    def part(ratio, level, fade, attack):
        return (level * np.sin(2 * np.pi * hz * ratio * times + dice.uniform(0, 2 * np.pi))
                * rise(times, attack) * decay(times, fade))
    result = (part(1, 1, 1.3, 0.006) + part(2.003, 0.75, 0.9, 0.035)
              + part(3, 0.22 + 0.15 * bright, 0.45, 0.02) + part(4.01, 0.16 * bright, 0.3, 0.008))
    return result * held(times, 1.2, 0.001, 0.1)


def offbeat_reed(dice, note, beats, bright):
    """A small electric organ that only gets a short push."""
    times, hz = seconds(0.3), sounds.note_hz(note)
    tone = sum(level * np.sin(2 * np.pi * hz * n * times + dice.uniform(0, 2 * np.pi))
               for n, level in ((1, 1), (2, 0.6), (3, 0.3), (4, 0.15 + 0.1 * bright)))
    return tone * held(times, 0.13, 0.012, 0.09)


def bubble(dice, note, beats, bright):
    """Air that rises through water: a short low sound that slides up."""
    times, hz = seconds(0.2), sounds.note_hz(note)
    turn = 2 * np.pi * hz * (times + 0.45 * 0.03 * np.exp(-times / 0.03))
    return np.sin(turn) * held(times, 0.12, 0.008, 0.08) * decay(times, 0.3)


def swell_pad(dice, note, beats, bright):
    """Warm water that lifts and drops everything once in a bar."""
    result = pad(dice, note, beats, bright, [1, 0.42, 0.22, 0.16, 0.06], 0.9, 1.8, voices=3,
                 cents=8)
    turn = seconds(len(result) / RATE)[:len(result)] * music.BPM / 60 / music.BEATS
    return result * (0.7 - 0.3 * np.cos(2 * np.pi * (turn - 0.12)))


def choir(dice, note, beats, bright):
    """Three singers on one note, on "ah"."""
    hold = beats * 60 / music.BPM * 0.98
    times, hz = seconds(hold + 0.6), sounds.note_hz(note)
    levels = [((0.7 * np.exp(-((hz * n - 560) / 260) ** 2)
                + 0.3 * np.exp(-((hz * n - 1080) / 230) ** 2)
                + 0.05 * bright * np.exp(-((hz * n - 2650) / 350) ** 2) + 0.35 / n ** 1.5)
               * (0.55 + 0.45 * bright) ** (n - 1) * SOFTER.get(n, 1))
              for n in range(1, int(3200 / hz) + 1)]
    result = np.zeros(len(times))
    for cents, share in ((0, 1), (-9, 0.45), (8, 0.45)):
        shake = 0.004 * rise(np.maximum(times - 0.3, 0), 0.6) * np.sin(
            2 * np.pi * dice.uniform(4.6, 5.6) * times + dice.uniform(0, 2 * np.pi))
        turn = (2 * np.pi * hz * 2 ** (cents / 1200) * np.cumsum(1 + shake) / RATE
                + dice.uniform(0, 2 * np.pi))
        result += share * sum(level * np.sin(n * turn) for n, level in enumerate(levels, 1))
    return result * held(times, hold, 0.13, 0.6)


def heart(dice, note, beats, bright):
    """One soft, huge beat from below the floor."""
    times = seconds(1.2)
    turn = 2 * np.pi * sounds.note_hz(note) * times
    tone = np.sin(turn) + 0.5 * np.sin(2 * turn) * decay(times, 0.6)
    return tone * held(times, 0.8, 0.014, 0.4) * decay(times, 1.5)


def splinter(dice, note, beats, bright):
    """A thin pane that is touched: clear, short and small."""
    return struck(dice, sounds.note_hz(note), [(1, 1, 0.8), (2.0, 0.1, 0.3), (3.0, 0.14, 0.2)],
                  0.8, attack=0.005)


def electric_piano(dice, note, beats, bright):
    """A small hammer on a steel tine: round and warm, with a little bell in front."""
    hz, hold = sounds.note_hz(note), max(0.18, beats * 60 / music.BPM * 0.9)
    result = struck(dice, hz, [(1, 1, 2.8), (2, 0.2 + 0.25 * bright, 1.3), (3, 0.1, 0.7),
                               (4, 0.12 * bright, 0.3)], hold + 0.3, attack=0.006)
    return result * held(seconds(len(result) / RATE)[:len(result)], hold, 0.001, 0.25)


def clarinet(dice, note, beats, bright):
    """Low and hollow, with hardly any even partials. It starts and ends without an edge."""
    hold = beats * 60 / music.BPM * 0.93
    times, hz = seconds(hold + 0.22), sounds.note_hz(note)
    tone = sum(level * (0.5 + 0.5 * bright) ** ((n - 1) / 2)
               * np.sin(2 * np.pi * hz * n * times + dice.uniform(0, 2 * np.pi))
               for n, level in ((1, 1), (2, 0.05), (3, 0.34), (4, 0.06), (5, 0.18), (7, 0.08)))
    return tone * held(times, hold, 0.06, 0.22) * (0.8 + 0.2 * np.sin(
        np.pi * np.minimum(times / hold, 1)))


def walking_bass(dice, note, beats, bright):
    """A tall bass, plucked with the side of a finger, each note until the next."""
    hz, hold = sounds.note_hz(note), beats * 60 / music.BPM * 0.93
    result = struck(dice, hz, [(1, 0.9, 1.9), (2, 0.85, 1.2), (3, 0.42, 0.7), (4, 0.2, 0.45),
                               (5, 0.1, 0.3)], hold + 0.15, attack=0.009)
    return result * held(seconds(len(result) / RATE)[:len(result)], hold, 0.001, 0.12)


def brush(dice, note, beats, bright):
    """Wires that stroke a drum."""
    times = seconds(0.2)
    return noise(dice, 0.2, 1200, 4500) * held(times, 0.12, 0.022, 0.08) * decay(times, 0.3)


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
