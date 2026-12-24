"""Shared sound steps: limits, measurements, and reading and writing Ogg Vorbis files.

make_sfx.py, make_music.py, check.py and preview_sound.py all use this. A sound is a numpy array
of samples from -1 to 1, one channel, at RATE. Music has a column for each channel: lib/music.py.
Only `read` and `write` need Blender, for its `aud`.
"""

import math
import re
import struct
from dataclasses import dataclass

import numpy as np

RATE = 48000
CHANNELS = 1
BITRATE = 160000
SERIAL = 1  # Blender gives each file a random stream number. A fixed one keeps files identical.

MAX_PEAK_DB = -1.0  # docs/audio.md
MAX_SECONDS = 1.5  # docs/assets.md
LOUDNESS_TOLERANCE_DB = 2.0  # docs/assets.md
SILENCE_DB = -99.0
PHONE_LOW_HZ = 300  # Small speakers are weak below about here.

# How loud each event is, in LUFS: the loudest 0.4 s, with silence around shorter sounds.
# Our choice. A crash is the loudest and a throw, heard up to 8 times a second, the quietest.
# A sound with an entry of its own differs from the rest of its event.
LOUDNESS = {"throw": -30.0, "break": -20.0, "gem": -18.0, "crash": -14.0,
            "crack": -22.0, "streak": -17.0, "power": -18.0, "low": -28.0,
            "menu": -28.0, "sfx_menu_03": -18.0}

# C major pentatonic from C5, which has the same notes as A minor pentatonic.
CHIME_NOTES = [72, 74, 76, 79, 81, 84, 86, 88]
SCALE = {note % 12 for note in CHIME_NOTES}
# A C major chord that climbs. From the 8th gem on, the chime that sounds with it is E6, in all.
STREAK_CHORDS = {1: (72, 76, 79), 2: (76, 79, 84), 3: (79, 84, 88)}


class SoundError(Exception):
    """A sound file that cannot be read. The message gives the reason."""


def event_and_number(name):
    """("break", 4) for sfx_break_04."""
    match = re.fullmatch(r"sfx_([a-z]+)_(\d\d)", name)
    return match[1], int(match[2])


def wanted_loudness(name):
    return LOUDNESS.get(name, LOUDNESS[event_and_number(name)[0]])


def note_hz(note):
    return 440 * 2 ** ((note - 69) / 12)


# --- Files ---------------------------------------------------------------------

def _crc_table():
    table = []
    for value in range(256):
        value <<= 24
        for _ in range(8):
            value = (value << 1) ^ (0x04C11DB7 if value & 0x80000000 else 0)
        table.append(value & 0xFFFFFFFF)
    return table


CRC = _crc_table()


def page_checksum(page):
    """The checksum of an Ogg page, whose own checksum field counts as zero."""
    value = 0
    for byte in page[:22] + bytes(4) + page[26:]:
        value = (value << 8 & 0xFFFFFFFF) ^ CRC[value >> 24 ^ byte]
    return value


def pages(data):
    """Splits an Ogg file into its pages, or raises SoundError."""
    result, at = [], 0
    while at < len(data):
        if data[at:at + 4] != b"OggS" or len(data) < at + 27:
            raise SoundError(f"not a readable Ogg file: no page at byte {at}")
        sizes = data[at + 27:at + 27 + data[at + 26]]
        end = at + 27 + data[at + 26] + sum(sizes)
        page = data[at:end]
        if len(sizes) != data[at + 26] or len(page) != end - at:
            raise SoundError("not a readable Ogg file: the last page is cut off")
        if page_checksum(page) != struct.unpack_from("<I", page, 22)[0]:
            raise SoundError(f"not a readable Ogg file: wrong checksum at byte {at}")
        result.append(page)
        at = end
    if not result:
        raise SoundError("not a readable Ogg file: it is empty")
    return result


def with_serial(data, serial=SERIAL):
    result = b""
    for page in pages(data):
        page = page[:14] + struct.pack("<I", serial) + page[18:]
        result += page[:22] + struct.pack("<I", page_checksum(page)) + page[26:]
    return result


@dataclass
class Clip:
    """A decoded sound file."""
    samples: np.ndarray  # The first channel.
    rate: int
    channels: int
    length: int  # Samples a player gets. aud leaves out up to the last 128.
    size: int  # Bytes in the file.
    every: np.ndarray  # All channels, a column for each.

    @property
    def seconds(self):
        return self.length / self.rate


