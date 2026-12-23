package com.adilhanney.saber

import kotlin.math.abs

/** Same causal filter as PenFeel.steadyPosition. Units are physical pixels. */
internal object NaturalInk {
    fun response(step: Float): Float = when {
        !step.isFinite() || step < 0.32f -> 0f
        step >= 2.4f -> 1f
        else -> 0.30f + 0.70f * (step - 0.32f) / 2.08f
    }

    fun pressure(previous: Float, current: Float, base: Float): Float {
        val delta = current - previous
        val weight = ((abs(delta) - 0.04f) / 0.21f).coerceIn(0f, 1f)
        return (previous + delta * (base + (1f - base) * weight)).coerceIn(0f, 1f)
    }

    fun radius(size: Float, thinning: Float, pressure: Float): Float =
        size * (0.5f + thinning * (pressure - 0.5f)).coerceAtLeast(0.16f)
}
