"""Tests for the music rules in lib/music.py, through check.py, and for the mixer's ring.

    blender --background --factory-startup --python-exit-code 1 \
        --python tools/assets/test_music.py

Each rule must pass a good loop and fail one that is broken on purpose. The good loop is made
here. The approved loops of worlds 1 and 2 must pass too, and fail with the same faults added.
Every loop is saved and decoded, as in a build.
"""

import sys
import tempfile
import unittest
from functools import cache
from pathlib import Path
from unittest import mock

import numpy as np

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parent / "lib")]
import asset_config  # noqa: E402
import check  # noqa: E402
import instruments  # noqa: E402
import music  # noqa: E402
import sounds  # noqa: E402

STYLE, MANIFEST = asset_config.load()
TIMES = np.arange(music.LENGTH) / music.RATE


def tone(hz, level=1.0):
    return level * np.sin(2 * np.pi * hz * TIMES)


def both(samples):
    return np.stack([samples, samples], axis=1)


def notes(seed, every, move=0, wrap=True, low=57, again=None, accent=1.6):
    """Plucked notes of the scale in a random order, `every` so many beats.

    The first beat of a bar is `accent` times as loud. With again=8 the tune starts again after
    8 notes.
    """
    dice = np.random.default_rng(seed)
    scale = [n for n in range(low, low + 20) if n % 12 in music.SCALE]
    ring = np.zeros((music.LENGTH + (0 if wrap else 4 * music.RATE), 2))
    beats = np.arange(0, music.BARS * music.BEATS, every)
    tune = [scale[i] + move for i in dice.integers(len(scale), size=len(beats))]
    for i, beat in enumerate(beats):
        note = tune[i % (again or len(tune))]
        sound = instruments.struck(dice, sounds.note_hz(note), [(1, 1, 5), (2, 0.3, 2.5)], 3.5)
        sound = sound * (accent if beat % music.BEATS == 0 else 1)
        instruments.add(ring, sound, round(beat * music.BEAT), dice.uniform(-0.5, 0.5))
    return ring[:music.LENGTH]


@cache
def good_loop():
    return notes(1, 1)


def scaled(loop, lufs=music.LOUDNESS):
    return loop * 10 ** ((lufs - music.loudness(loop)) / 20)


class LoopTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.folder = Path(temporary.name)

    def problems(self, loop=None, lufs=music.LOUDNESS, name="music_w01", rate=music.RATE,
                 channels=2, bitrate=160000,
                 joined=True):
        loop = scaled(good_loop() if loop is None else loop, lufs)
        path = self.folder / f"{name}.ogg"
        if joined:
            music.write(path, loop, bitrate)
        else:
            sounds.write(path, loop if channels == 2 else loop[:, 0], rate=rate,
                         channels=channels, bitrate=bitrate)
        return check.check_asset(name, self.folder, STYLE, MANIFEST)[0]

    def assertOnly(self, text, *args, **options):
        """Exactly this one problem, so no other rule hides a rule that has stopped working."""
        found = self.problems(*args, **options)
        self.assertEqual(len(found), 1, found)
        self.assertIn(text, found[0])


