"""Draws the named sounds side by side in one picture, for the asset checker.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/preview_sound.py -- sfx_break_01 sfx_break_02

Output: build/previews/<first name>_sheet.png, or --out. Each column is one sound, in the order
given, with its number on top. Above is the waveform, from -1 to 1. Below is the spectrogram:
time from left to right with a line every 0.1 s, and pitch from 100 Hz to 20 kHz upwards on an even
musical scale. Darker is louder, over 70 dB. Every column covers 1.5 s and uses the same
colours, so sounds can be compared by eye. It also prints the measurements.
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
import sounds  # noqa: E402

SECONDS, WIDTH, WAVE, SPECTRUM = 1.5, 300, 100, 360
LEFT, TOP, GAP, BOTTOM = 40, 24, 14, 24
LOW_HZ, HIGH_HZ, RANGE_DB = 100, 20000, 70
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


def spectrogram(samples):
    """Levels in dB for each pixel: rows from high to low pitch, columns over time."""
    window = 2048
    padded = np.concatenate([np.zeros(window // 2), samples,
                             np.zeros(int(SECONDS * sounds.RATE) + window)])
    starts = (np.arange(WIDTH) / WIDTH * SECONDS * sounds.RATE).astype(int)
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


def draw(image, x, samples, number):
    write_text(image, number, x, 7)
    middle = TOP + WAVE // 2
    image[middle, x:x + WIDTH] = GRID
    edges = (np.arange(WIDTH + 1) / WIDTH * SECONDS * sounds.RATE).astype(int)
    for i, (start, end) in enumerate(zip(edges, edges[1:])):
        part = samples[start:end]
        if len(part):
            top, low = (round(middle - v * (WAVE // 2 - 1)) for v in (part.max(), part.min()))
            image[top:low + 1, x + i] = MIDDLE
    top = TOP + WAVE + GAP
    image[top:top + SPECTRUM, x:x + WIDTH] = shade(spectrogram(samples))
    for hz in (300, 1000, 3000, 10000):
        image[top + round(height(hz)), x:x + WIDTH:4] = INK
    for tenth in range(1, 15):
        column = x + round(tenth / 15 * WIDTH)
        image[top:top + SPECTRUM:(3 if tenth % 5 == 0 else 8), column] = INK
        if tenth % 5 == 0:
            write_text(image, f"{tenth / 10}s", column - 14, top + SPECTRUM + 7)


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
    args = parser.parse_args(tools.script_args())
    out = args.out or asset_config.REPO / "build" / "previews" / f"{args.names[0]}_sheet.png"
    image = np.empty((TOP + WAVE + GAP + SPECTRUM + BOTTOM,
                      LEFT + len(args.names) * (WIDTH + GAP), 3))
    image[:] = PAPER
    for hz, label in ((300, ".3k"), (1000, "1k"), (3000, "3k"), (10000, "10k")):
        write_text(image, label, 8, TOP + WAVE + GAP + round(height(hz)) - 5)
    for i, name in enumerate(args.names):
        try:
            clip = sounds.read(args.dir / f"{name}.ogg")
        except (OSError, sounds.SoundError) as error:
            sys.exit(f"ERROR: {name}: {error}")
        draw(image, LEFT + i * (WIDTH + GAP), clip.samples, name[-2:])
        bands = ", ".join(f"{label} {sounds.band_db(clip.samples, low, high):.1f}"
                          for label, low, high in BANDS)
        phone = sounds.loudness(sounds.on_a_phone(clip.samples))
        print(f"{name}: {clip.seconds:.3f} s, {sounds.loudness(clip.samples):.1f} LUFS "
              f"({phone:.1f} on a small speaker), peak {sounds.peak_db(clip.samples):.1f} dBFS, "
              f"starts at {sounds.start_seconds(clip.samples) * 1000:.2f} ms, "
              f"{clip.size} bytes, dB by band: {bands}")
    out.parent.mkdir(parents=True, exist_ok=True)
    save_png(out, image)
    print(f"Wrote {out}")


main()
