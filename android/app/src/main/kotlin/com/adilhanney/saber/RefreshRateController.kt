package com.adilhanney.saber

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Window

/**
 * Asks for the fastest refresh rate while the screen is being used,
 * and for about 60 Hz once it hasn't been touched for a while, to save battery.
 *
 * Apps otherwise may stay at 60 Hz on high-refresh displays.
 */
class RefreshRateController(private val window: Window) {
    private val handler = Handler(Looper.getMainLooper())
    private val idleCheck = Runnable { checkIdle() }
    private var lastInput = 0L
    private var checkScheduled = false
    private var resumed = false

    private var fastModeId = 0
    private var idleModeId = 0

    /** Whether to slow down at all. */
    var slowWhenIdle = false
        set(value) {
            field = value
            if (resumed) onInput()
        }

    fun onResume() {
        resumed = true
        findModes()
        onInput()
    }

    fun onPause() {
        resumed = false
        handler.removeCallbacks(idleCheck)
        checkScheduled = false
    }

    /** Called for every touch, hover and key event, so this must stay cheap. */
    fun onInput() {
        if (!resumed) return
        lastInput = SystemClock.uptimeMillis()
        request(fastModeId)
        if (slowWhenIdle && !checkScheduled) scheduleCheck(IDLE_DELAY_MS)
    }

    private fun scheduleCheck(delay: Long) {
        checkScheduled = true
        handler.postDelayed(idleCheck, delay)
    }

    private fun checkIdle() {
        checkScheduled = false
        if (!slowWhenIdle) return
        val remaining = lastInput + IDLE_DELAY_MS - SystemClock.uptimeMillis()
        if (remaining > 0) scheduleCheck(remaining) else request(idleModeId)
    }

    private fun findModes() {
        @Suppress("DEPRECATION")
        val display = window.windowManager.defaultDisplay
        val current = display.mode
        val modes = display.supportedModes.filter {
            it.physicalWidth == current.physicalWidth &&
                it.physicalHeight == current.physicalHeight
        }
        fastModeId = modes.maxByOrNull { it.refreshRate }?.modeId ?: 0
        idleModeId = modes.filter { it.refreshRate >= MIN_IDLE_RATE }
            .minByOrNull { it.refreshRate }?.modeId ?: fastModeId
    }

    private fun request(modeId: Int) {
        val params = window.attributes
        if (modeId == 0 || params.preferredDisplayModeId == modeId) return
        params.preferredDisplayModeId = modeId
        window.attributes = params
    }

    companion object {
        /** Long enough for a fling to end and for a pause between words. */
        private const val IDLE_DELAY_MS = 6000L

        /** Below 60 Hz (often reported as 59.9), the first stroke would lag. */
        private const val MIN_IDLE_RATE = 59f
    }
}
