package com.adilhanney.saber

/** Drops a key press that arrives within [windowMs] of the last accepted one. */
class DuplicateKeyFilter(private val windowMs: Long = 250) {
    private var lastAccepted: Long? = null

    fun accept(timeMs: Long): Boolean {
        val last = lastAccepted
        if (last != null && timeMs - last < windowMs) return false
        lastAccepted = timeMs
        return true
    }
}
