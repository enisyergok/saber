package com.adilhanney.saber

import android.app.Activity
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.PorterDuff
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.RuntimeShader
import android.hardware.HardwareBuffer
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.SystemClock
import android.view.Choreographer
import android.view.MotionEvent
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import java.io.File
import androidx.annotation.RequiresApi
import androidx.graphics.lowlatency.LowLatencyCanvasView
import androidx.input.motionprediction.MotionEventPredictor
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/// Draws the line of a pen stroke straight to the screen while it is being
/// written, on a layer of its own above the app.
///
/// The app's own drawing goes through several steps (the input is handed to
/// Dart, the picture is built, drawn on another thread, and shown on the
/// next screen refresh), and the ink is that many frames behind the pen.
/// Here the pen's points are drawn the moment they arrive, on a thread of
/// their own.
///
/// Two ways of drawing, the first one that works is used:
///  1. Front buffer (Android 10+, androidx.graphics LowLatencyCanvasView):
///     the points are drawn into the very buffer the screen is showing, so
///     they skip the queue of buffers waiting to be shown (two or three
///     refreshes). This is what the low latency note apps do.
///  2. A separate surface. Pace natural moves to the display to avoid
///     filling its buffer queue with older pictures. Down and up wake
///     the renderer immediately.
///
/// On steady strokes the optional predictor supplies a short forward tip.
/// Real samples and their matching tip are published together. No predicted
/// point enters the stroke, and lifting the pen removes the tip.
///
/// The app draws the finished stroke itself, and then has this layer
/// cleared. Everything is optional: without a layer, or with the option off,
/// nothing here does anything and the app draws as it always did. Input
/// events are only looked at, never consumed or changed.
class InkOverlay(private val activity: Activity, private val onLayerReady: () -> Unit) {
    private companion object {
        /// HardwareBuffer.USAGE_COMPOSER_OVERLAY (public from Android 13,
        /// understood long before; androidx.graphics uses it the same way).
        const val usageComposerOverlay = 2048L

        /// The name androidx.graphics gives the front buffer's thread.
        const val frontThreadName = "LowLatencyCanvasThread"

        // Android's RuntimeShader version of the capsule SDF. The Canvas
        // fallback is used on software canvases and before API 33.
        const val CAPSULE_SHADER = """
            uniform float2 uStart;
            uniform float2 uEnd;
            uniform float uRadiusStart;
            uniform float uRadiusEnd;
            uniform half4 uColor;

            half4 main(float2 p) {
                float2 ab = uEnd - uStart;
                float denominator = max(dot(ab, ab), 0.0001);
                float t = clamp(dot(p - uStart, ab) / denominator, 0.0, 1.0);
                float radius = mix(uRadiusStart, uRadiusEnd, t);
                float distanceToInk = distance(p, uStart + ab * t) - radius;
                half alpha = 1.0 - smoothstep(-1.0, 1.0, distanceToInk);
                return half4(uColor.rgb * uColor.a * alpha, uColor.a * alpha);
            }
        """

        var watching = false
    }

    /// How the next stroke is drawn, as the app has set up the pen.
    class Config(
        val color: Int,
        /// The pen's width in screen pixels (the diameter at half pressure).
        val sizePx: Float,
        val thinning: Float,
        /// How long (in pixels) the start of the stroke tapers; 0 for none.
        val taperPx: Float,
        /// The pressure the line is drawn with for 17 raw pressures, 0..1.
        val pressure: FloatArray,
        /// Where on the screen strokes can begin.
        val left: Float,
        val top: Float,
        val right: Float,
        val bottom: Float,
        /// Whether to draw the guessed piece ahead of the pen.
        val predict: Boolean,
        val naturalInk: Boolean,
        val pressureResponse: Float,
        val pressureLow: Float,
        val pressureSpan: Float,
        /// Huawei's stylus wrapper exposes a bounded point budget. Zero keeps
        /// the generic predictor behaviour; positive values bound preview
        /// points only and never alter the saved stroke.
        val predictionPointLimit: Int,
    )

    private class Segment(
        val x0: Float, val y0: Float, val r0: Float,
        val x1: Float, val y1: Float, val r1: Float,
        val color: Int,
        /// When the pen was at the end point (uptime, milliseconds).
        val at: Long,
        /// Whether this is the first piece of a new stroke.
        val first: Boolean,
        val natural: Boolean = false,
    ) {
        val left = min(x0 - r0, x1 - r1) - 2f
        val top = min(y0 - r0, y1 - r1) - 2f
        val right = max(x0 + r0, x1 + r1) + 2f
        val bottom = max(y0 + r0, y1 + r1) + 2f
    }

