package com.adilhanney.saber

import android.view.MotionEvent

/** Pointer indices are transient. Only the pointer that just landed may start ink. */
internal object StylusInput {
    inline fun contactIndex(
        action: Int,
        actionIndex: Int,
        allowEraser: Boolean,
        toolAt: (Int) -> Int,
    ): Int {
        if (action != MotionEvent.ACTION_DOWN && action != MotionEvent.ACTION_POINTER_DOWN) return -1
        val tool = toolAt(actionIndex)
        return if (tool == MotionEvent.TOOL_TYPE_STYLUS ||
            (allowEraser && tool == MotionEvent.TOOL_TYPE_ERASER)) actionIndex else -1
    }
}