class MusicRules(LoopTest):
    def test_good_loop_passes(self):
        self.assertEqual(self.problems(), [])

    def test_every_loop_has_rules(self):
        names = {a["name"] for a in MANIFEST["assets"] if a["name"].startswith("music_")}
        self.assertEqual({n for n in check.RULES if n.startswith("music_")}, names)

    def assertClicksAtSeam(self, loop):
        """Without any fault but a click, which two rules may find."""
        found = self.problems(loop)
        self.assertTrue(any("clicks at the loop point" in p for p in found), found)
        self.assertTrue(all("clicks at " in p for p in found), found)

    def test_click(self):
        """A quiet held tone that is in the middle of its wave at the end."""
        self.assertClicksAtSeam(good_loop() + both(tone(220.004, 0.2)))

    def test_click_in_one_channel(self):
        held = both(tone(220.004, 0.2)) * [0, 1]
        self.assertClicksAtSeam(good_loop() + held)

    def test_held_tone_without_a_click(self):
        self.assertEqual(self.problems(good_loop() + both(tone(220, 0.2))), [])

    def test_cut_tails(self):
        """What rings past the end is thrown away instead of going on at the start."""
        found = self.problems(notes(1, 1, wrap=False))
        self.assertTrue(any("clicks at the loop point" in p for p in found), found)

    def test_faded_ends(self):
        shape = np.minimum(1, np.minimum(TIMES, TIMES[::-1]) / 0.2)[:, None]
        found = self.problems(good_loop() * shape)
        self.assertTrue(found)
        self.assertTrue(all("the loop point can be heard" in p or "has a gap at" in p
                            for p in found), found)
        self.assertTrue(any("hole" in p for p in found), found)

    def test_level_step(self):
        """It swells for a minute, then starts again quietly."""
        swell = 10 ** (-1.2 * (1 - TIMES / 60))[:, None]
        found = self.problems(good_loop() * swell)
        self.assertTrue(any("the loop point can be heard" in p for p in found), found)

    def test_wrong_length(self):
        for extra in (-music.BEAT, -64, 1, 64, music.BAR):
            with self.subTest(extra=extra):
                loop = np.resize(good_loop(), (music.LENGTH + extra, 2))
                found = self.problems(loop, joined=False)
                self.assertIn(f"file says it has {music.LENGTH + extra} samples, expected "
                              f"{music.LENGTH}", found[0])

    def test_format(self):
        self.assertIn("has 1 channels, expected 2", self.problems(channels=1, joined=False)[0])
        self.assertIn("has 44100 samples a second", self.problems(rate=44100, joined=False)[0])

    def test_loudness(self):
        for off, good in ((-1.4, False), (-0.7, True), (0.7, True), (1.4, False)):
            with self.subTest(off=off):
                if good:
                    self.assertEqual(self.problems(lufs=-16 + off), [])
                else:
                    self.assertOnly("LUFS, expected -16.0 within 1.0 dB", lufs=-16 + off)

    def test_peak(self):
        """Three loud cycles without a click, too short to change the loudness."""
        loop = scaled(good_loop()).copy()
        loop[100000:101440, 1] += 1.2 * np.hanning(1440) * np.sin(np.linspace(0, 6 * np.pi, 1440))
        self.assertOnly("dBFS, the limit is -1.0", loop)

    def test_file_size(self):
        with mock.patch.object(music, "MAX_BYTES", 100_000):
            self.assertOnly("the limit is 100000")

    def test_two_bars_repeated(self):
        """Once as an exact copy, and once with every note played anew."""
        for loop in (np.tile(notes(1, 1)[:2 * music.BAR], (12, 1)), notes(1, 1, again=8)):
            found = self.problems(loop)
            self.assertTrue(any("repeats itself after" in p for p in found), found)

    def test_wrong_key(self):
        found = self.problems(notes(1, 1, move=1))
        self.assertTrue(any("out of the scale of the gem chimes" in p for p in found), found)
        self.assertTrue(all("out of the scale" in p for p in found), found)

    def test_too_low_for_a_phone(self):
        found = self.problems(notes(1, 1, low=33))
        self.assertTrue(any("on a small speaker" in p for p in found), found)

    def test_covers_the_glass(self):
        self.assertOnly("covers the breaking glass", good_loop() + both(tone(3520, 0.3)))

    def test_same_music_twice(self):
        self.problems()
        self.assertOnly("is too much like music_w01", good_loop() * 0.8, name="music_w02")
        self.assertEqual(self.problems(notes(5, 1.5), name="music_w02"), [])