    /// Where the drawing ends up: the front buffer or a plain surface.
    private interface Backend {
        val view: View
        /// Name for the latency report.
        val frontBuffer: Boolean
        /// Asks for the pending points to be drawn (main thread).
        fun requestDraw(paceMove: Boolean)
        /// Wipes the layer (main thread).
        fun clear()
        /// Runs [block] on the thread that draws.
        fun onDrawThread(block: () -> Unit)
        fun release()
    }

    @Volatile private var config: Config? = null
    private var backend: Backend? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    // Only the main thread stages points. Exchange a complete event batch
    // with the renderer so a new tip never appears on an older sample.
    private val staged = ArrayList<Segment>()
    private val exchange = Any()
    private var pending = ArrayList<Segment>()
    private var prediction: Segment? = null

    // The stroke being written (touched only from the main thread).
    private var active = false
    private var stroke: Config? = null
    private var penId = -1
    private var penDownTime = 0L
    private val penProperties = arrayOf(MotionEvent.PointerProperties())
    private val penCoords = arrayOf(MotionEvent.PointerCoords())
    private val reach = PredictionReach()
    private var lastX = 0f
    private var lastY = 0f
    private var lastRadius = 0f
    private var lastPressure = 0.5f
    private var stepX = 0f
    private var stepY = 0f
    private var run = 0f
    private var nextIsFirst = false
    /// Added to the event's coordinates to get the layer's.
    private var shiftX = 0f
    private var shiftY = 0f

    private var predictor: MotionEventPredictor? = null

    // How the front buffer is doing: asked to draw, and how often it did.
    private val frontRequests = AtomicInteger(0)
    private val frontDraws = AtomicInteger(0)
    private var silentStrokes = 0

    // -- drawing state (touched only on the drawing thread) ------------------

