package com.hoilai.mm.music

/** Main-thread work that must not compete with the first visible frame. */
internal class StartupWorkGate<K> {
    private var released = false
    private val pending = linkedMapOf<K, () -> Unit>()

    fun defer(key: K, work: () -> Unit): Boolean {
        if (released) return false
        pending[key] = work
        return true
    }

    fun cancel(key: K): Boolean = pending.remove(key) != null

    fun release() {
        if (released) return
        released = true
        val work = pending.values.toList()
        pending.clear()
        work.forEach { it() }
    }
}
