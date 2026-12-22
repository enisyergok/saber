package com.adilhanney.saber

import android.view.MotionEvent
import org.junit.Assert.assertEquals
import org.junit.Test

class StylusInputTest {
    @Test fun penAfterPalmUsesTheNewPointer() {
        val contacts = intArrayOf(MotionEvent.TOOL_TYPE_FINGER, MotionEvent.TOOL_TYPE_STYLUS)
        assertEquals(-1, StylusInput.contactIndex(MotionEvent.ACTION_DOWN, 0, false, contacts::get))
        assertEquals(1, StylusInput.contactIndex(MotionEvent.ACTION_POINTER_DOWN, 1, false, contacts::get))
        assertEquals(1, StylusInput.contactIndex(MotionEvent.ACTION_POINTER_DOWN, 1, true, contacts::get))
    }

    @Test fun palmAfterPenDoesNotRestartTheStroke() {
        val contacts = intArrayOf(MotionEvent.TOOL_TYPE_STYLUS, MotionEvent.TOOL_TYPE_FINGER)
        assertEquals(0, StylusInput.contactIndex(MotionEvent.ACTION_DOWN, 0, false, contacts::get))
        assertEquals(-1, StylusInput.contactIndex(MotionEvent.ACTION_POINTER_DOWN, 1, false, contacts::get))
        assertEquals(-1, StylusInput.contactIndex(MotionEvent.ACTION_MOVE, 0, true, contacts::get))
        assertEquals(-1, StylusInput.contactIndex(MotionEvent.ACTION_POINTER_UP, 0, false, contacts::get))
    }

    @Test fun eraserReceivesFastEventsButNeverDrawsInk() {
        assertEquals(-1, StylusInput.contactIndex(MotionEvent.ACTION_DOWN, 0, false) { MotionEvent.TOOL_TYPE_ERASER })
        assertEquals(0, StylusInput.contactIndex(MotionEvent.ACTION_DOWN, 0, true) { MotionEvent.TOOL_TYPE_ERASER })
    }
}
