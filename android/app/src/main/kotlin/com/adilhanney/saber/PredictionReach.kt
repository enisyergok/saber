package com.adilhanney.saber

import kotlin.math.hypot
import kotlin.math.min

/** Limits just the temporary ink, in physical screen pixels. Never filters input. */
internal class PredictionReach {
    companion object {
        const val MAX_LEAD_PX = 1.5f
    }

    var time = 0L
        private set
    var limitPx = 0f
        private set
    var axisX = 0f
        private set
    var axisY = 0f
        private set
    private var speed = 0f
    private var consistent = 0

    fun reset(at: Long) {
        time = at
        limitPx = 0f
        axisX = 0f
        axisY = 0f
        consistent = 0
        speed = 0f
    }

    fun sample(dx: Float, dy: Float, at: Long) {
        val elapsed = at - time
        val distance = hypot(dx, dy)
        // No extrapolation through a pause, duplicate timestamp or stationary nib.
        if (elapsed !in 1L..24L || !distance.isFinite() || distance < 0.25f) {
            reset(maxOf(time, at))
            return
        }
        time = at
        val ux = dx / distance
        val uy = dy / distance
        val current = distance / elapsed
        val alignment = axisX * ux + axisY * uy
        // Start over on a corner or abrupt speed change. Do not smooth the
        // real stroke or wait for additional events before displaying it.
        if (alignment < 0.94f || current < speed * 0.6f || current > speed * 1.8f) {
            consistent = 1
            axisX = ux
            axisY = uy
            speed = current
            limitPx = 0f
            return
        }
        val x = axisX * 0.6f + ux * 0.4f
        val y = axisY * 0.6f + uy * 0.4f
        val norm = hypot(x, y)
        axisX = x / norm
        axisY = y / norm
        speed += (current - speed) * 0.4f
        consistent = min(consistent + 1, 5)
        val ramp = (consistent - 2).coerceAtLeast(0) / 3f
        // Always stay inside one measured step and at most 4 ms of travel.
        val budget = min(MAX_LEAD_PX, min(distance * 0.75f, 4f * min(speed, current)))
        limitPx = if (current < 0.12f) 0f else min(limitPx + 0.5f, budget * ramp)
    }

    /** Only borrow length from the predictor. Its lateral error must never bend the tip. */
    fun projectedLead(dx: Float, dy: Float, radius: Float, forecastAt: Long): Float {
        if (limitPx <= 0f || forecastAt <= time || !radius.isFinite() || radius <= 0f) return 0f
        val length = hypot(dx, dy)
        val forward = dx * axisX + dy * axisY
        if (!length.isFinite() || forward < length * 0.94f) return 0f
        return min(forward, min(limitPx, radius))
    }
}
