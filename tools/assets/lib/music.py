"""The grid of the music loops, their measurements, and the rules that check.py uses.

A loop is a numpy array with one row for each sample and one column for each channel, at
sounds.RATE. After the last row comes the first one again, so every measurement of the seam
puts the end in front of the start. No measurement can say whether music is pleasant.
"""

import math
import struct

import numpy as np

import sounds

RATE = sounds.RATE
BPM = 96
BEATS = 4  # In a bar.
BARS = 24
BEAT = RATE * 60 // BPM  # Samples. 30,000, so every beat and half beat is a whole number.
BAR = BEAT * BEATS
LENGTH = BAR * BARS  # 2,880,000 samples, exactly 60 s.

CHANNELS = 2
BITRATES = range(192000, 63999, -8000)  # What to ask for. Quiet music gets less than that.
WANTED_BYTES = 720_000  # 96 kbit/s, docs/audio.md.
LOUDNESS = -16.0  # docs/audio.md, in LUFS over the whole loop.
SCALE = (0, 2, 4, 7, 9)  # C, D, E, G and A: C major and A minor pentatonic, like the chimes.

# We chose the limits from here on.
LOUDNESS_TOLERANCE_DB = 1.0
MAX_BYTES = 760_000  # 25 loops then stay under 19 MB. docs/assets.md plans 18.
JUMP_SECONDS = 0.01
MAX_JUMP = 1.5  # Times the largest jump in the 10 ms before and after the seam.
MAX_STEP_DB = 1.0  # More than the largest change at the 23 other bar lines.
MAX_HOLE_DB = 3.0  # Deeper than the deepest hole at the 23 other bar lines.
MIN_CHANGE_DB = 5.0  # In repeats. Two bars played again and again give under 1.
MIN_IN_SCALE = 0.9
MIN_DIFFERENCE_DB = 8.0  # In difference_db. The same piece from another seed gives up to 4.7.
MAX_PHONE_LOSS_DB = 6.0
MAX_BRIGHT_DB = -20.0  # Above 2 kHz, where breaking glass must be heard.

# Set between worlds 1 and 2, which are approved, and the same loops with one fault added. The
# numbers in brackets are the worst of those two loops, then the mildest fault that was tried.
MAX_CLICK = 6.0  # Times the sharpest corner within 5 ms (2.9, 8.9). 4.1 in world 5.
MAX_CRACKLE = 8.0  # Times the usual corner within 10 ms (3.8, 9.6). 6.0 in world 5.
MAX_GAP_DB = 20.0  # Under the sound on both sides (12.3, 21.9). 15.3 in world 3.
MAX_QUIET_DB = 35.0  # Under the mean of the loop. Finds long gaps with soft ends (27, 114).
MIN_ON_GRID = 0.5  # The share of attacks on a quarter beat (0.71, 0.30). Chance gives 0.27.
MIN_PART_ON_GRID = 0.4  # The same in every 4 bars (0.56, 0.14), for a part that is moved.
MAX_MONO_LOSS_DB = 2.0  # (1.2, 3.0 for two sides that have nothing in common).
MAX_BAND_MONO_LOSS_DB = 6.0  # In a third of an octave (4.0, over 10 for one part turned over).
MAX_WRONG_NOTE_DB = -17.0  # Within 0.6 s, compared with the loop (-21.5, -13.8).
MAX_WRONG_HELD_DB = -28.0  # The same within 10 s (-31.9, -23.8).


# --- Saving --------------------------------------------------------------------

EXTRA = 2 * RATE  # Samples after the loop, which are its start again.


def packets(data):
    """The packets of an Ogg file, put together from its pages."""
    result, part = [], b""
    for page in sounds.pages(data):
        at = 27 + page[26]
        for size in page[27:at]:
            part += page[at:at + size]
            at += size
            if size < 255:
                result.append(part)
                part = b""
    return result


