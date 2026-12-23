package com.adilhanney.saber

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NaturalInkTest {
    @Test fun suppressesNoiseWithoutDroppingFastTurns() {
        assertEquals(0f, NaturalInk.response(0.31f), 0f)
        assertEquals(0.65f, NaturalInk.response(1.36f), 0.0001f)
        assertEquals(1f, NaturalInk.response(2.4f), 0f)
        assertEquals(1f, NaturalInk.response(18f), 0f)
        assertEquals(0f, NaturalInk.response(Float.NaN), 0f)
    }

    @Test fun staysBehindMeasuredPointByLessThanHalfPixel() {
        for (i in 0..500) {
            val step = i / 100f
            val weight = NaturalInk.response(step)
            assertTrue(weight in 0f..1f)
            assertTrue(step * (1f - weight) < 0.5f)
        }
    }

    @Test fun pressureMatchesDartAndLeavesTapsVisible() {
        assertEquals(0.4124f, NaturalInk.pressure(0.4f, 0.42f, 0.62f), 0.0001f)
        assertEquals(0.9f, NaturalInk.pressure(0.4f, 0.9f, 0.62f), 0.0001f)
        assertEquals(0.8f, NaturalInk.radius(5f, 1f, 0f), 0.0001f)
        assertEquals(2.5f, NaturalInk.radius(5f, 0.75f, 0.5f), 0.0001f)
    }
}
