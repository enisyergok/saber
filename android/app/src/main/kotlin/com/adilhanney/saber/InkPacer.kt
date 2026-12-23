package com.adilhanney.saber

/**
 * Only called on the overlay looper. A request is a wakeup, never a sample:
 * the renderer always consumes the latest complete batches from the exchange.
 */
internal class InkPacer(
    private val schedule: () -> Unit,
    private val cancel: () -> Unit,
    private val draw: (paced: Boolean) -> Unit,
) {
    private var waiting = false

    fun request(move: Boolean) {
        if (!move) {
            reset()
            draw(false)
        } else if (!waiting) {
            waiting = true
            schedule()
        }
    }

    fun frame() {
        if (!waiting) return
        waiting = false
        draw(true)
    }

    fun reset() {
        if (!waiting) return
        waiting = false
        cancel()
    }
}
