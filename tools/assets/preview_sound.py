"""Draws the named sounds side by side in one picture, for the asset checker.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_sound.py -- sfx_break_01 sfx_break_02

Output: build/previews/<first name>_sheet.png, or --out. Each column is one sound, in the order
given, with its number on top. Above is the waveform, from -1 to 1. Below is the spectrogram:
time from left to right with a line every 0.1 s, and pitch from 100 Hz to 20 kHz upwards on an even
musical scale. Darker is louder, over 70 dB. Every column covers 1.5 s and uses the same
colours, so sounds can be compared by eye. It also prints the measurements.

    ... -- sfx_low_01 --over assets/audio/music_w01.ogg assets/audio/music_w02.ogg

--over also prints how far each sound stands out from this music on a small speaker, with the
music 12 dB lower, as the game plays it. For every moment of the loop it takes the pitch range
of a third of an octave where the sound stands out most, among those within 12 dB of its loudest.
At 0 dB it is as loud there as the music.

Music loops, such as music_w01, are drawn below each other instead, each 60 s wide with a line
every 4 bars and numbers in seconds. On the right is the loop point in the middle of its own
picture, the end on the left of it and the start on the right: above 5 ms on each side, below 1 s.
"""

import argparse
import struct
import sys
import zlib
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
import asset_config  # noqa: E402
import blender_tools as tools  # noqa: E402
import music  # noqa: E402
import sounds  # noqa: E402

SECONDS, WIDTH, WAVE, SPECTRUM = 1.5, 300, 100, 360
LEFT, TOP, GAP, BOTTOM = 40, 24, 14, 24
LOW_HZ, HIGH_HZ, RANGE_DB = 100, 20000, 70
MUSIC_WIDTH, SEAM_WIDTH = 1440, 360
SEAM_WAVE_S, SEAM_S = 0.005, 1  # On each side of the loop point.
MUSIC_GAIN_DB = -12  # How much lower than its file the game plays music.
BANDS = (("under 300 Hz", 0, 300), ("to 1 kHz", 300, 1000), ("to 2 kHz", 1000, 2000),
         ("above", 2000, 24000))
PAPER, GRID, INK = (252, 252, 251), (222, 222, 218), (60, 60, 58)
LIGHT, MIDDLE, DARK = (np.array(c) for c in (PAPER, (57, 135, 229), (13, 54, 107)))  # One hue.
FONT = {"0": "111101101101111", "1": "010110010010111", "2": "111001111100111",
        "3": "111001111001111", "4": "101101111001001", "5": "111100111001111",
        "6": "111100111101111", "7": "111001010010010", "8": "111101111101111",
        "9": "111101111001111", "k": "100101110101101", ".": "000000000000010",
        "s": "011100010001110"}


def write_text(image, text, x, y, size=2):
    """Draws digits, `k`, `s` and points with the top left corner at x, y."""
    for char in text:
        for i, bit in enumerate(FONT[char]):
            if bit == "1":
                top, left = y + i // 3 * size, x + i % 3 * size
                image[top:top + size, left:left + size] = INK
        x += 4 * size


def height(hz):
    """The row of the spectrogram for a frequency."""
    return (SPECTRUM - 1) * (1 - np.log(hz / LOW_HZ) / np.log(HIGH_HZ / LOW_HZ))


