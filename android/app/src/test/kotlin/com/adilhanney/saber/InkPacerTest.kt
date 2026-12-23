package com.adilhanney.saber

import org.junit.Assert.*
import org.junit.Test

class InkPacerTest {
    private var scheduled = 0
    private var cancelled = 0
    private val frames = mutableListOf<Boolean>()
    private val pacer = InkPacer({ scheduled++ }, { cancelled++ }, { frames.add(it) })

    @Test fun contactIsImmediateAndMovesShareOneWakeup() {
        pacer.request(false)
        repeat(4) { pacer.request(true) }
        assertEquals(listOf(false), frames)
        assertEquals(1, scheduled)
        pacer.frame()
        pacer.frame()
        assertEquals(listOf(false, true), frames)
    }

    @Test fun liftFlushesEvenAShortAccentBeforeTheFirstTick() {
        pacer.request(false)
        pacer.request(true)
        pacer.request(false)
        pacer.frame()
        assertEquals(1, cancelled)
        assertEquals(listOf(false, false), frames)
    }

    @Test fun cancelledFramesCannotBringBackInk() {
        pacer.request(true)
        pacer.reset()
        pacer.frame()
        assertTrue(frames.isEmpty())
        pacer.request(false)
        assertEquals(listOf(false), frames)
    }

    @Test fun replays250HzPenAtBothDisplayRatesWithoutDroppingSamples() {
        for (hz in listOf(60, 120)) {
            val pending = mutableListOf<Int>()
            val seen = mutableListOf<Int>()
            var draws = 0
            val p = InkPacer({}, {}) {
                draws++
                seen.addAll(pending)
                pending.clear()
            }
            for (ms in 0 until 1000) {
                if (ms % 4 == 0) {
                    pending.add(ms)
                    p.request(ms > 0)
                }
                if ((ms + 1) * hz / 1000 > ms * hz / 1000) p.frame()
            }
            assertEquals((0 until 1000 step 4).toList(), seen)
            assertEquals(hz + 1, draws)
        }
    }
}
