package com.adilhanney.saber

import org.junit.Assert.*
import org.junit.Test

class LateInkTest {
    private data class Sample(val x: Int, val first: Boolean = false)

    private fun accepts(batch: List<Sample>, tip: Sample? = null) =
        LateInk.accepts(batch, tip, { it.first }) { it.x in -LateInk.MARGIN_PX..LateInk.MARGIN_PX }

    @Test fun includesAllFourSamplesAt250HzWhileWaitingOne60HzFrame() {
        val batch = listOf(Sample(2), Sample(5), Sample(7), Sample(10))
        assertTrue(accepts(batch))
        assertEquals(10, batch.last().x)
        assertTrue(accepts(batch, Sample(11)))
    }

    @Test fun leavesClippedBatchAndTipForNextFrame() {
        val crossing = listOf(Sample(5), Sample(70), Sample(20))
        assertFalse(accepts(crossing))
        assertEquals(3, crossing.size)
        assertFalse(accepts(listOf(Sample(5)), Sample(-65)))
    }

    @Test fun neverMergesAcrossPenLifts() {
        assertFalse(accepts(emptyList()))
        assertFalse(accepts(listOf(Sample(2), Sample(4, true))))
        assertFalse(accepts(listOf(Sample(1, true))))
    }
}