def spectrogram(samples, seconds=SECONDS, width=WIDTH):
    """Levels in dB for each pixel: rows from high to low pitch, columns over time."""
    window = 2048
    padded = np.concatenate([np.zeros(window // 2), samples,
                             np.zeros(int(seconds * sounds.RATE) + window)])
    starts = (np.arange(width) / width * seconds * sounds.RATE).astype(int)
    frames = np.stack([padded[s:s + window] for s in starts]) * np.hanning(window)
    levels = 20 * np.log10(np.abs(np.fft.rfft(frames, axis=1)) / (window / 4) + 1e-9)
    rows = LOW_HZ * (HIGH_HZ / LOW_HZ) ** (1 - np.arange(SPECTRUM) / (SPECTRUM - 1))
    bins = rows * window / sounds.RATE
    low = bins.astype(int)
    share = bins - low
    return (levels[:, low] * (1 - share) + levels[:, low + 1] * share).T


def shade(levels):
    """0 dB and louder is darkest."""
    amount = np.clip(1 + levels / RANGE_DB, 0, 1)[..., None]
    return np.where(amount < 0.5, LIGHT + (MIDDLE - LIGHT) * amount * 2,
                    MIDDLE + (DARK - MIDDLE) * (amount * 2 - 1))


def waveform(image, x, middle, samples, seconds, width, scale=1.0):
    image[middle, x:x + width] = GRID
    edges = (np.arange(width + 1) / width * seconds * sounds.RATE).astype(int)
    for i, (start, end) in enumerate(zip(edges, edges[1:])):
        part = samples[start:max(end, start + 1)]
        if len(part):
            top, low = (round(middle - v * scale * (WAVE // 2 - 1))
                        for v in (part.max(), part.min()))
            image[top:low + 1, x + i] = MIDDLE


def pitch_picture(image, x, top, samples, seconds, width):
    image[top:top + SPECTRUM, x:x + width] = shade(spectrogram(samples, seconds, width))
    for hz in (300, 1000, 3000, 10000):
        image[top + round(height(hz)), x:x + width:4] = INK


def draw(image, x, samples, number):
    write_text(image, number, x, 7)
    waveform(image, x, TOP + WAVE // 2, samples, SECONDS, WIDTH)
    top = TOP + WAVE + GAP
    pitch_picture(image, x, top, samples, SECONDS, WIDTH)
    for tenth in range(1, 15):
        column = x + round(tenth / 15 * WIDTH)
        image[top:top + SPECTRUM:(3 if tenth % 5 == 0 else 8), column] = INK
        if tenth % 5 == 0:
            write_text(image, f"{tenth / 10}s", column - 14, top + SPECTRUM + 7)


def draw_music(image, y, loop, number):
    """One loop and its loop point, with the top at row y."""
    mono, seam_x = loop.mean(axis=1), LEFT + MUSIC_WIDTH + GAP
    write_text(image, number, LEFT, y + 7)
    waveform(image, LEFT, y + TOP + WAVE // 2, mono, 60, MUSIC_WIDTH)
    near = music.around_seam(mono, SEAM_WAVE_S)
    waveform(image, seam_x, y + TOP + WAVE // 2, near, 2 * SEAM_WAVE_S, SEAM_WIDTH,
             0.9 / max(np.abs(near).max(), 1e-6))
    top = y + TOP + WAVE + GAP
    pitch_picture(image, LEFT, top, mono, 60, MUSIC_WIDTH)
    pitch_picture(image, seam_x, top, music.around_seam(mono, SEAM_S), 2 * SEAM_S, SEAM_WIDTH)
    image[y + TOP:top + SPECTRUM:6, seam_x + SEAM_WIDTH // 2] = INK
    for phrase in range(1, music.BARS // 4):
        column = LEFT + phrase * 4 * MUSIC_WIDTH // music.BARS
        image[y + TOP:top + SPECTRUM:6, column] = INK
        write_text(image, f"{phrase * 10}s", column - 14, top + SPECTRUM + 7)


def music_sheet(names, folder):
    size = TOP + WAVE + GAP + SPECTRUM + BOTTOM
    image = np.empty((len(names) * size, LEFT + MUSIC_WIDTH + 2 * GAP + SEAM_WIDTH, 3))
    image[:] = PAPER
    for i, name in enumerate(names):
        clip = read(folder, name)
        for hz, label in ((300, ".3k"), (1000, "1k"), (3000, "3k"), (10000, "10k")):
            write_text(image, label, 8, i * size + TOP + WAVE + GAP + round(height(hz)) - 5)
        draw_music(image, i * size, clip.every, name[-2:])
        print(f"{name}: {music.describe(clip)}")
        phone = np.stack([sounds.on_a_phone(channel) for channel in clip.every.T], axis=1)
        for label, loop in (("", clip.every), (" on a small speaker", phone)):
            parts = np.split(loop[:len(loop) // 6 * 6], 6)
            print(f"  LUFS of each 4 bars{label}: "
                  + ", ".join(f"{music.loudness(part):.1f}" for part in parts))
    return image


def band_levels(samples):
    """Levels in dB of the pitch ranges of sounds.PRINT_BANDS, a row for every 50 ms."""
    parts = sounds.windows(samples, sounds.RATE // 10, sounds.RATE // 20)
    power = np.abs(np.fft.rfft(parts * np.hanning(parts.shape[1]), axis=1)) ** 2
    frequencies = np.fft.rfftfreq(parts.shape[1], 1 / sounds.RATE)
    bands = [power[:, (frequencies >= low) & (frequencies < high)].sum(axis=1)
             for low, high in zip(sounds.PRINT_BANDS, sounds.PRINT_BANDS[1:])]
    return 10 * np.log10(np.stack(bands, axis=1) + 1e-9)


def standing_out(samples, loop):
    """How far a sound rises over the music, in dB, for each moment at which it could start."""
    own = band_levels(sounds.on_a_phone(samples)).max(axis=0)
    own[own < own.max() - 12] = -np.inf
    played = loop.mean(axis=1) * 10 ** (MUSIC_GAIN_DB / 20)
    return (own - band_levels(sounds.on_a_phone(played))).max(axis=1)


def read(folder, name):
    try:
        return sounds.read(folder / f"{name}.ogg")
    except (OSError, sounds.SoundError) as error:
        sys.exit(f"ERROR: {name}: {error}")


def save_png(path, image):
    rows = b"".join(b"\0" + row.tobytes() for row in image.astype(np.uint8))

    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data)))
    header = struct.pack(">IIBBBBB", image.shape[1], image.shape[0], 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def main():
    parser = argparse.ArgumentParser(prog="preview_sound.py")
    parser.add_argument("names", nargs="+", metavar="name", help="sound names from manifest.json")
    parser.add_argument("--dir", type=tools.folder, default=asset_config.REPO / "build" / "assets")
    parser.add_argument("--out", type=tools.folder)
    parser.add_argument("--over", type=tools.folder, nargs="+", default=[], metavar="FILE",
                        help="music files, to print how far each sound stands out from them")
    args = parser.parse_args(tools.script_args())
    out = args.out or asset_config.REPO / "build" / "previews" / f"{args.names[0]}_sheet.png"
    loops = [name for name in args.names if name.startswith("music_")]
    if loops and loops != args.names:
        sys.exit("ERROR: draw music and sound effects in separate pictures")
    save(out, music_sheet(loops, args.dir) if loops else effects_sheet(args.names, args.dir))
    for path in [] if loops else args.over:
        loop = read(path.parent, path.stem).every
        for name in args.names:
            over = standing_out(read(args.dir, name).samples, loop)
            print(f"{name} over {path.stem}: {np.median(over):.0f} dB, "
                  f"{np.percentile(over, 5):.0f} dB or more in 95% of the loop, "
                  f"{over.min():.0f} dB at the least")


def effects_sheet(names, folder):
    image = np.empty((TOP + WAVE + GAP + SPECTRUM + BOTTOM,
                      LEFT + len(names) * (WIDTH + GAP), 3))
    image[:] = PAPER
    for hz, label in ((300, ".3k"), (1000, "1k"), (3000, "3k"), (10000, "10k")):
        write_text(image, label, 8, TOP + WAVE + GAP + round(height(hz)) - 5)
    for i, name in enumerate(names):
        clip = read(folder, name)
        draw(image, LEFT + i * (WIDTH + GAP), clip.samples, name[-2:])
        bands = ", ".join(f"{label} {sounds.band_db(clip.samples, low, high):.1f}"
                          for label, low, high in BANDS)
        phone = sounds.loudness(sounds.on_a_phone(clip.samples))
        print(f"{name}: {clip.seconds:.3f} s, {sounds.loudness(clip.samples):.1f} LUFS "
              f"({phone:.1f} on a small speaker), peak {sounds.peak_db(clip.samples):.1f} dBFS, "
              f"starts at {sounds.start_seconds(clip.samples) * 1000:.2f} ms, "
              f"{clip.size} bytes, dB by band: {bands}")
    return image


def save(out, image):
    out.parent.mkdir(parents=True, exist_ok=True)
    save_png(out, image)
    print(f"Wrote {out}")


main()
