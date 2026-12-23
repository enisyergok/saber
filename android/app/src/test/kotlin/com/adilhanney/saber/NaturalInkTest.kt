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

    @Test fun smallSidewaysNoiseDoesNotChangeForwardSpeedOrRoundTurns() {
        val side = NaturalInk.lateralCorrection(4f, 0f, 4f, 0.2f)
        assertEquals(0.10222f, 0.2f - 4f * side, 0.0001f)
        assertEquals(0f, NaturalInk.lateralCorrection(4f, 0f, 0f, 4f), 0f)
        assertEquals(0f, NaturalInk.lateralCorrection(4f, 0f, -4f, 0.1f), 0f)
        assertEquals(0f, NaturalInk.lateralCorrection(0f, 0f, 4f, 0.1f), 0f)
        assertEquals(0f, NaturalInk.lateralCorrection(4f, 0f, 4f, 1f), 0f)
    }

    @Test fun glideStopsAtTheMeasuredPointInAnyDirection() {
        for (i in -15..15) for (j in -15..15) {
            val dx = i / 10f
            val dy = j / 10f
            val response = NaturalInk.response(kotlin.math.hypot(dx, dy))
            val gain = NaturalInk.glide(1.2f, 0.9f, dx, dy, response)
            val dot = dx * 1.2f + dy * 0.9f
            assertTrue(gain >= 0f)
            if (dot <= 0) assertEquals(0f, gain, 0f)
            else assertTrue(response * dot + gain * 2.25f <= dot + 0.00001f)
        }
        assertEquals(0.35f, NaturalInk.glide(1.36f, 0f, 1.36f, 0f, 0.65f), 0.00001f)
        assertEquals(0f, NaturalInk.glide(1f, 0f, 0f, 1f, 0.65f), 0f)
        assertEquals(0f, NaturalInk.glide(0.1f, 0f, 1f, 0f, 0.65f), 0f)
    }

    @Test fun narrowPressureBandIsNormalizedBeforeInterpolation() {
        assertEquals(0.5f, NaturalInk.normalize(0.82f, 0.72f, 0.2f), 0.0001f)
        assertEquals(0f, NaturalInk.normalize(0.6f, 0.72f, 0.2f), 0f)
        assertEquals(1f, NaturalInk.normalize(1f, 0.72f, 0.2f), 0f)
        assertEquals(0.404495f, NaturalInk.pressure(0.4f, 0.41f, 0.62f), 0.00001f)
    }

    @Test fun pressureMatchesDartAndLeavesTapsVisible() {
        assertEquals(0.4124f, NaturalInk.pressure(0.4f, 0.42f, 0.62f), 0.0001f)
        assertEquals(0.9f, NaturalInk.pressure(0.4f, 0.9f, 0.62f), 0.0001f)
        assertEquals(0.8f, NaturalInk.radius(5f, 1f, 0f), 0.0001f)
        assertEquals(2.5f, NaturalInk.radius(5f, 0.75f, 0.5f), 0.0001f)
    }
}