def read(path):
    data = path.read_bytes()
    found = pages(data)
    body = found[0][27 + found[0][26]:]
    if body[:7] != b"\x01vorbis" or len(body) < 16:
        raise SoundError("is not Ogg Vorbis")
    channels, rate = struct.unpack_from("<BI", body, 11)
    length = struct.unpack_from("<q", found[-1], 6)[0]
    import aud  # Only exists inside Blender.
    try:
        samples = np.array(aud.Sound.file(str(path)).data(), dtype=np.float64)
    except aud.error as error:
        raise SoundError(f"cannot be decoded: {error}") from None
    samples = samples.reshape(len(samples), -1)
    if not len(samples) or length <= 0:
        raise SoundError("has no sound in it")
    return Clip(samples[:, 0], rate, channels, length, len(data), samples)


def write(path, samples, rate=RATE, channels=CHANNELS, bitrate=BITRATE):
    """Saves an Ogg Vorbis file. The same samples always give the same bytes.

    samples is one channel, copied to all, or has a column for each channel.
    """
    import aud
    block = np.asarray(samples, dtype=np.float32)
    if block.ndim == 1:
        block = np.repeat(block[:, None], channels, axis=1)
    aud.Sound.buffer(np.ascontiguousarray(block), rate).write(
        str(path), rate, channels, aud.FORMAT_FLOAT32, aud.CONTAINER_OGG, aud.CODEC_VORBIS,
        bitrate, 1024)
    path.write_bytes(with_serial(path.read_bytes()))


# --- Measurements --------------------------------------------------------------

def db(value):
    return 20 * math.log10(value) if value > 10 ** (SILENCE_DB / 20) else SILENCE_DB


def peak_db(samples):
    return db(float(np.max(np.abs(samples))))


def _biquad(frequencies, b, a):
    z = np.exp(-2j * np.pi * frequencies / RATE)
    return np.abs((b[0] + b[1] * z + b[2] * z * z) / (1 + a[0] * z + a[1] * z * z))


def k_weighting(frequencies):
    """The hearing filter of ITU-R BS.1770, with its published numbers for 48 kHz."""
    return (_biquad(frequencies, (1.53512485958697, -2.69169618940638, 1.19839281085285),
                    (-1.69065929318241, 0.73248077421585))
            * _biquad(frequencies, (1, -2, 1), (-1.99004745483398, 0.99007225036621)))


def filtered(samples, gain):
    """Applies gain(frequencies in Hz) without shifting the sound in time."""
    size = len(samples) + RATE // 5  # Room for the filter's tail, so the end does not wrap.
    spectrum = np.fft.rfft(samples, size)
    return np.fft.irfft(spectrum * gain(np.fft.rfftfreq(size, 1 / RATE)), size)[:len(samples)]


def loudness(samples):
    """The loudest 0.4 s in LUFS (EBU momentary loudness)."""
    window = RATE * 2 // 5
    energy = np.concatenate([[0], np.cumsum(filtered(samples, k_weighting) ** 2),
                             np.zeros(window)])
    energy[len(samples) + 1:] = energy[len(samples)]
    most = float(np.max(energy[window:] - energy[:-window]))
    return max(SILENCE_DB, -0.691 + 10 * math.log10(max(most / window, 1e-12)))


def band_db(samples, low, high):
    """The level between two frequencies, in dB compared with the whole sound."""
    power = np.abs(np.fft.rfft(samples)) ** 2
    frequencies = np.fft.rfftfreq(len(samples), 1 / RATE)
    share = power[(frequencies >= low) & (frequencies < high)].sum() / max(power.sum(), 1e-30)
    return 10 * math.log10(max(share, 1e-10))


def start_seconds(samples):
    """When the sound first reaches a tenth of its peak."""
    size = np.abs(samples)
    return int(np.argmax(size >= size.max() / 10)) / RATE


