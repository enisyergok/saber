package com.adilhanney.saber

import kotlin.math.hypot

/** Bounds the optional preview in screen pixels. Raw and saved points stay unchanged. */
internal class PredictionReach {
    private var time = 0L
    private var vx = 0f
    private var vy = 0f
    var limitPx = 0f
        private set

    fun reset(at: Long) {
        time = at
        vx = 0f
        vy = 0f
        limitPx = 0f
    }

    fun sample(dx: Float, dy: Float, at: Long) {
        val elapsed = at - time
        if (elapsed <= 0) return
        if (elapsed > 32 || (dx == 0f && dy == 0f)) {
            reset(at)
            return
        }
        time = at
        val distance = hypot(dx, dy)
        val previousSpeed = hypot(vx, vy)
        val alignment = if (previousSpeed > 0f)
            ((vx * dx + vy * dy) / (previousSpeed * distance)).coerceIn(0f, 1f)
        else 0.5f
        vx = dx / elapsed
        vy = dy / elapsed
        // Straight movement can use up to 16 ms of travel. Suppress
        // extrapolation on corners and shrink it as soon as the tip slows.
        limitPx = distance / elapsed * 16f * alignment * alignment
    }

    fun isForward(dx: Float, dy: Float) = dx * vx + dy * vy > 0f
}
