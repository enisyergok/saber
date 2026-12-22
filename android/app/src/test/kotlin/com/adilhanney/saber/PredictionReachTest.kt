package com.adilhanney.saber

import org.junit.Assert.*
import org.junit.Test

class PredictionReachTest {
    @Test fun handles250HzWritingAndSlowingDown() {
        val reach = PredictionReach()
        reach.reset(100)
        reach.sample(4f, 0f, 104)
        reach.sample(4f, 0f, 108)
        assertEquals(16f, reach.limitPx, 0.001f)
        assertTrue(reach.isForward(1f, 0f))
        assertFalse(reach.isForward(-1f, 0f))
        reach.sample(0.25f, 0f, 112)
        assertEquals(1f, reach.limitPx, 0.001f)
        reach.sample(0f, 0f, 116)
        assertEquals(0f, reach.limitPx, 0f)
    }

    @Test fun resetsOnCornerReversalPauseAndNewStroke() {
        val reach = PredictionReach()
        reach.reset(100)
        reach.sample(4f, 0f, 104)
        reach.sample(0f, 4f, 108)
        assertEquals(0f, reach.limitPx, 0f)
        reach.sample(0f, -4f, 112)
        assertEquals(0f, reach.limitPx, 0f)
        reach.sample(0f, -4f, 116)
        assertTrue(reach.limitPx > 0f)
        reach.sample(0f, -4f, 200)
        assertEquals(0f, reach.limitPx, 0f)
        reach.sample(0f, -4f, 204)
        reach.reset(210)
        assertEquals(0f, reach.limitPx, 0f)
    }
}
