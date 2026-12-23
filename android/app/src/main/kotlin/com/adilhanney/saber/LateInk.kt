package com.adilhanney.saber

/** A locked surface can accept more samples only inside its granted damage.
 * Leave a batch intact if it crosses a stroke or a clip boundary. */
internal object LateInk {
    const val MARGIN_PX = 64

    inline fun <T> accepts(
        batch: List<T>, tip: T?, first: (T) -> Boolean, fits: (T) -> Boolean,
    ): Boolean {
        if (batch.isEmpty()) return false
        for (i in batch.indices) {
            val sample = batch[i]
            if (first(sample) || !fits(sample)) return false
        }
        return tip == null || fits(tip)
    }
}
