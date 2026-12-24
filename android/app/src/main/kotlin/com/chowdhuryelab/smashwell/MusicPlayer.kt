package com.chowdhuryelab.smashwell

/** Music that plays, until its end is called. */
interface PlayingMusic {
    fun change(to: Loop, ms: Long)
    fun sync(step: Long, atNanos: Long)
    fun move(db: Double, ms: Long)
    fun dip(db: Double, ms: Long)

    /** Fades out and ends in [ms]. A later call can only make that sooner. */
    fun end(ms: Long)
}

/** Has the loops, and plays one at a time. It may be used from any thread. */
class MusicPlayer(private val play: (loop: Loop, clock: RunClock, db: Double) -> PlayingMusic) {
    private val loops = mutableMapOf<String, Loop>()
    private var music: PlayingMusic? = null

    /** Ends and frees everything. */
    @Synchronized
    fun clear() {
        end(0)
        loops.clear()
    }

    /** Puts [loop] in the place of an older one. It can be played while it is being decoded. */
    @Synchronized
    fun add(asset: String, loop: Loop) {
        loops[asset] = loop
    }

    @Synchronized
    fun has(asset: String, loop: Loop) = loops[asset] === loop

    @Synchronized
    fun remove(asset: String) {
        loops.remove(asset)
    }

    /** Removes only this [loop], and not one that came after it. */
    @Synchronized
    fun remove(asset: String, loop: Loop) {
        if (has(asset, loop)) loops.remove(asset)
    }

    @Synchronized
    fun start(asset: String, clock: RunClock, db: Double) {
        val loop = loops[asset] ?: return
        end(0)
        music = play(loop, clock, db)
    }

    @Synchronized
    fun change(asset: String, ms: Long) {
        loops[asset]?.let { music?.change(it, ms) }
    }

    @Synchronized
    fun use(call: PlayingMusic.() -> Unit) {
        music?.call()
    }

    @Synchronized
    fun end(ms: Long) {
        music?.end(ms)
        // One that fades out can still be ended sooner.
        if (ms == 0L) music = null
    }
}
