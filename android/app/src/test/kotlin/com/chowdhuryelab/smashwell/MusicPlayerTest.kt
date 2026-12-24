package com.chowdhuryelab.smashwell

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MusicPlayerTest {
    private val calls = mutableListOf<String>()
    private var count = 0

    private inner class FakeMusic(val name: String) : PlayingMusic {
        override fun change(to: Loop, ms: Long) { calls += "$name changes" }
        override fun sync(step: Long, atNanos: Long) { calls += "$name syncs" }
        override fun move(db: Double, ms: Long) = Unit
        override fun dip(db: Double, ms: Long) = Unit
        override fun end(ms: Long) { calls += "$name ends in $ms" }
    }

    private val player = MusicPlayer { _, _, _ ->
        FakeMusic("track ${++count}").also { calls += "${it.name} starts" }
    }
    private val loop = Loop(0)

    private fun start() = player.start("one", RunClock(0, 0), 0.0)

    private fun take() = calls.toList().also { calls.clear() }

    @Test
    fun aNewTrackEndsTheOldOneFirst() {
        player.add("one", loop)
        start()
        start()
        assertEquals(listOf("track 1 starts", "track 1 ends in 0", "track 2 starts"), take())
    }

    @Test
    fun oneThatFadesOutIsStillEndedSooner() {
        player.add("one", loop)
        start()
        player.end(2_000)
        player.end(0)
        player.end(0)
        assertEquals(listOf("track 1 starts", "track 1 ends in 2000", "track 1 ends in 0"), take())
        start()
        player.end(2_000)
        start()
        assertEquals(
            listOf("track 2 starts", "track 2 ends in 2000", "track 2 ends in 0", "track 3 starts"),
            take(),
        )
    }

    @Test
    fun aLoopThatIsNotThereChangesNothing() {
        start()
        player.add("one", loop)
        start()
        player.change("two", 2_000)
        player.remove("one")
        start()
        assertEquals(listOf("track 1 starts"), take())
        player.use { sync(1, 1) }
        assertEquals(listOf("track 1 syncs"), take())
    }

    @Test
    fun loopsAreFreedAndAnOldLoadCannotFreeANewOne() {
        player.add("one", loop)
        val newer = Loop(0)
        player.add("one", newer)
        assertFalse(player.has("one", loop))
        player.remove("one", loop)
        assertTrue(player.has("one", newer))
        start()
        player.clear()
        assertFalse(player.has("one", newer))
        assertEquals(listOf("track 1 starts", "track 1 ends in 0"), take())
    }
}
