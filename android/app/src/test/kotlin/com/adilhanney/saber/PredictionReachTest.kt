package com.adilhanney.saber

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PredictionReachTest {
    private val reach = PredictionReach()

    private fun step(dx: Float = 4f, dy: Float = 0f, dt: Long = 4) {
        reach.sample(dx, dy, reach.time + dt)
    }

    private fun steady() = repeat(6) { step() }

    private fun lead(x: Float = 30f, y: Float = 0f, radius: Float = 4f) =
        reach.projectedLead(x, y, radius, reach.time + 4)

    @Test fun rampsOnlyAfterConsistentSamples() {
        for (expected in listOf(0f, 0f, 0.5f, 1f, 1.5f, 1.5f)) {
            step()
            assertEquals(expected, lead(), 0.001f)
        }
        reach.reset(100)
        assertEquals(0f, lead(), 0f)
    }

    @Test fun clampsToPhysicalPixelsNibAndForecast() {
        steady()
        assertEquals(1.5f, lead(200f), 0f)
        assertEquals(0.7f, lead(radius = 0.7f), 0f)
        assertEquals(0.2f, lead(0.2f), 0f)
        assertEquals(0f, lead(radius = Float.NaN), 0f)
    }

    @Test fun ignoresSidewaysBackwardsAndExpiredGuesses() {
        steady()
        assertEquals(0f, lead(1f, 4f), 0f)
        assertEquals(0f, lead(-10f), 0f)
        assertEquals(0f, reach.projectedLead(1f, 0f, 2f, reach.time), 0f)
        assertEquals(0f, lead(Float.NaN), 0f)
        assertTrue(lead(9f, 1f) > 0f)
        assertEquals(0f, reach.axisY, 0f)
    }

    @Test fun pausesCornersReversalsAndDecelerationCancelImmediately() {
        steady()
        step(0f, 4f)
        assertEquals(0f, lead(0f, 9f), 0f)
        step(0f, 4f)
        assertEquals(0f, lead(0f, 9f), 0f)
        steady()
        step(-4f)
        assertEquals(0f, lead(-9f), 0f)
        steady()
        step(1f)
        assertEquals(0f, lead(), 0f)
        steady()
        step(dt = 40)
        assertEquals(0f, lead(), 0f)
        steady()
        step(dt = 0)
        assertEquals(0f, lead(), 0f)
    }

    @Test fun stationaryJitterAndSlowMovementHaveNoPreview() {
        steady()
        repeat(20) {
            step(if (it % 2 == 0) 0.1f else -0.1f)
            assertEquals(0f, lead(), 0f)
        }
        repeat(20) {
            step(0.35f)
            assertEquals(0f, lead(), 0f)
        }
    }

    @Test fun respectsMeasuredDistanceAndTimeBudget() {
        repeat(8) { step(1f) }
        assertEquals(0.75f, lead(), 0.001f)
        repeat(8) { step(3f, dt = 12) }
        assertEquals(1f, lead(), 0.001f)
    }

    @Test fun diagonalWritingUsesRealAxisEvenWithLateralPredictionNoise() {
        repeat(8) { step(-3f, 4f) }
        assertEquals(-0.6f, reach.axisX, 0.0001f)
        assertEquals(0.8f, reach.axisY, 0.0001f)
        for (offset in listOf(-1f, 1f, -0.5f, 0.5f)) {
            val length = lead(-6f + offset, 8f)
            assertEquals(-0.9f, reach.axisX * length, 0.0001f)
            assertEquals(1.2f, reach.axisY * length, 0.0001f)
        }
    }

    @Test fun missingForecastDoesNotPullBackSteadyStrokeAt250Hz() {
        for (dx in listOf(0.5f, 1f, 1.5f, 4f, 12f)) {
            reach.reset(0)
            var previous = 0f
            for (i in 1..100) {
                step(dx)
                val tip = i * dx + if (i % 3 == 0) 0f else lead()
                assertTrue(tip >= previous)
                previous = tip
            }
        }
    }
}
