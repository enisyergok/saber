package com.adilhanney.saber

import kotlin.math.abs

/** Same causal filter as PenFeel.steadyResponse. Units are physical pixels. */
internal object NaturalInk {
    fun response(step: Float): Float = when {
        !step.isFinite() || step < 0.32f -> 0f
        step >= 2.4f -> 1f
        else -> 0.30f + 0.70f * (step - 0.32f) / 2.08f
    }

    // Release the drag along the previous direction only when the next
    // sample confirms it. Keep the original damping across that direction.
    // Returns a multiple of the previous step, never a predicted point.
    fun glide(x: Float, y: Float, dx: Float, dy: Float, response: Float): Float {
        if (response <= 0f || response >= 1f) return 0f
        val norm2 = x * x + y * y
        val dot = x * dx + y * dy
        if (norm2 < 0.16f || dot <= 0f) return 0f
        val cross = abs(x * dy - y * dx)
        val aligned = (1f - cross / (0.35f * dot)).coerceIn(0f, 1f)
        val moving = ((minOf(norm2, dx * dx + dy * dy) - 0.16f) / 0.84f).coerceIn(0f, 1f)
        return (1f - response) * aligned * moving * dot / norm2
    }

    // Correct just the cross-axis component on near-straight segments.
    // Same geometry as PenFeel.lateralCorrection. No forward extrapolation.
    fun lateralCorrection(x: Float, y: Float, dx: Float, dy: Float): Float {
        val norm2 = x * x + y * y
        val dot = x * dx + y * dy
        if (norm2 < 1f || dot <= 0f || dx * dx + dy * dy < 1f) return 0f
        val cross = x * dy - y * dx
        if (abs(cross) > 0.35f * dot) return 0f
        val fade = (1f - cross * cross / (0.36f * norm2)).coerceIn(0f, 1f)
        return 0.55f * fade * cross / norm2
    }

    fun normalize(raw: Float, low: Float, span: Float): Float {
        if (!raw.isFinite()) return 0.5f
        return (if (span > 0f) (raw - low) / span else raw).coerceIn(0f, 1f)
    }

    fun pressure(previous: Float, current: Float, base: Float): Float {
        val delta = current - previous
        val weight = ((abs(delta) - 0.04f) / 0.21f).coerceIn(0f, 1f)
        val quiet = 0.45f + 0.55f * (abs(delta) / 0.02f).coerceAtMost(1f)
        return (previous + delta * (base + (1f - base) * weight) * quiet).coerceIn(0f, 1f)
    }

    fun radius(size: Float, thinning: Float, pressure: Float): Float =
        size * (0.5f + thinning * (pressure - 0.5f)).coerceAtLeast(0.16f)
}