def _page(body, sizes, end, flag, number):
    page = (b"OggS\0" + bytes([flag]) + struct.pack("<qIII", end, sounds.SERIAL, number, 0)
            + bytes([len(sizes)]) + bytes(sizes) + body)
    return page[:22] + struct.pack("<I", sounds.page_checksum(page)) + page[26:]


def closed(data, before, length):
    """Cuts a loop without a seam from a Vorbis file of the loop and some more of it around.

    before: how many samples are in front of the loop.

    Vorbis saves sound in blocks that overlap, and changes each a little. The end and the start
    of a loop are normally in different blocks, so they no longer meet, and that clicks. In
    the longer file one block has its middle exactly on the loop point. That block becomes
    the first and the last one of the result. A decoder gives nothing for the first block
    alone, so the sound starts and ends in the middle of the same block, and joins itself.
    It also gives exactly `length` samples, with nothing to cut off.

    The blocks at both ends must have the same size to be exchanged. Here both are short.
    """
    found = packets(data)
    head, blocks = found[:3], found[3:]
    exponents = head[0][28]
    if any(block[0] & 1 for block in blocks):
        raise sounds.SoundError("has a packet that is not sound")
    sizes = [1 << (exponents >> 4 if block[0] >> 1 & 1 else exponents & 15) for block in blocks]
    ends = [0]  # Samples that are known after each block.
    for one, following in zip(sizes, sizes[1:]):
        ends.append(ends[-1] + (one + following) // 4)
    short = min(sizes)
    places = {end: i for i, (end, size) in enumerate(zip(ends, sizes)) if size == short}
    if before not in places or before + length not in places:
        raise sounds.SoundError("has no short Vorbis blocks on the loop point")
    first, last = places[before], places[before + length]
    blocks = [blocks[last], *blocks[first + 1:last + 1]]
    ends = [end - before for end in ends[first:last + 1]]

    result = [_page(head[0], [len(head[0])], 0, 2, 0)]
    waiting, sizes_waiting = b"", []

    def lacing(packet):
        return [255] * (len(packet) // 255) + [len(packet) % 255]
    for packet in head[1:]:
        waiting += packet
        sizes_waiting += lacing(packet)
    result.append(_page(waiting, sizes_waiting, 0, 0, 1))  # The headers have a page of their own.
    waiting, sizes_waiting, end = b"", [], 0
    for packet, after in zip(blocks, ends):
        if len(sizes_waiting) + len(lacing(packet)) > 255:
            result.append(_page(waiting, sizes_waiting, end, 0, len(result)))
            waiting, sizes_waiting = b"", []
        waiting += packet
        sizes_waiting += lacing(packet)
        end = after
    result.append(_page(waiting, sizes_waiting, end, 4, len(result)))
    return b"".join(result)


def write(path, loop, bitrate):
    """Saves a loop as a file that can be played in a circle.

    Vorbis uses short blocks around a sudden loud sound. So there is a knock just outside the
    loop, in the parts that `closed` throws away. Where the blocks lie depends on the music. If
    none is on the loop point, a little more in front of the loop moves them all.
    """
    knock = np.resize([0.7, 0.7, -0.7, -0.7], 64)[:, None]
    for before in (0, *range(4096, 5120, 128)):
        for late in (144, 656, 1168):  # A short block reaches 128 samples to each side.
            front, back = loop[len(loop) - before:].copy(), loop[:EXTRA].copy()
            front[before - 208:before - 144] = knock[:before]  # None if there is no front.
            back[late:late + len(knock)] = knock
            sounds.write(path, np.concatenate([front, loop, back]), channels=CHANNELS,
                         bitrate=bitrate)
            try:
                path.write_bytes(closed(path.read_bytes(), before, len(loop)))
                return
            except sounds.SoundError as error:
                problem = error
    path.unlink()
    raise problem


# --- Loudness ------------------------------------------------------------------

def block_loudness(loop):
    """Loudness in LUFS of each 0.4 s, one every 0.1 s, all channels together (BS.1770)."""
    window, hop = RATE * 2 // 5, RATE // 10
    power = sum(sounds.filtered(channel, sounds.k_weighting) ** 2 for channel in loop.T)
    total = np.concatenate([[0], np.cumsum(power)])
    starts = np.arange(0, len(loop) - window + 1, hop)
    return -0.691 + 10 * np.log10(np.maximum((total[starts + window] - total[starts]) / window,
                                             1e-15))


def loudness(loop):
    """Integrated loudness in LUFS with both gates of ITU-R BS.1770-4."""
    def mean(blocks):
        return 10 * math.log10(np.mean(10 ** (blocks / 10)))
    blocks = block_loudness(loop)
    blocks = blocks[blocks > -70]
    if not len(blocks):
        return sounds.SILENCE_DB
    return float(mean(blocks[blocks > mean(blocks) - 10]))


def true_peak_db(loop):
    """The highest point between the samples too, from 4 times as many samples."""
    size = len(loop)
    return max(sounds.peak_db(np.fft.irfft(np.fft.rfft(channel), size * 4) * 4)
               for channel in loop.T)


# --- Seam ----------------------------------------------------------------------

def around_seam(loop, seconds):
    """The end and then the start, `seconds` of each."""
    size = round(seconds * RATE)
    return np.concatenate([loop[-size:], loop[:size]])


def jumps(loop):
    """For steps in value and in slope: (at the seam, largest nearby, middle of the piece's).

    A click is a sudden change of value or direction. Loud high notes have large ones too, so
    the seam is compared with the 10 ms on both sides of it.
    """
    result = {}
    for order, label in ((1, "value"), (2, "slope")):
        part = np.abs(np.diff(around_seam(loop, JUMP_SECONDS), order, axis=0))
        middle = len(part) // 2
        # A step between two samples shows in one first difference and two second ones.
        at = slice(middle, middle + 1) if order == 1 else slice(middle - 1, middle + 1)
        seam = part[at].max(axis=0)
        near = np.delete(part, np.r_[at], axis=0).max(axis=0)
        worst = int(np.argmax(seam / np.maximum(near, 1e-9)))
        usual = np.abs(np.diff(loop[:, worst], order))
        result[label] = (float(seam[worst]), float(near[worst]), float(np.median(usual)),
                         float(np.mean(usual < seam[worst])))
    return result


def _power(part):
    return max(float(np.mean(part ** 2)), 1e-12)


def _bands(part):
    window = np.hanning(len(part))[:, None]
    power = (np.abs(np.fft.rfft(part * window, axis=0)) ** 2).sum(axis=1)
    hz = np.fft.rfftfreq(len(part), 1 / RATE)
    edges = [60 * 2 ** i for i in range(9)]  # Octaves up to 15 kHz.
    found = [power[(hz >= low) & (hz < high)].sum() for low, high in zip(edges, edges[1:])]
    return 10 * np.log10(np.array(found) / len(part) ** 2 + 1e-9)


def bar_lines(loop):
    """(level step, spectrum step, hole) in dB at each bar line. The first one is the seam.

    Steps compare the 0.1 s before and after. A hole is how far the quietest 20 ms within 0.2 s
    is under the 2 s around the line.
    """
    result, short, long = [], RATE // 10, RATE
    for bar in range(BARS):
        near = np.roll(loop, long - bar * BAR, axis=0)[:2 * long]
        before, after = near[long - short:long], near[long:long + short]
        level = abs(10 * math.log10(_power(after) / _power(before)))
        spectrum = float(np.sqrt(np.mean((_bands(before) - _bands(after)) ** 2)))
        around = near[long - RATE // 5:long + RATE // 5].reshape(20, -1, near.shape[1])
        quiet = min(_power(piece) for piece in around)
        result.append((level, spectrum, 10 * math.log10(_power(near) / quiet)))
    return np.array(result)


# --- Faults anywhere in the loop, which is a ring ------------------------------

def _around(values, first, last):
    """For each place of a ring, its neighbours from `first` to `last` places later."""
    return np.stack([np.roll(values, -i, axis=0) for i in range(first, last + 1)])


def clicks(loop):
    """((times sharper, second) of the sharpest single corner in the wave, the same for crackle).

    Compares the change of slope within 2 ms with that from 2 to 5 ms away on both sides, where
    the sharpest corner counts, and from 2 to 10 ms away, where the usual one does. The first
    finds a click. The second also finds clicks that follow each other so fast that each one
    hides the next. Loud high notes and noise have sharp corners too, but hardly anything else.
    Where nearly nothing sounds, the usual corner of the loop is the measure.
    """
    corners = np.abs(np.diff(np.concatenate([loop[-2:], loop]), 2, axis=0))
    usual = np.maximum(np.sqrt(np.mean(corners ** 2, axis=0)), 1e-9)
    corners = corners.reshape(-1, RATE // 1000, loop.shape[1]).max(axis=1)
    here, result = _around(corners, 0, 1).max(axis=0), []
    for reach, level in ((3, np.max), (8, np.median)):
        near = np.maximum(level(_around(corners, -2 - reach, -3), axis=0),
                          level(_around(corners, 4, 3 + reach), axis=0))
        ratio = (here / np.maximum(near, usual)).max(axis=1)
        worst = int(np.argmax(ratio))
        result.append((float(ratio[worst]), worst / 1000))
    return tuple(result)


def gaps(loop):
    """((dB, second) of the deepest short gap, (dB, second) of the quietest place).

    Each channel is measured by itself in pieces of 5 ms. The slope of the wave counts as well as
    its height, or a deep note would seem to stop wherever it crosses zero. A short gap
    is compared with the usual level in the 0.1 s before and after, whichever is lower, so the
    end of a note is none.
    """
    step = RATE // 400
    slope = (np.roll(loop, -1, axis=0) - np.roll(loop, 1, axis=0)) * RATE / 2
    energy = loop ** 2 + (slope / (2 * np.pi * 100)) ** 2  # At 100 Hz both count the same.
    power = energy.reshape(-1, step, loop.shape[1]).mean(axis=1)
    levels = 10 * np.log10((power + np.roll(power, -1, axis=0)) / 2 + 1e-12)
    sides = np.minimum(np.median(_around(levels, -40, -2), axis=0),
                       np.median(_around(levels, 2, 40), axis=0))
    result = []
    for depth in (sides - levels, 10 * math.log10(energy.mean()) - levels):
        depth = depth.max(axis=1)
        worst = int(np.argmax(depth))
        result.append((float(depth[worst]), worst / 400))
    return tuple(result)


GRID_STEP = 250  # Samples between two measurements: 30 in a quarter beat.


def attacks(loop):
    """How strongly notes begin, for every GRID_STEP samples. Between two attacks it is 0.

    A note begins where a band gets louder than it was in all of the last 0.1 s. Held notes that
    beat against each other rise too, but not above that.
    """
    size, edges = 1024, [100 * 2 ** (i / 2) for i in range(14)]
    ring = np.concatenate([loop[-size // 2:], loop, loop[:size]])
    hz, window = np.fft.rfftfreq(size, 1 / RATE), np.hanning(size)[:, None]
    parts = [np.lib.stride_tricks.sliding_window_view(ring, size, axis=0)[at:at + BAR:GRID_STEP]
             for at in range(0, LENGTH, BAR)]
    levels = []
    for part in parts:
        power = (np.abs(np.fft.rfft(part * window.T, axis=2)) ** 2).sum(axis=1)
        levels.append(np.sqrt(np.stack([power[:, (hz >= low) & (hz < high)].sum(axis=1)
                                        for low, high in zip(edges, edges[1:])], axis=1)))
    levels = np.concatenate(levels)
    rise = np.maximum(levels - _around(levels, -20, -1).max(axis=0), 0).sum(axis=1)
    return np.where(rise == _around(rise, -8, 8).max(axis=0), rise, 0)


def on_grid(loop):
    """How well the attacks fit quarter beats at BPM: (share, lowest share of any 4 bars, the
    place in the bar with the strongest attacks, in beats from 0).

    On a quarter beat means from 10 ms before it to 26 ms after it. Four bars whose attacks are
    less than half as strong as usual, a calm part without a beat, do not count by themselves.
    """
    size = BEAT // 4 // GRID_STEP
    found = np.roll(attacks(loop), 2).reshape(-1, size)  # Now each row begins 10 ms early.
    good, every = found[:, :8].sum(axis=1), np.maximum(found.sum(axis=1), 1e-12)
    parts, strength = (kind.reshape(BARS // 4, -1).sum(axis=1) for kind in (good, every))
    parts = (parts / strength)[strength >= strength.mean() / 2]
    places = good.reshape(-1, BEATS * 4).sum(axis=0)
    return float(good.sum() / every.sum()), float(parts.min()), int(np.argmax(places)) / 4


def mono_loss_db(loop):
    """(how much the loop loses on one speaker, the most that a third of an octave loses in any
    4 bars, the Hz where). Bands more than 20 dB under the strongest of their 4 bars do not count.
    """
    edges, worst = [80 * 2 ** (i / 3) for i in range(24)], (0.0, 0.0)
    heard = np.zeros(2)  # In stereo and in mono, as BS.1770 weights it.
    for part in np.split(loop, BARS // 4):
        hz = np.fft.rfftfreq(len(part), 1 / RATE)
        both = (np.abs(np.fft.rfft(part, axis=0)) ** 2).mean(axis=1)
        one = np.abs(np.fft.rfft(part.mean(axis=1))) ** 2
        weights = sounds.k_weighting(hz) ** 2
        heard += both @ weights, one @ weights
        levels = [(both[band].sum(), one[band].sum(), low) for low, high in zip(edges, edges[1:])
                  for band in [(hz >= low) & (hz < high)]]
        top = max(level for level, *_ in levels)
        worst = max(worst, *((10 * math.log10(level / max(left, level * 1e-6)), low * 2 ** (1 / 6))
                             for level, left, low in levels if level >= max(top / 100, 1e-12)))
    return 10 * math.log10(heard[0] / max(heard[1], heard[0] * 1e-6)), *worst


def wrong_note(loop, seconds):
    """(level in dB compared with the loop, MIDI note, second) of the strongest tone out of the
    scale that sounds for `seconds` or longer.

    Two things look like one and are left out: the edge of a note right beside it that is much
    louder, and the third and fifth partial of a note of the scale, as every string has them.
    Tones between two notes, such as an A half a semitone sharp, are only found if they are held:
    then they are at least 3 dB louder than what is at the two notes. Their number ends in .5.
    """
    mono, size = loop.mean(axis=1), round(seconds * RATE)
    ring, window = np.concatenate([mono, mono[:size]]), np.hanning(size)
    points = max(1 << 16, 1 << math.ceil(math.log2(size)))
    notes = np.arange(0, 100.5, 0.5)  # Between two notes it is 0.3 to 0.7 of a semitone.
    hz = np.fft.rfftfreq(points, 1 / RATE)
    ranges = [np.searchsorted(hz, sounds.note_hz(note + np.array([-1, 1]) * (0.2 if note % 1
                                                                             else 0.3)))
              for note in notes]
    starts = np.arange(0, len(mono), size // 4)
    levels = []
    for start in starts:
        spectrum = np.abs(np.fft.rfft(ring[start:start + size] * window, points))
        levels.append([spectrum[low:max(high, low + 1)].max() for low, high in ranges])
    # A steady tone shows with its own level.
    scale = math.sqrt(2) / window.sum() / math.sqrt(_power(mono))
    levels = 20 * np.log10(np.array(levels) * scale + 1e-6)
    lowest = max(50, 180 / seconds)  # Below it, short notes side by side run into each other.
    found = (-120.0, 0, 0.0)
    for i, note in enumerate(notes[:-1]):
        if note % 12 in SCALE or sounds.note_hz(note) < lowest or (note % 1 and seconds < 5):
            continue
        if note % 1:
            beside, partial = np.maximum(levels[:, i - 1], levels[:, i + 1]) + 3, -120
        else:
            beside = np.maximum(levels[:, i - 2], levels[:, i + 2]) - 6
            partial = np.maximum(levels[:, i - 38], levels[:, i - 56]) - 3
        own = np.where((levels[:, i] > beside) & (levels[:, i] > partial), levels[:, i], -120)
        worst = int(np.argmax(own))
        found = max(found, (float(own[worst]), float(note), starts[worst] / RATE))
    return found


# --- Content -------------------------------------------------------------------

def repeats(loop):
    """(how much bars differ from those some bars later, in dB, how many bars), at the least.

    Compares levels by time and pitch, so new phases or small delays do not count as change.
    """
    bars = fingerprint(loop).reshape(BARS, -1)
    found = [float(np.sqrt(np.mean((bars - np.roll(bars, -later, axis=0)) ** 2)))
             for later in range(1, BARS // 2 + 1)]
    return min(found), int(np.argmin(found)) + 1


def in_scale(loop):
    """The share of the sound from 100 to 1000 Hz that is within 40 cents of the scale."""
    size = RATE * 2
    mono = loop.mean(axis=1)
    power = sum(np.abs(np.fft.rfft(mono[at:at + size] * np.hanning(size))) ** 2
                for at in range(0, len(mono) - size + 1, size // 2))
    hz = np.fft.rfftfreq(size, 1 / RATE)
    part = (hz >= 100) & (hz <= 1000)
    notes = 69 + 12 * np.log2(hz[part] / 440)
    good = (np.abs(notes - np.round(notes)) <= 0.4) & np.isin(np.round(notes) % 12, SCALE)
    return float(power[part][good].sum() / max(power[part].sum(), 1e-12))


def fingerprint(loop):
    """Levels in dB of 20 bands for each half beat, compared with the mean of the loop."""
    mono = loop.mean(axis=1)
    rows = np.abs(np.fft.rfft(mono[:len(mono) // (BEAT // 2) * (BEAT // 2)]
                              .reshape(-1, BEAT // 2) * np.hanning(BEAT // 2), axis=1)) ** 2
    hz = np.fft.rfftfreq(BEAT // 2, 1 / RATE)
    edges = [80 * 2 ** (i / 3) for i in range(21)]
    levels = np.stack([rows[:, (hz >= low) & (hz < high)].sum(axis=1)
                       for low, high in zip(edges, edges[1:])], axis=1)
    return np.maximum(10 * np.log10(levels / levels.mean() + 1e-9), -40)


def difference_db(first, second):
    """How different two loops are: the typical gap between their fingerprints."""
    return float(np.sqrt(np.mean((fingerprint(first) - fingerprint(second)) ** 2)))


def phone_loss_db(loop):
    """How much quieter the loop is on a small speaker."""
    phone = np.stack([sounds.on_a_phone(channel) for channel in loop.T], axis=1)
    return loudness(loop) - loudness(phone)


def bright_db(loop):
    """The level above 2 kHz compared with the whole."""
    return sounds.band_db(loop.mean(axis=1), 2000, RATE / 2)


# --- Rules for check.py --------------------------------------------------------

def right_format(sound):
    clip, problems = sound.clip, []
    for label, found, want in (("samples a second", clip.rate, RATE),
                               ("channels", clip.channels, CHANNELS)):
        if found != want:
            problems.append(f"has {found} {label}, expected {want}")
    for label, found in (("file says it", clip.length), ("decoder", len(clip.every))):
        if found != LENGTH:
            verb = "has" if label.startswith("file") else "gives"
            problems.append(f"{label} {verb} {found} samples, expected {LENGTH}, which is "
                            f"{BARS} bars at {BPM} BPM")
    return problems


def small_file(sound):
    size = sound.clip.size
    return [] if size <= MAX_BYTES else [f"file is {size} bytes, the limit is {MAX_BYTES}"]


def right_loudness(sound):
    found = loudness(sound.clip.every)
    return ([] if abs(found - LOUDNESS) <= LOUDNESS_TOLERANCE_DB
            else [f"loudness is {found:.1f} LUFS, expected {LOUDNESS} within "
                  f"{LOUDNESS_TOLERANCE_DB} dB"])


def low_peaks(sound):
    found = true_peak_db(sound.clip.every)
    return ([] if found <= sounds.MAX_PEAK_DB
            else [f"peak is {found:.1f} dBFS, the limit is {sounds.MAX_PEAK_DB}"])


def no_click_at_seam(sound):
    return [f"clicks at the loop point: the jump in {label} is {seam / near:.1f} times the "
            f"largest one nearby, the limit is {MAX_JUMP}"
            for label, (seam, near, *_) in jumps(sound.clip.every).items()
            if seam > MAX_JUMP * max(near, 1e-4)]


def even_seam(sound):
    lines, problems = bar_lines(sound.clip.every), []
    for i, (label, extra) in enumerate((("level changes by", MAX_STEP_DB),
                                        ("spectrum changes by", MAX_STEP_DB),
                                        ("level has a hole of", MAX_HOLE_DB))):
        seam, limit = lines[0, i], lines[1:, i].max() + extra
        if seam > limit:
            problems.append(f"the loop point can be heard: the {label} {seam:.1f} dB there, "
                            f"the limit from the other bar lines is {limit:.1f}")
    return problems


def no_click_inside(sound):
    for label, (found, at), limit in zip(("clicks", "crackles"), clicks(sound.clip.every),
                                         (MAX_CLICK, MAX_CRACKLE)):
        if found > limit:
            return [f"{label} at {at:.2f} s: a corner {found:.0f} times as sharp as those nearby, "
                    f"the limit is {limit:.0f}"]
    return []


def no_gap_inside(sound):
    (deep, at), (quiet, quiet_at) = gaps(sound.clip.every)
    if quiet > MAX_QUIET_DB:
        return [f"has a gap at {quiet_at:.2f} s: {quiet:.0f} dB under the mean of the loop, "
                f"the limit is {MAX_QUIET_DB:.0f}"]
    return ([] if deep <= MAX_GAP_DB else
            [f"has a gap at {at:.2f} s: {deep:.0f} dB under the sound around it, "
             f"the limit is {MAX_GAP_DB:.0f}"])


def keeps_the_beat(sound):
    whole, part, strongest = on_grid(sound.clip.every)
    for label, found, limit in (("", whole, MIN_ON_GRID),
                                (" in 4 bars in a row", part, MIN_PART_ON_GRID)):
        if found < limit:
            return [f"is off the beat{label}: {found:.0%} of the attacks are on a quarter beat at "
                    f"{BPM} BPM, needs {limit:.0%}"]
    return ([] if strongest == 0 else
            [f"has its strongest attacks on beat {strongest + 1:g} of the bar, expected beat 1"])


def survives_mono(sound):
    whole, band, hz = mono_loss_db(sound.clip.every)
    if whole > MAX_MONO_LOSS_DB:
        return [f"loses {whole:.1f} dB on one speaker, the limit is {MAX_MONO_LOSS_DB}"]
    return ([] if band <= MAX_BAND_MONO_LOSS_DB else
            [f"loses {band:.1f} dB around {hz:.0f} Hz on one speaker, the limit is "
             f"{MAX_BAND_MONO_LOSS_DB}"])


def no_wrong_note(sound):
    for label, seconds, limit in (("", 0.6, MAX_WRONG_NOTE_DB), ("held ", 10, MAX_WRONG_HELD_DB)):
        level, note, at = wrong_note(sound.clip.every, seconds)
        if level > limit:
            return [f"has a {label}tone out of the scale at {at:.1f} s: "
                    f"{sounds.note_hz(note):.0f} Hz at {level:.1f} dB compared with the loop, "
                    f"the limit is {limit}"]
    return []


def develops(sound):
    found, bars = repeats(sound.clip.every)
    return ([] if found >= MIN_CHANGE_DB else
            [f"repeats itself after {bars} bars: they differ by {found:.1f} dB, "
             f"needs {MIN_CHANGE_DB}"])


def fits_chimes(sound):
    found = in_scale(sound.clip.every)
    return ([] if found >= MIN_IN_SCALE else
            [f"is out of the scale of the gem chimes: {found:.0%} fits, needs {MIN_IN_SCALE:.0%}"])


def heard_on_a_phone(sound):
    loss = phone_loss_db(sound.clip.every)
    return ([] if loss <= MAX_PHONE_LOSS_DB else
            [f"loses {loss:.1f} dB on a small speaker, the limit is {MAX_PHONE_LOSS_DB}"])


def leaves_room_for_glass(sound):
    found = bright_db(sound.clip.every)
    return ([] if found <= MAX_BRIGHT_DB else
            [f"covers the breaking glass: above 2 kHz it is {found:.1f} dB of the whole, "
             f"the limit is {MAX_BRIGHT_DB}"])


def different(sound):
    """Unlike every other loop in the same folder."""
    problems = []
    for path in sorted(sound.folder.glob("music_w*.ogg")):
        if path.stem == sound.name:
            continue
        try:
            other = sounds.read(path).every
        except sounds.SoundError as error:
            problems.append(f"cannot be compared with {path.stem}: {error}")
            continue
        if other.shape != sound.clip.every.shape:
            continue  # That file fails its own check.
        found = difference_db(sound.clip.every, other)
        if found < MIN_DIFFERENCE_DB:
            problems.append(f"is too much like {path.stem}: they differ by {found:.1f} dB, "
                            f"needs {MIN_DIFFERENCE_DB}")
    return problems


RULES = [small_file, right_loudness, low_peaks, no_click_at_seam, even_seam, no_click_inside,
         no_gap_inside, keeps_the_beat, survives_mono, develops, fits_chimes, no_wrong_note,
         heard_on_a_phone, leaves_room_for_glass, different]


def describe(clip):
    """One line with the main numbers."""
    loop = clip.every
    lines = bar_lines(loop)
    changes = ", ".join(f"{name} {value:.5f} (nearby up to {near:.5f}, usual {usual:.5f}, "
                        f"larger than {share:.0%} of all)"
                        for name, (value, near, usual, share) in jumps(loop).items())
    others = lines[1:].max(axis=0)
    change, bars = repeats(loop)
    (click, _), (crackle, _) = clicks(loop)
    (gap, _), (quiet, _) = gaps(loop)
    grid, grid_part, _ = on_grid(loop)
    mono, band, band_hz = mono_loss_db(loop)
    return (f"{clip.length} samples, {len(loop)} decoded, {clip.length / RATE:.3f} s, "
            f"{loudness(loop):.2f} LUFS, peak {sounds.peak_db(loop):.2f} dBFS, "
            f"between samples {true_peak_db(loop):.2f}, {clip.size} bytes, "
            f"{clip.size * 8 / clip.seconds / 1000:.1f} kbit/s; jump at the seam: {changes}; "
            f"seam and largest other bar line in dB: level {lines[0, 0]:.1f} / {others[0]:.1f}, "
            f"spectrum {lines[0, 1]:.1f} / {others[1]:.1f}, hole {lines[0, 2]:.1f} / "
            f"{others[2]:.1f}; most alike {bars} bars later: {change:.1f} dB apart; "
            f"{in_scale(loop):.1%} in the scale; loses {phone_loss_db(loop):.1f} dB on a small "
            f"speaker; above 2 kHz {bright_db(loop):.1f} dB; sharpest corner {click:.1f} times "
            f"those nearby, {crackle:.1f} times the usual one; deepest gap "
            f"{gap:.1f} dB, quietest place {quiet:.1f} dB under the mean; {grid:.0%} on "
            f"the grid, {grid_part:.0%} in the worst 4 bars; mono loses "
            f"{mono:.1f} dB, at most {band:.1f} around {band_hz:.0f} Hz; strongest tone out of the "
            f"scale {wrong_note(loop, 0.6)[0]:.1f} dB, held {wrong_note(loop, 10)[0]:.1f}")