def with_click(loop, size=0.05, channels=(0, 1), at=1_234_567, count=1, every_ms=0):
    """One sample that sticks out, or several. `at` may be before the start, which is the end."""
    places = (at + np.arange(count) * music.RATE * every_ms // 1000) % music.LENGTH
    result = loop.copy()
    result[np.ix_(places, channels)] += size
    return result


def with_gap(loop, ms, soft_ms=0, channels=(0, 1), at=1_234_567):
    """Silence of so many ms, whose last soft_ms on both sides fade."""
    size, soft = music.RATE * ms // 1000, max(1, music.RATE * soft_ms // 1000)
    places = np.arange(size)
    shape = np.maximum(0, 1 - np.minimum(places + 1, size - places) / soft)
    result = loop.copy()
    result[at:at + size, list(channels)] *= shape[:, None]
    return result


def wandering(loop, bpm):
    """Slowly goes that much faster and slower, once in a loop, so its ends still meet."""
    turn = 2 * np.pi * TIMES / 60
    places = (np.arange(music.LENGTH) + bpm / music.BPM * music.LENGTH / (2 * np.pi)
              * np.sin(turn)) % music.LENGTH
    return np.stack([np.interp(places, np.arange(music.LENGTH), side) for side in loop.T], axis=1)


def moved(loop, ms, bars=None):
    """Comes later. With bars=(8, 12) only that part does, with soft joins."""
    late = np.roll(loop, music.RATE * ms // 1000, axis=0)
    if bars is None:
        return late
    first, last = (bar * music.BAR for bar in bars)
    places = np.arange(music.LENGTH)
    share = np.clip(np.minimum(places - first, last - places) / 2400, 0, 1)[:, None]
    return loop * (1 - share) + late * share


def turned_over(loop, low=0, high=music.RATE):
    """The right side pushes while the left one pulls, between two frequencies."""
    hz = np.fft.rfftfreq(len(loop), 1 / music.RATE)
    spectrum = np.fft.rfft(loop[:, 1]) * np.where((hz >= low) & (hz < high), -1, 1)
    return np.stack([loop[:, 0], np.fft.irfft(spectrum, len(loop))], axis=1)


def with_tone(loop, hz, level_db, seconds=None):
    """A tone at a level compared with the loop, held all the time or once for some seconds."""
    level = np.sqrt(2 * np.mean(loop ** 2)) * 10 ** (level_db / 20)
    # A whole number of waves, so it does not click where it joins.
    extra = tone(round(hz * 60) / 60, level)
    if seconds:
        size, at = round(seconds * music.RATE), 10 * music.BAR
        shape = np.zeros(music.LENGTH)
        shape[at:at + size] = np.minimum(1, 4 * np.hanning(size))
        extra = extra * shape
    return loop + both(extra)


F_SHARP = 369.99
FAULTS = {
    "a click": ("clicks at 25.72 s", with_click),
    "a click on the left": ("clicks at 25.72 s", lambda s: with_click(s, channels=[0])),
    "a gap with hard ends": (" at 25.7", lambda s: with_gap(s, 60)),
    "a gap of 15 ms": ("has a gap at 25.7", lambda s: with_gap(s, 15, 2)),
    "a gap with soft ends": ("has a gap at 25.7", lambda s: with_gap(s, 60, 5)),
    "a gap on the right": ("has a gap at 25.7", lambda s: with_gap(s, 60, 5, channels=[1])),
    "a long gap": ("dB under the mean of the loop", lambda s: with_gap(s, 500, 40)),
    "95 to 97 BPM": ("is off the beat", lambda s: wandering(s, 1)),
    "all of it 73 ms late": ("is off the beat", lambda s: moved(s, 73)),
    "four bars 73 ms late": ("is off the beat in 4 bars", lambda s: moved(s, 73, (8, 12))),
    "one beat late": ("strongest attacks on beat 2 ", lambda s: moved(s, 625)),
    "one side turned over": ("dB on one speaker", turned_over),
    "half an octave turned over": ("Hz on one speaker", lambda s: turned_over(s, 620, 900)),
    "a wrong note": ("has a tone out of the scale at 2",
                     lambda s: with_tone(s, F_SHARP, -10, 0.7)),
    "a quiet wrong tone held": ("tone out of the scale",
                                lambda s: with_tone(s, F_SHARP, -24)),
    "a low wrong tone held": ("has a held tone out of the scale",
                              lambda s: with_tone(s, 92.5, -24)),
    "a tone between two notes": ("has a held tone out of the scale",
                                 lambda s: with_tone(s, 453, -12, 30)),
}
CLICKS = {
    **{f"{ms} ms from the loop point": ("clicks at ", {"at": music.RATE * ms // 1000})
       for ms in (-15, -5, 5, 15)},
    "6 clicks, one every 7 ms": ("clicks at 25.7", {"count": 6, "every_ms": 7}),
    "a second of loud crackle": ("clicks at 2", {"size": 0.1, "count": 110, "every_ms": 9}),
    "a second of fast crackle": ("crackles at 2", {"count": 250, "every_ms": 4}),
}


class FaultsInside(LoopTest):
    """Faults anywhere in the loop, added to the approved ones."""

    NEW = [music.no_click_inside, music.no_gap_inside, music.keeps_the_beat, music.survives_mono,
           music.no_wrong_note]

    @staticmethod
    def approved(name):
        return sounds.read(asset_config.REPO / "assets" / "audio" / f"{name}.ogg").every

    def test_every_fault_is_refused(self):
        """For that reason alone, so all the older rules miss it: that is why the rule exists."""
        loop = self.approved("music_w01")
        # The one rule left out takes a third of the time, and none of these faults is about it.
        rules = [rule for rule in music.RULES if rule is not music.heard_on_a_phone]
        with mock.patch.dict(check.RULES, {"music_w01": rules}):
            for fault, (text, change) in FAULTS.items():
                with self.subTest(fault=fault):
                    found = self.problems(change(loop), bitrate=128000)
                    self.assertTrue(found and all(text in p for p in found), found)

    def test_every_fault_is_refused_in_other_music(self):
        loop = self.approved("music_w02")
        with mock.patch.dict(check.RULES, {"music_w02": self.NEW}):
            for fault, (text, change) in FAULTS.items():
                with self.subTest(fault=fault):
                    found = self.problems(change(loop), name="music_w02")
                    self.assertTrue(any(text in p for p in found), found)

    def test_clicks_everywhere(self):
        """Close to the loop point, and so close together that each one hides the next."""
        for name in ("music_w01", "music_w02", "music_w06"):
            loop = self.approved(name)
            with mock.patch.dict(check.RULES, {name: [music.no_click_inside]}):
                for fault, (text, options) in CLICKS.items():
                    with self.subTest(name=name, fault=fault):
                        self.assertOnly(text, with_click(loop, **options), name=name)

    def test_gap_beside_the_loop_point(self):
        loop = self.approved("music_w01")
        with mock.patch.dict(check.RULES, {"music_w01": [music.no_gap_inside]}):
            for at in (-9600, 4800):
                with self.subTest(at=at):
                    self.assertOnly("has a gap at", with_gap(loop, 60, 5, [1], at % music.LENGTH))

    def test_turned_loops_pass(self):
        """With the loop point in the middle, and not on a whole ms: no rule may depend on that."""
        for name in (f"music_w{world:02}" for world in range(1, 8)):
            clip = sounds.read(asset_config.REPO / "assets" / "audio" / f"{name}.ogg")
            clip.every = np.roll(clip.every, music.LENGTH // 2 + 1019, axis=0)
            sound = mock.Mock(clip=clip)
            for rule in (music.no_click_at_seam, music.no_click_inside, music.no_gap_inside,
                         music.no_wrong_note, music.survives_mono):
                with self.subTest(name=name, rule=rule.__name__):
                    self.assertEqual(rule(sound), [])

    def test_wrong_tempo(self):
        """100 BPM. That is exactly 25 bars in 60 s, so the loop still joins."""
        self.assertOnly("is off the beat", notes(1, music.BPM / 100, accent=1))

    def test_approved_loops_pass(self):
        folder = asset_config.REPO / "assets" / "audio"
        for name in ("music_w01", "music_w02"):  # The others are checked when they are built.
            with self.subTest(name=name):
                self.assertEqual(check.check_asset(name, folder, STYLE, MANIFEST)[0], [])

    def test_a_scale_note_may_have_partials(self):
        """The third partial of E is a B, which is not in the scale but in every string."""
        hz = sounds.note_hz(64)
        loop = with_tone(with_tone(good_loop(), hz, -12), 3 * hz, -18)
        self.assertEqual(self.problems(loop), [])

    def test_a_calm_part_needs_no_beat(self):
        """Four bars with one held chord between bars that keep the beat."""
        loop = scaled(good_loop()).copy()
        first, last = 8 * music.BAR, 12 * music.BAR
        places = np.arange(music.LENGTH)
        share = np.clip(np.minimum(places - first, last - places) / 24000, 0, 1)
        held = sum(tone(round(sounds.note_hz(n) * 60) / 60, 0.06) for n in (57, 60, 64, 69))
        loop = loop * (1 - share)[:, None] + both(held * share)
        self.assertEqual(self.problems(loop), [])


class Closed(unittest.TestCase):
    """The file joins itself: what a player hears when it starts again has no step."""

    def test_the_ends_are_the_same_block(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "a.ogg"
            loop = scaled(notes(1, 1, accent=1) + both(tone(220, 0.2)))
            music.write(path, loop, 128000)
            blocks = music.packets(path.read_bytes())[3:]
            self.assertEqual(blocks[0], blocks[-1])
            clip = sounds.read(path)
            self.assertEqual((clip.length, len(clip.every)), (music.LENGTH, music.LENGTH))
            # Near the loop point it is as close to the music as anywhere else.
            error = clip.every - loop
            self.assertLess(np.std(music.around_seam(error, 0.005)), 1.5 * np.std(error))
            worst = max(seam / near for seam, near, *_ in music.jumps(clip.every).values())
            self.assertLess(worst, 1.05)

    def test_a_loop_without_any_attack(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "a.ogg"
            music.write(path, both(tone(220, 0.1)), 128000)
            clip = sounds.read(path)
            self.assertEqual(len(clip.every), music.LENGTH)
            self.assertLess(max(seam / near for seam, near, *_
                                in music.jumps(clip.every).values()), 1.05)

    def test_more_in_front(self):
        """The loop can also be cut from the middle of a longer file."""
        with tempfile.TemporaryDirectory() as folder:
            path, before = Path(folder) / "a.ogg", 3 * 4096
            loop = scaled(good_loop())
            long = np.concatenate([loop[-before:], loop, loop[:music.EXTRA]])
            knock = np.resize([0.7, 0.7, -0.7, -0.7], 64)[:, None]
            for at in (before - 208, before + music.LENGTH + 144):
                long[at:at + 64] = knock
            sounds.write(path, long, channels=2, bitrate=128000)
            path.write_bytes(music.closed(path.read_bytes(), before, music.LENGTH))
            clip = sounds.read(path)
            self.assertLess(np.std(clip.every - loop), 0.1 * np.std(loop))
            self.assertLess(max(seam / near for seam, near, *_
                                in music.jumps(clip.every).values()), 1.05)

    def test_no_block_on_the_loop_point(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "a.ogg"
            sounds.write(path, both(tone(220, 0.1)), channels=2)
            with self.assertRaisesRegex(sounds.SoundError, "no short Vorbis blocks"):
                music.closed(path.read_bytes(), 0, music.RATE + 1)

    def test_saved_as_usual_the_seam_has_a_step(self):
        """Why closed() is needed: the same loop in an ordinary Vorbis file."""
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "a.ogg"
            loop = scaled(good_loop() + both(tone(220, 0.2)))
            found = []
            for write in (sounds.write, music.write):
                write(path, loop, **({"channels": 2} if write is sounds.write else {}),
                      bitrate=128000)
                error = sounds.read(path).every - loop
                found.append(np.abs(error[0] - error[-1]).max())
            self.assertLess(found[1], found[0] / 3)


class Measurements(unittest.TestCase):
    """Signals and answers from EBU Tech 3341, table 1, which allows 0.1 LU."""

    @staticmethod
    def steps(*parts):
        """A 1 kHz sine in both channels. parts: (peak in dBFS, seconds)."""
        level = np.concatenate([np.full(round(s * music.RATE), 10 ** (db / 20))
                                for db, s in parts])
        return both(level * np.sin(2 * np.pi * 1000 * np.arange(len(level)) / music.RATE))

    def test_known_loudness(self):
        for parts, want in (
                (((-23, 20),), -23), (((-33, 20),), -33),
                (((-36, 10), (-23, 60), (-36, 10)), -23),
                (((-72, 10), (-36, 10), (-23, 60), (-36, 10), (-72, 10)), -23),
                (((-26, 20), (-20, 20.1), (-26, 20)), -23)):
            with self.subTest(parts=parts):
                self.assertAlmostEqual(music.loudness(self.steps(*parts)), want, delta=0.1)

    def test_one_channel(self):
        """BS.1770: a full 997 Hz sine in one channel is -3.01 LUFS."""
        one = np.sin(2 * np.pi * 997 * TIMES[:10 * music.RATE])
        self.assertAlmostEqual(music.loudness(np.stack([one, 0 * one], axis=1)), -3.01, delta=0.05)

    def test_weighting(self):
        """The two filters of BS.1770 at 48 kHz, from its published coefficients.

        0.691 dB at 1 kHz is why the formula subtracts 0.691. The ends are +4 dB and silence.
        """
        for hz, want in ((997, 0.691), (10000, 4.0), (20000, 4.0)):
            self.assertAlmostEqual(sounds.db(float(sounds.k_weighting(np.array([hz]))[0])), want,
                                   delta=0.05)
        self.assertLess(sounds.db(float(sounds.k_weighting(np.array([20.0]))[0])), -12)

    def test_silence(self):
        self.assertEqual(music.loudness(np.zeros((music.RATE, 2))), sounds.SILENCE_DB)

    def test_peak_between_samples(self):
        """A sine with four samples a cycle, all of them 3 dB under its top."""
        sine = np.sin(np.pi / 2 * np.arange(music.RATE) + np.pi / 4)
        self.assertAlmostEqual(sounds.peak_db(sine), -3.01, delta=0.01)
        self.assertAlmostEqual(music.true_peak_db(both(sine)), 0, delta=0.01)


class Ring(unittest.TestCase):
    def test_a_late_note_goes_on_at_the_start(self):
        ring = np.zeros((1000, 2))
        instruments.add(ring, np.arange(1, 101.0), 950)
        self.assertTrue(np.allclose(ring[950:, 0], np.arange(1, 51)))
        self.assertTrue(np.allclose(ring[:50, 0], np.arange(51, 101)))
        self.assertEqual(ring[50:950].any(), False)

    def test_moving_the_start_changes_nothing(self):
        """Echo, filter and limiter have no idea where the loop begins."""
        dice = np.random.default_rng(1)
        ring, move = dice.normal(size=(9600, 2)) * 0.2, 1234
        echo = dice.normal(size=(500, 2)) * 0.05
        for change in (lambda r: instruments.with_room(r, echo),
                       lambda r: instruments.limited(r, 0.3),
                       lambda r: instruments.round_the_ring(r, lambda hz: 1 / (1 + hz / 500))):
            self.assertTrue(np.allclose(change(np.roll(ring, move, axis=0)),
                                        np.roll(change(ring), move, axis=0)))

    def test_limiter(self):
        ring = np.random.default_rng(1).normal(size=(9600, 2)) * 0.3
        self.assertLessEqual(np.abs(instruments.limited(ring, 0.5)).max(), 0.5 + 1e-9)


if __name__ == "__main__":
    result = unittest.TextTestRunner(verbosity=1).run(
        unittest.defaultTestLoader.loadTestsFromModule(sys.modules[__name__]))
    sys.exit(not result.wasSuccessful())