def pitch_hz(samples):
    """The strongest frequency after the first 30 ms, to about 1 cent for a clear note."""
    part = samples[RATE * 3 // 100:RATE // 2]
    size = 1 << 19
    power = np.log(np.abs(np.fft.rfft(part * np.hanning(len(part)), size)) + 1e-12)
    top = int(np.argmax(power[1:-1])) + 1
    a, b, c = power[top - 1:top + 2]
    return (top + 0.5 * (a - c) / (a - 2 * b + c)) * RATE / size


def flat_tops(samples):
    """How many separate times the sound comes within 2% of its peak. Clipping gives many."""
    near = np.abs(samples) >= 0.98 * np.max(np.abs(samples))
    return int(near[0]) + int(np.sum(near[1:] & ~near[:-1]))


def windows(samples, length, step):
    """Overlapping parts of a sound, a row for each. Silence fills up the last ones."""
    padded = np.append(samples, np.zeros(length))
    return np.lib.stride_tricks.sliding_window_view(padded, length)[::step]


def time_at_top(samples):
    """The largest share of any 5 ms that the sound spends within 3% of its top there.

    One pure tone spends 16 to 19%, a mix of tones far less, and a clipped sound more, because its
    tops are flat. Each 5 ms is measured by itself and with every fade from 0 to 1.2 dB a ms
    taken out, so it does not matter whether the sound faded after it was clipped. Parts more
    than 14 dB under the peak are left out.
    """
    length = RATE // 200
    parts = np.abs(windows(samples, length, length // 2))
    parts = parts[parts.max(axis=1) >= 0.2 * np.max(np.abs(samples))]
    most = 0.0
    for fall_db in np.arange(0, 1.2, 0.04):
        level = parts * 10 ** (fall_db * np.arange(length) * 1000 / RATE / 20)
        near = level >= 0.97 * level.max(axis=1, keepdims=True)
        most = max(most, float(near.mean(axis=1).max()))
    return most


def start_level_db(samples, seconds):
    """The loudest 5 ms that begin within `seconds`, compared with the loudest 5 ms of all."""
    energy = (windows(samples, RATE // 200, RATE // 2000) ** 2).sum(axis=1)
    return 10 * math.log10(max(energy[:round(seconds * 2000) + 1].max() / energy.max(), 1e-10))


def strongest_hz(part):
    """The strongest frequency above 100 Hz in a short part, to a few cents."""
    size = 1 << 17
    power = np.abs(np.fft.rfft(part * np.hanning(len(part)), size))
    low = 100 * size // RATE
    return (low + int(np.argmax(power[low:]))) * RATE / size


def first_and_last_hz(samples, seconds=0.06):
    """The strongest frequency at the start, and in the last part within 20 dB of the loudest."""
    parts = windows(samples, round(seconds * RATE), RATE // 200)
    energy = (parts ** 2).sum(axis=1)
    last = int(np.flatnonzero(energy >= energy.max() / 100)[-1])
    return strongest_hz(parts[0]), strongest_hz(parts[last])


def cents_off_scale(hz):
    """How far a frequency is from the nearest note of the scale."""
    note = 69 + 12 * math.log2(hz / 440)
    near = [n for n in range(math.floor(note) - 3, math.ceil(note) + 4) if n % 12 in SCALE]
    return 100 * min((note - n for n in near), key=abs)


PRINT_TIMES = (0, 0.02, 0.06, 0.12, 0.2, 0.35, 0.55, 0.8, 1.5)
PRINT_BANDS = [200 * 2 ** (i / 3) for i in range(20)]  # Thirds of an octave up to 16 kHz.
PRINT_FLOOR_DB = -50.0


def fingerprint(samples):
    """Levels in dB by time and pitch, compared with the loudest cell."""
    padded = np.concatenate([samples, np.zeros(max(0, int(1.5 * RATE) - len(samples)))])
    rows = []
    for start, end in zip(PRINT_TIMES, PRINT_TIMES[1:]):
        part = padded[int(start * RATE):int(end * RATE)]
        power = np.abs(np.fft.rfft(part, max(len(part), 4096))) ** 2 / len(part) ** 2
        power *= len(part) / max(len(part), 4096)
        frequencies = np.fft.rfftfreq(max(len(part), 4096), 1 / RATE)
        rows.append([power[(frequencies >= low) & (frequencies < high)].sum()
                     for low, high in zip(PRINT_BANDS, PRINT_BANDS[1:])])
    levels = 10 * np.log10(np.array(rows) + 1e-15)
    return np.maximum(levels - levels.max(), PRINT_FLOOR_DB)


def difference_db(first, second):
    """How different two sounds are: the typical gap between their fingerprints.

    Cells that are silent in both are left out.
    """
    a, b = fingerprint(first), fingerprint(second)
    heard = (a > PRINT_FLOOR_DB) | (b > PRINT_FLOOR_DB)
    return float(np.sqrt(np.mean((a - b)[heard] ** 2)))


def on_a_phone(samples):
    """A rough phone speaker: below 300 Hz the sound falls by 24 dB for each octave."""
    def speaker(frequencies):
        ratio = (frequencies / PHONE_LOW_HZ) ** 4
        return ratio / np.sqrt(1 + ratio ** 2)
    return filtered(samples, speaker)
