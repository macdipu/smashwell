package com.chowdhuryelab.smashwell

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sin
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

private const val FRAMES = LoopFormat.FRAMES
private const val BEAT = LoopFormat.BEAT
private const val GAP = 4 * BEAT - LoopMixer.GAP

class MusicRulesTest {
    /** A tone that fits into the loop [rounds] times, the right ear quieter than the left. */
    private fun tone(rounds: Int) = wholeLoop {
        val full = if (it % 2 == 0) 16_000 else 4_000
        (full * sin(2 * PI * rounds * (it / 2) / FRAMES)).roundToInt().toShort()
    }

    /** 200 and 300 Hz. */
    private val low = tone(12_000)
    private val high = tone(18_000)

    private fun LoopMixer.take(frames: Int) = FloatArray(frames * 2).also(::read)

    private fun FloatArray.whole() = map { (it * 32_768).roundToInt() }

    /** The largest change from one frame to the next. */
    private fun largestStep(samples: FloatArray) =
        (2 until samples.size).maxOf { abs(samples[it] - samples[it - 2]) }

    /** Past its soft start, at [frame]. */
    private fun mixerAt(frame: Int, loop: Loop = low) = LoopMixer(loop).apply {
        start(Math.floorMod(frame - LoopMixer.START_FRAMES, FRAMES))
        take(LoopMixer.START_FRAMES)
        assertEquals(frame, position)
    }

    private val steepest = 2 * PI * 300 / 48_000 * 16_000 / 32_768

    @Test
    fun theLoopJoinsItselfSampleForSample() {
        val part = mixerAt(FRAMES - 1_000).take(2_000).whole()
        val wanted = (0 until 4_000).map { low[(it + (FRAMES - 1_000) * 2) % (FRAMES * 2)].toInt() }
        assertEquals(wanted, part)
    }

    @Test
    fun itStartsSoftly() {
        val part = LoopMixer(low).apply { start(60) }.take(4_000)
        assertEquals(0f, part[0])
        assertTrue(largestStep(part) < steepest)
    }

    @Test
    fun anotherLoopFadesInAtTheSamePlaceWithoutAClick() {
        val mixer = mixerAt(2 * BEAT)
        mixer.change(high, 10_000)
        val part = mixer.take(10_000)
        assertTrue(largestStep(part) < steepest * 1.5)
        val at = mixer.position
        assertEquals(2 * BEAT + 10_000, at)
        assertEquals((0 until 200).map { high[at * 2 + it].toInt() }, mixer.take(100).whole())
    }

    @Test
    fun aChangeDuringAChangeWaits() {
        val mixer = mixerAt(2 * BEAT)
        mixer.change(high, 10_000)
        val one = mixer.take(3_000)
        mixer.change(low, 5_000)
        val two = mixer.take(20_000)
        assertTrue(largestStep(one + two) < steepest * 1.5)
        val at = mixer.position
        assertEquals((0 until 200).map { low[at * 2 + it].toInt() }, mixer.take(100).whole())
        // To the one that plays already.
        mixer.change(low, 5_000)
        val then = mixer.position
        assertEquals((0 until 200).map { low[then * 2 + it].toInt() }, mixer.take(100).whole())
    }

    @Test
    fun aJumpWaitsForTheGapBeforeABeatAndDoesNotClick() {
        for (by in listOf(1_260, -1_260)) {
            val mixer = mixerAt(GAP - 500)
            assertEquals(500, mixer.framesToGap)
            assertEquals(by, mixer.keepTime(GAP + by))
            val before = mixer.take(500)
            assertEquals((0 until 1_000).map { low[(GAP - 500) * 2 + it].toInt() }, before.whole())
            assertEquals(GAP, mixer.position)
            // Together, because a click would be between the two.
            assertTrue(largestStep(before + mixer.take(2_000)) < steepest * 2)
            assertEquals(GAP + by + 2_000, mixer.position)
        }
    }

    @Test
    fun aSmallDriftIsLeftAlone() {
        for (by in listOf(1_200, -1_200, 1_201, -1_201)) {
            val jumps = abs(by) > 1_200
            val mixer = mixerAt(GAP - 500)
            assertEquals(by, mixer.keepTime(GAP + by))
            assertEquals(jumps, mixer.isJumping)
            mixer.take(500 + 1_000)
            assertEquals(GAP + 1_000 + if (jumps) by else 0, mixer.position)
        }
    }

    @Test
    fun aShortJumpNeitherRepeatsNorLeavesOutANote() {
        // Notes begin on quarter beats, and are over their loudest after 26 ms (docs/audio.md).
        val quarter = BEAT / 4
        val heard = LoopFormat.RATE * 26 / 1_000
        val most = LoopFormat.RATE / 20
        for (by in listOf(most, -most)) {
            val from = minOf(GAP, GAP + by)
            val to = maxOf(GAP, GAP + by) + LoopMixer.JUMP_FRAMES
            assertEquals("the same quarter beat", from / quarter, to / quarter)
            assertTrue(from % quarter > heard)
        }
    }