    private val strokeSegments = ArrayList<Segment>()
    // Restrict intersection tests to small runs near the tip on long strokes.
    private val blockSize = 32
    private val blocks = ArrayList<RectF>()
    private var fresh = ArrayList<Segment>()
    @Volatile private var measuring = false
    private var secondaryStarts = 0
    private var naturalStrokes = 0
    private var drawnPrediction: Segment? = null
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val capsuleShader: RuntimeShader? by lazy {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            runCatching { RuntimeShader(CAPSULE_SHADER) }.getOrNull()
        } else {
            null
        }
    }
    private val path = Path()
    private val dirty = RectF()

    /// Sets how strokes are drawn, or turns the overlay off (null). Returns
    /// whether it can draw.
    fun setConfig(next: Config?): Boolean {
        config = next
        if (next == null) {
            if (active) cancelStroke()
            return backend != null
        }
        if (backend == null) create()
        return backend != null
    }

    private fun create() {
        backend = (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) makeFrontBackend() else null)
            ?: makeSurfaceBackend()
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun makeFrontBackend(): Backend? {
        if (frontCrashed()) {
            frontUnsupported = true
            return null
        }
        return try {
            // The buffer kind the front buffer is drawn into (as
            // androidx.graphics asks for it): if the device can't make it,
            // the front buffer can't work here.
            @Suppress("WrongConstant")
            val usage = HardwareBuffer.USAGE_GPU_SAMPLED_IMAGE or
                HardwareBuffer.USAGE_GPU_COLOR_OUTPUT or
                usageComposerOverlay
            if (!HardwareBuffer.isSupported(1, 1, HardwareBuffer.RGBA_8888, 1, usage)) {
                frontUnsupported = true
                return null
            }
            watchFrontThread()
            FrontBackend().also { attach(it.view) }
        } catch (_: Throwable) {
            frontUnsupported = true
            null
        }
    }

    /// Marks the front buffer as broken on this device if its drawing
    /// thread ever crashes the app, so that from the next start on the
    /// plain surface is used (the crash itself is still recorded by
    /// [CrashLog]).
    private fun watchFrontThread() {
        if (watching) return
        watching = true
        val marker = frontCrashFile()
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            if (thread.name.startsWith(frontThreadName)) {
                try {
                    marker.writeText(error.javaClass.name)
                } catch (_: Throwable) {
                }
            }
            previous?.uncaughtException(thread, error)
        }
    }

    private fun frontCrashFile() = File(activity.filesDir, "ink_front_buffer_crashed")

    private fun frontCrashed(): Boolean = try {
        frontCrashFile().exists()
    } catch (_: Throwable) {
        false
    }

    private fun makeSurfaceBackend(): Backend? = try {
        SurfaceBackend().also { attach(it.view) }
    } catch (_: Throwable) {
        null
    }

    private fun attach(view: View) {
        view.isClickable = false
        view.isFocusable = false
        view.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        activity.addContentView(
            view,
            ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
        // The ink layer can appear well after the first refresh-rate request.
        view.postOnAnimation { if (view.isAttachedToWindow) onLayerReady() }
    }

    /// The front buffer was asked to draw over two whole strokes and never
    /// did (the device doesn't support it): use the plain surface instead.
    private fun fallBackToSurface() {
        val old = backend ?: return
        if (!old.frontBuffer) return
        try {
            old.release()
            (old.view.parent as? ViewGroup)?.removeView(old.view)
        } catch (_: Throwable) {
        }
        frontUnsupported = true
        backend = makeSurfaceBackend()
    }

    @Volatile private var frontUnsupported = false

    private fun pressureOf(config: Config, raw: Float): Float {
        val table = config.pressure
        if (table.isEmpty()) return 0.5f
        if (table.size == 1) return table[0]
        val p = NaturalInk.normalize(raw, config.pressureLow, config.pressureSpan)
        val at = p * (table.size - 1)
        val i = at.toInt().coerceAtMost(table.size - 2).coerceAtLeast(0)
        val f = at - i
        return table[i] * (1 - f) + table[i + 1] * f
    }

    private fun radiusAt(config: Config, rawPressure: Float, run: Float): Float {
        val p = pressureOf(config, rawPressure)
        var r = if (config.thinning != 0f) {
            config.sizePx * (0.5f - config.thinning * (0.5f - p))
        } else {
            config.sizePx / 2f
        }
        if (config.taperPx > 0f && run < config.taperPx) r *= run / config.taperPx
        return max(0.5f, r)
    }

    /// Looks at a touch event on its way to the app. Never consumes it.
    fun onTouch(event: MotionEvent) {
        val config = config ?: return
        val b = backend ?: return
        try {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    if (active) cancelStroke()
                    begin(event, config, b)
                }
                MotionEvent.ACTION_POINTER_DOWN -> if (!active) begin(event, config, b)
                MotionEvent.ACTION_MOVE -> if (active) {
                    record(event)
                    if (addAll(event) && staged.isNotEmpty()) {
                        publish(b, nextPrediction(), paceMove = stroke?.naturalInk == true)
                    }
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> if (active &&
                    event.getPointerId(event.actionIndex) == penId) {
                    record(event)
                    addAll(event)
                    end(b)
                }
                MotionEvent.ACTION_CANCEL -> if (active) cancelStroke()
            }
        } catch (_: Throwable) {
            // Drawing aid only: input must never be affected.
            runCatching { cancelStroke() }
        }
    }

    private fun cancelStroke() {
        active = false
        stroke = null
        predictor = null
        staged.clear()
        clear()
    }

    private fun begin(event: MotionEvent, config: Config, b: Backend) {
        val index = StylusInput.contactIndex(event.actionMasked, event.actionIndex, false, event::getToolType)
        if (index < 0) return
        // The pen's button does something else than writing.
        if (event.buttonState != 0) return
        val x = event.getX(index)
        val y = event.getY(index)
        if (x < config.left || x > config.right || y < config.top || y > config.bottom) return

        val location = IntArray(2)
        b.view.getLocationOnScreen(location)
        shiftX = event.rawX - event.x - location[0]
        shiftY = event.rawY - event.y - location[1]
        mainHandler.removeCallbacks(lateClear)
        stroke = config
        active = true
        penId = event.getPointerId(index)
        penDownTime = event.eventTime
        if (measuring && event.actionMasked == MotionEvent.ACTION_POINTER_DOWN) secondaryStarts++
        reach.reset(penDownTime)
        run = 0f
        nextIsFirst = true
        if (b.frontBuffer) {
            frontRequests.set(0)
            frontDraws.set(0)
        }
        startPredictor(event, b.view)
        lastX = x + shiftX
        lastY = y + shiftY
        if (config.naturalInk) {
            stepX = 0f
            stepY = 0f
            if (measuring) naturalStrokes++
            lastPressure = pressureOf(config, event.getPressure(index))
            lastRadius = NaturalInk.radius(config.sizePx, config.thinning, lastPressure)
        } else {
            lastRadius = radiusAt(config, event.getPressure(index), 0f)
        }
        push(lastX, lastY, lastRadius, lastX, lastY, lastRadius, config.color, event.eventTime)
        publish(b)
    }

    private fun startPredictor(event: MotionEvent, view: View) {
        if (stroke?.predict != true) return
        try {
            if (predictor == null) predictor = MotionEventPredictor.newInstance(view)
            record(event)
        } catch (_: Throwable) {
            predictor = null
        }
    }

    private fun record(event: MotionEvent) {
        if (stroke?.predict != true) return
        try {
            val target = predictor ?: return
            val i = event.findPointerIndex(penId)
            if (i < 0) return
            // Preserve the real stylus ID across pointer reordering. Only the
            // predictor needs a single-pointer stream. Flutter receives the
            // original event, and addAll always consumes all historical points.
            if (event.pointerCount == 1 && event.downTime == penDownTime) {
                target.record(event)
                return
            }
            val action = when (event.actionMasked) {
                MotionEvent.ACTION_POINTER_DOWN -> MotionEvent.ACTION_DOWN
                MotionEvent.ACTION_POINTER_UP -> MotionEvent.ACTION_UP
                else -> event.actionMasked
            }
            event.getPointerProperties(i, penProperties[0])
            event.getPointerCoords(i, penCoords[0])
            val stylus = MotionEvent.obtain(
                penDownTime, event.eventTime, action, 1, penProperties, penCoords,
                event.metaState, event.buttonState, event.xPrecision, event.yPrecision,
                event.deviceId, event.edgeFlags, event.source, event.flags,
            )
            try {
                target.record(stylus)
            } finally {
                stylus.recycle()
            }
        } catch (_: Throwable) {
            // An event the predictor doesn't accept: start it afresh with
            // the next stroke.
            predictor = null
        }
    }

    /// Adds the pen's points of [event]; false if the pen isn't in it.
    private fun addAll(event: MotionEvent): Boolean {
        val config = stroke ?: return false
        val i = event.findPointerIndex(penId)
        if (i < 0) return false
        for (h in 0 until event.historySize) {
            add(
                event.getHistoricalX(i, h) + shiftX, event.getHistoricalY(i, h) + shiftY,
                event.getHistoricalPressure(i, h), config, event.getHistoricalEventTime(h),
            )
        }
        // Flutter ends a stroke without adding the zero-pressure lift event.
        if (!config.naturalInk || event.actionMasked == MotionEvent.ACTION_MOVE) {
            add(event.getX(i) + shiftX, event.getY(i) + shiftY, event.getPressure(i), config, event.eventTime)
        }
        return true
    }

    private fun add(x: Float, y: Float, pressure: Float, config: Config, at: Long) {
        if (config.naturalInk) {
            val dx = x - lastX
            val dy = y - lastY
            val response = NaturalInk.response(hypot(dx, dy))
            if (response == 0f) return
            val side = NaturalInk.lateralCorrection(stepX, stepY, dx, dy)
            val glide = NaturalInk.glide(stepX, stepY, dx, dy, response)
            val px = lastX + (dx * response + stepY * side + stepX * glide)
            val py = lastY + (dy * response - stepX * side + stepY * glide)
            stepX = px - lastX
            stepY = py - lastY
            lastPressure = NaturalInk.pressure(lastPressure, pressureOf(config, pressure), config.pressureResponse)
            val radius = NaturalInk.radius(config.sizePx, config.thinning, lastPressure)
            push(lastX, lastY, lastRadius, px, py, radius, config.color, at)
            lastX = px
            lastY = py
            lastRadius = radius
            return
        }
        reach.sample(x - lastX, y - lastY, at)
        run += hypot(x - lastX, y - lastY)
        val r = radiusAt(config, pressure, run)
        push(lastX, lastY, lastRadius, x, y, r, config.color, at)
        lastX = x
        lastY = y
        lastRadius = r
    }

    // Use only the first future point, within every positive vendor budget.
    // Direction always comes from the pen, never from the Kalman extrapolation.
    private fun nextPrediction(): Segment? {
        val config = stroke ?: return null
        if (!config.predict || reach.limitPx <= 0f) return null
        val p = try {
            predictor?.predict()
        } catch (_: Throwable) {
            null
        } ?: return null
        try {
            var i = p.findPointerIndex(penId)
            if (i < 0) {
                if (p.pointerCount != 1 || p.getToolType(0) != MotionEvent.TOOL_TYPE_STYLUS) return null
                i = 0
            }
            val count = p.historySize + 1
            val budget = if (config.predictionPointLimit > 0) min(count, config.predictionPointLimit) else count
            for (h in 0 until budget) {
                val historical = h < p.historySize
                val at = if (historical) p.getHistoricalEventTime(h) else p.eventTime
                if (at <= reach.time) continue
                val x = if (historical) p.getHistoricalX(i, h) else p.getX(i)
                val y = if (historical) p.getHistoricalY(i, h) else p.getY(i)
                val lead = reach.projectedLead(x + shiftX - lastX, y + shiftY - lastY, lastRadius, at)
                if (lead <= 0f) return null
                return Segment(
                    lastX, lastY, lastRadius,
                    lastX + reach.axisX * lead, lastY + reach.axisY * lead, lastRadius,
                    config.color, at, false,
                )
            }
            return null
        } finally {
            p.recycle()
        }
    }

    private fun end(b: Backend) {
        active = false
        stroke = null
        // The last picture has the pen's real line only.
        publish(b)
        if (b.frontBuffer) {
            mainHandler.postDelayed({ checkFront() }, 250)
        }
        // The app clears the overlay once it has drawn the stroke itself;
        // if it never does, this does.
        mainHandler.removeCallbacks(lateClear)
        mainHandler.postDelayed(lateClear, 700)
    }

    private fun checkFront() {
        if (frontRequests.get() > 0 && frontDraws.get() == 0) {
            silentStrokes++
            if (silentStrokes >= 2) fallBackToSurface()
        } else if (frontDraws.get() > 0) {
            silentStrokes = 0
        }
    }

    private val lateClear = Runnable { if (!active) clear() }

    private fun push(
        x0: Float, y0: Float, r0: Float, x1: Float, y1: Float, r1: Float, color: Int,
        at: Long,
    ) {
        staged.add(Segment(x0, y0, r0, x1, y1, r1, color, at, nextIsFirst, stroke?.naturalInk == true))
        nextIsFirst = false
    }

    private fun publish(b: Backend, tip: Segment? = null, paceMove: Boolean = false) {
        synchronized(exchange) {
            if (pending.size > 20000) pending.clear()
            for (i in staged.indices) pending.add(staged[i])
            prediction = tip
        }
        staged.clear()
        b.requestDraw(paceMove)
    }

    private fun discardPending() = synchronized(exchange) {
        pending.clear()
        prediction = null
    }

    /// Wipes the overlay (the app has drawn the finished stroke).
    fun clear() {
        if (active) return
        discardPending()
        val b = backend ?: return
        b.onDrawThread {
            strokeSegments.clear()
            blocks.clear()
            drawnPrediction = null
        }
        b.clear()
    }

    // -- drawing (on the drawing thread) --------------------------------------

    /// Takes the points that arrived since the last picture and draws them,
    /// with the guessed piece ahead of the pen. The area that changes is
    /// wiped and everything of the stroke in it drawn again, so a guessed
    /// piece from before never stays behind. [whole] wipes everything first
    /// (the layer's contents were lost).
    private fun takeFrame(): Segment? {
        fresh.clear()
        val ahead = synchronized(exchange) {
            val swap = fresh
            fresh = pending
            pending = swap
            prediction
        }
        indexFresh(0)

        dirty.setEmpty()
        for (s in fresh) dirty.union(s.left, s.top, s.right, s.bottom)
        if (ahead !== drawnPrediction) {
            drawnPrediction?.let { dirty.union(it.left, it.top, it.right, it.bottom) }
            ahead?.let { dirty.union(it.left, it.top, it.right, it.bottom) }
        }
        return ahead
    }

    private fun indexFresh(start: Int) {
        for (i in start until fresh.size) {
            val s = fresh[i]
            if (s.first) {
                strokeSegments.clear()
                blocks.clear()
            }
            if (strokeSegments.size % blockSize == 0) blocks.add(RectF())
            blocks.last().union(s.left, s.top, s.right, s.bottom)
            strokeSegments.add(s)
        }
    }

    // Keep the original batch and its tip together unless the entire new
    // batch fits. Publishing while lockCanvas blocks also queues a draw,
    // so a rejected batch will be retried with a new damage rectangle.
    private fun catchUp(previous: Segment?, full: Boolean, rect: Rect): Segment? {
        val start = fresh.size
        val tip = synchronized(exchange) {
            if (!LateInk.accepts(pending, prediction, { it.first }) {
                    full || (it.left >= rect.left && it.top >= rect.top &&
                        it.right <= rect.right && it.bottom <= rect.bottom)
                }) return previous
            for (i in pending.indices) fresh.add(pending[i])
            pending.clear()
            prediction
        }
        indexFresh(start)
        return tip
    }

    private fun paintFrame(
        canvas: Canvas, whole: Boolean, ahead: Segment? = takeFrame(), granted: Rect? = null,
    ) {
        if (whole) {
            canvas.drawColor(0, PorterDuff.Mode.CLEAR)
            for (s in strokeSegments) drawSegment(canvas, s)
        } else {
            if (dirty.isEmpty) return
            canvas.save()
            canvas.clipRect(dirty)
            canvas.drawColor(0, PorterDuff.Mode.CLEAR)
            for (i in blocks.indices) {
                if (!RectF.intersects(blocks[i], dirty)) continue
                val start = i * blockSize
                for (j in start until min(start + blockSize, strokeSegments.size)) {
                    val s = strokeSegments[j]
                    if (dirty.intersects(s.left, s.top, s.right, s.bottom)) drawSegment(canvas, s)
                }
            }
            canvas.restore()
        }
        if (ahead != null) drawSegment(canvas, ahead)
        drawnPrediction = ahead

        // On a software surface, replaying a dense patch can itself take a
        // pen interval. Append one last complete, real-only batch before
        // posting. The background and older segments are already restored.
        if (granted != null && ahead == null && fresh.lastOrNull()?.natural == true) {
            val start = fresh.size
            catchUp(null, whole, granted)
            for (i in start until fresh.size) drawSegment(canvas, fresh[i])
        }

        if (!measuring) return
        val posted = SystemClock.uptimeMillis()
        synchronized(delays) {
            for (s in fresh) {
                if (delays.size >= 20000) break
                delays.add((posted - s.at).coerceAtLeast(0))
            }
            if (ahead != null) {
                predictedFrames++
                maxLeadPx = max(maxLeadPx, hypot(ahead.x1 - ahead.x0, ahead.y1 - ahead.y0))
            }
        }
    }

    private fun drawSegment(canvas: Canvas, s: Segment) =
        drawSegment(canvas, s.x0, s.y0, s.r0, s.x1, s.y1, s.r1, s.color)

    private fun drawSegment(
        canvas: Canvas,
        x0: Float, y0: Float, r0: Float,
        x1: Float, y1: Float, r1: Float,
        color: Int,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && canvas.isHardwareAccelerated && capsuleShader != null) {
            drawShaderCapsule(canvas, x0, y0, r0, x1, y1, r1, color)
            return
        }
        paint.color = color
        canvas.drawCircle(x1, y1, r1, paint)
        val dx = x1 - x0
        val dy = y1 - y0
        val length = hypot(dx, dy)
        if (length < 0.01f) return
        val nx = -dy / length
        val ny = dx / length
        path.rewind()
        path.moveTo(x0 + nx * r0, y0 + ny * r0)
        path.lineTo(x1 + nx * r1, y1 + ny * r1)
        path.lineTo(x1 - nx * r1, y1 - ny * r1)
        path.lineTo(x0 - nx * r0, y0 - ny * r0)
        path.close()
        canvas.drawPath(path, paint)
        canvas.drawCircle(x0, y0, r0, paint)
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun drawShaderCapsule(
        canvas: Canvas,
        x0: Float,
        y0: Float,
        r0: Float,
        x1: Float,
        y1: Float,
        r1: Float,
        color: Int,
    ) {
        val shader = capsuleShader ?: return
        shader.setFloatUniform("uStart", x0, y0)
        shader.setFloatUniform("uEnd", x1, y1)
        shader.setFloatUniform("uRadiusStart", r0)
        shader.setFloatUniform("uRadiusEnd", r1)
        shader.setFloatUniform(
            "uColor",
            ((color shr 16) and 0xff) / 255f,
            ((color shr 8) and 0xff) / 255f,
            (color and 0xff) / 255f,
            ((color ushr 24) and 0xff) / 255f,
        )
        paint.shader = shader
        val pad = max(r0, r1) + 1f
        canvas.drawRect(
            min(x0, x1) - pad,
            min(y0, y1) - pad,
            max(x0, x1) + pad,
            max(y0, y1) + pad,
            paint,
        )
        paint.shader = null
    }

    // -- front buffer ---------------------------------------------------------

    @RequiresApi(Build.VERSION_CODES.Q)
    private inner class FrontBackend : Backend, LowLatencyCanvasView.Callback {
        private val canvasView = LowLatencyCanvasView(activity).also { it.setRenderCallback(this) }
        override val view: View get() = canvasView
        override val frontBuffer = true

        override fun onRedrawRequested(canvas: Canvas, width: Int, height: Int) {
            paintFrame(canvas, whole = true)
        }

        override fun onDrawFrontBufferedLayer(canvas: Canvas, width: Int, height: Int) {
            frontDraws.incrementAndGet()
            paintFrame(canvas, whole = false)
        }

        override fun requestDraw(paceMove: Boolean) {
            frontRequests.incrementAndGet()
            canvasView.renderFrontBufferedLayer()
        }

        override fun clear() = canvasView.clear()

        override fun onDrawThread(block: () -> Unit) = canvasView.execute { block() }

        override fun release() {
            canvasView.setRenderCallback(null)
            canvasView.cancel()
        }
    }

    // -- plain surface ----------------------------------------------------------

    private inner class SurfaceBackend : Backend, SurfaceHolder.Callback {
        private val surfaceView = SurfaceView(activity)
        override val view: View get() = surfaceView
        override val frontBuffer = false

        @Volatile private var ready = false
        private val thread = HandlerThread("ink-overlay", android.os.Process.THREAD_PRIORITY_DISPLAY)
            .apply { start() }
        private val handler = Handler(thread.looper)
        // Choreographer belongs to this looper. No dependency on a Flutter
        // frame or a hard-coded refresh rate. If a vsync goes missing, flush
        // once and remove the stale callback.
        private val clock by lazy { Choreographer.getInstance() }
        private val timeout = Runnable { flushTimeout() }
        private val tick = Choreographer.FrameCallback { onTick() }
        private val pacer = InkPacer(
            schedule = {
                clock.postFrameCallback(tick)
                handler.postDelayed(timeout, 24L)
            },
            cancel = {
                clock.removeFrameCallback(tick)
                handler.removeCallbacks(timeout)
            },
            draw = ::drawSurface,
        )
        private val move = Runnable {
            // A previous draw may already have absorbed this wakeup's data.
            if (synchronized(exchange) { pending.isNotEmpty() }) pacer.request(true)
        }
        private val immediate = Runnable { pacer.request(false) }

        private fun onTick() {
            handler.removeCallbacks(timeout)
            pacer.frame()
        }

        private fun flushTimeout() {
            pacer.request(false)
        }

        init {
            surfaceView.setZOrderOnTop(true)
            surfaceView.holder.setFormat(PixelFormat.TRANSLUCENT)
            surfaceView.holder.addCallback(this)
        }

        override fun surfaceCreated(holder: SurfaceHolder) {
            ready = true
            onLayerReady()
            handler.post {
                wipe()
                if (synchronized(exchange) { pending.isNotEmpty() }) pacer.request(false)
            }
        }

        override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            ready = true
            handler.post { wipe() }
        }

        override fun surfaceDestroyed(holder: SurfaceHolder) {
            ready = false
            handler.post { pacer.reset() }
        }

        override fun requestDraw(paceMove: Boolean) {
            handler.post(if (paceMove) move else immediate)
        }

        override fun clear() {
            handler.post {
                pacer.reset()
                wipe()
            }
        }

        override fun onDrawThread(block: () -> Unit) {
            handler.post { block() }
        }

        override fun release() {
            ready = false
            handler.post { pacer.reset() }
            thread.quitSafely()
        }

        private fun wipe() {
            redrawAll = true
            if (!ready) return
            val holder = surfaceView.holder
            val canvas = (try { holder.lockCanvas() } catch (_: Throwable) { null }) ?: return
            try {
                canvas.drawColor(0, PorterDuff.Mode.CLEAR)
                // Whatever of the stroke is still being written.
                for (s in strokeSegments) drawSegment(canvas, s)
            } finally {
                holder.unlockCanvasAndPost(canvas)
            }
        }

        private val damage = Rect()
        private var redrawAll = true

        private fun drawSurface(paced: Boolean) {
            if (!ready) return
            val holder = surfaceView.holder
            val ahead = takeFrame()
            if (dirty.isEmpty) return
            // A dirty lock preserves pixels outside its returned rectangle.
            // Android may enlarge it, including to the entire surface.
            val full = redrawAll || fresh.any { it.first }
            dirty.roundOut(damage)
            // Reserve space for about one refresh of new motion. These pixels
            // are repainted only after the holder has granted the rectangle.
            if (!full) damage.inset(-LateInk.MARGIN_PX, -LateInk.MARGIN_PX)
            val beforeLock = if (measuring) System.nanoTime() else 0L
            val canvas = try {
                if (full) holder.lockCanvas() else holder.lockCanvas(damage)
            } catch (_: Throwable) {
                null
            }
            if (canvas == null) {
                redrawAll = true
                return
            }
            val locked = if (beforeLock != 0L) System.nanoTime() else 0L
            val countBeforeLock = fresh.size
            val countBeforePaint: Int
            try {
                val latest = catchUp(ahead, full, damage)
                countBeforePaint = fresh.size
                if (!full) dirty.set(damage)
                paintFrame(canvas, whole = full, ahead = latest, granted = damage)
                redrawAll = false
            } finally {
                holder.unlockCanvasAndPost(canvas)
            }
            if (locked != 0L && measuring) {
                val posted = System.nanoTime()
                synchronized(delays) {
                    if (measuring && lockNs.size < 20000) {
                        if (paced) pacedFrames++
                        lockNs.add(locked - beforeLock)
                        drawPostNs.add(posted - locked)
                        lateSamples += countBeforePaint - countBeforeLock
                        duringPaint += fresh.size - countBeforePaint
                        fresh.lastOrNull()?.let {
                            newestMs.add((SystemClock.uptimeMillis() - it.at).coerceAtLeast(0))
                        }
                    }
                }
            }
        }
    }

    // -- latency report ---------------------------------------------------------

    /// How long each drawn point took from the pen's event to the picture
    /// being handed to the screen (milliseconds), for the latency report.
    private val delays = ArrayList<Long>()
    private val lockNs = ArrayList<Long>()
    private val drawPostNs = ArrayList<Long>()
    private val newestMs = ArrayList<Long>()
    private var pacedFrames = 0
    private var duringPaint = 0
    private var lateSamples = 0
    private var predictedFrames = 0
    private var maxLeadPx = 0f

    fun resetStats() {
        synchronized(delays) {
            delays.clear()
            lockNs.clear()
            drawPostNs.clear()
            newestMs.clear()
            pacedFrames = 0
            duringPaint = 0
            lateSamples = 0
            predictedFrames = 0
            maxLeadPx = 0f
            secondaryStarts = 0
            naturalStrokes = 0
            measuring = true
        }
    }

    /// Count, median, 95th percentile and worst of those delays, how it was
    /// drawn (frontBuffer 1 or 0) and how many pictures had a guessed piece,
    /// or null if nothing was drawn since the last reset.
    fun stats(): Map<String, Any>? {
        val sorted: List<Long>
        val predicted: Int
        val longestTip: Float
        val waits: List<Long>
        val draws: List<Long>
        val tips: List<Long>
        synchronized(delays) {
            measuring = false
            sorted = delays.sorted()
            waits = lockNs.sorted()
            draws = drawPostNs.sorted()
            tips = newestMs.sorted()
            predicted = predictedFrames
            longestTip = maxLeadPx
        }
        if (sorted.isEmpty()) return null
        fun at(p: Int) = sorted[((sorted.size - 1) * p / 100)].toDouble()
        return mapOf(
            "count" to sorted.size,
            "surfaceFrames" to waits.size,
            "pacedFrames" to pacedFrames,
            "duringPaint" to duringPaint,
            "lateSamples" to lateSamples,
            "tipFrames" to tips.size,
            "tip50" to if (tips.isEmpty()) 0.0 else tips[(tips.size - 1) / 2].toDouble(),
            "tip95" to if (tips.isEmpty()) 0.0 else tips[(tips.size - 1) * 95 / 100].toDouble(),
            "lock95" to if (waits.isEmpty()) 0.0 else waits[(waits.size - 1) * 95 / 100] / 1e6,
            "drawPost95" to if (draws.isEmpty()) 0.0 else draws[(draws.size - 1) * 95 / 100] / 1e6,
            "secondaryStarts" to secondaryStarts,
            "naturalStrokes" to naturalStrokes,
            "p50" to at(50),
            "p95" to at(95),
            "max" to sorted.last().toDouble(),
            "frontBuffer" to if (backend?.frontBuffer == true) 1.0 else 0.0,
            "frontUnsupported" to if (frontUnsupported) 1.0 else 0.0,
            "predictedFrames" to predicted.toDouble(),
            "maxLeadPx" to longestTip.toDouble(),
        )
    }
}