    @Test
    fun driftIsCountedTheShortWayRound() {
        val mixer = mixerAt(FRAMES - LoopMixer.GAP - 100)
        assertEquals(100, mixer.framesToGap)
        assertEquals(LoopMixer.GAP, mixer.drift(0))
        assertEquals(-50, mixer.drift(FRAMES - LoopMixer.GAP - 50))
    }

    @Test
    fun theClockIsTheOneOfTheRun() {
        val clock = RunClock(step = 90, atNanos = 5_000_000_000)
        assertEquals(72_000, clock.frameAt(5_000_000_000))
        assertEquals(72_000 + 480, clock.frameAt(5_010_000_000))
        assertEquals(72_000 - 480, clock.frameAt(4_990_000_000))
        // Exactly one minute later it is there again.
        clock.set(step = 90 + 3_600, atNanos = 65_000_000_000)
        assertEquals(72_000, clock.frameAt(65_000_000_000))
        clock.set(step = 0, atNanos = 5_000_000_000)
        assertEquals(FRAMES - 480, clock.frameAt(4_990_000_000))
    }

    private fun heardStart(answers: List<Long>) = HeardStart().apply { answers.forEach(::add) }

    @Test
    fun whenTheMusicIsHeardIsTheMiddleOfTheLastAnswers() {
        assertFalse(heardStart(List(HeardStart.LEAST - 1) { 7 }).isKnown)
        assertEquals(7, heardStart(List(HeardStart.LEAST) { 7 }).nanos)
        // Half a second of wrong ones, all the same, in one second or more of good ones.
        val good = List(HeardStart.MOST) { 100L }
        assertEquals(100, heardStart(good + List(25) { -900L } + good.take(5)).nanos)
        // They never agree.
        val uneven = heardStart(List(500) { if (it % 2 == 0) 100L else 106L })
        assertTrue(uneven.nanos in 100..106)
        assertEquals(6, uneven.spread)
    }

    @Test
    fun anOutputThatIsHeardLaterFromNowOnIsBelievedAfterHalfTheAnswers() {
        val good = List(1_000) { 100L }
        assertEquals(100, heardStart(good + List(HeardStart.MOST / 2) { 260L }).nanos)
        assertEquals(260, heardStart(good + List(HeardStart.MOST / 2 + 1) { 260L }).nanos)
    }

    private fun decibels(level: MusicLevel, now: Long) = 20 * kotlin.math.log10(level.at(now))

    @Test
    fun aCrashIsADipOfTheLevel() {
        val level = MusicLevel(-12.0)
        assertEquals(-12f, decibels(level, 0), 0.01f)
        level.dip(-6.0, now = 1_000, time = 500)
        assertEquals(-12f, decibels(level, 1_000), 0.01f)
        for (now in listOf(1_020L, 1_499L)) assertEquals(-18f, decibels(level, now), 0.01f)
        assertEquals(-15f, decibels(level, 1_600), 0.01f)
        assertEquals(-12f, decibels(level, 1_700), 0.01f)
        // A second crash begins the half second again, and goes on from where it was.
        level.dip(-6.0, now = 2_000, time = 500)
        level.dip(-6.0, now = 2_400, time = 500)
        assertEquals(-18f, decibels(level, 2_401), 0.01f)
        assertEquals(-18f, decibels(level, 2_899), 0.01f)
    }

    @Test
    fun aCalmRoomIsQuieterAndACrashInItAlsoCounts() {
        val level = MusicLevel(-12.0)
        level.move(-16.0, now = 0, time = 1_000)
        assertEquals(-14f, decibels(level, 500), 0.01f)
        assertEquals(-16f, decibels(level, 1_000), 0.01f)
        level.dip(-6.0, now = 2_000, time = 500)
        assertEquals(-22f, decibels(level, 2_100), 0.01f)
    }

    @Test
    fun theEndFadesAndCanComeSooner() {
        val level = MusicLevel(0.0)
        assertFalse(level.isOver(1_000_000))
        level.end(now = 1_000, time = 2_000)
        assertEquals(1f, level.at(1_000), 0.001f)
        assertEquals(0.707f, level.at(2_000), 0.001f)
        assertFalse(level.isOver(2_999))
        assertTrue(level.isOver(3_000))
        assertEquals(0f, level.at(5_000))
        // Later ends change nothing.
        level.end(now = 1_500, time = 2_000)
        assertTrue(level.isOver(3_000))
        level.end(now = 1_600, time = 0)
        assertTrue(level.isOver(1_600))
    }
}
