package com.hoilai.mm.music

import org.junit.Assert.*
import org.junit.Test

class StartupWorkGateTest {
    @Test fun defersWorkUntilFirstFrameAndReleasesOnlyOnce() {
        val gate = StartupWorkGate<String>()
        val events = mutableListOf<String>()
        assertTrue(gate.defer("audio") { events.add("connected") })
        assertTrue(events.isEmpty())
        gate.release()
        gate.release()
        assertEquals(listOf("connected"), events)
        assertFalse(gate.defer("next") { error("caller must run normal binding") })
    }

    @Test fun cancellationBeforeFirstFrameNeverBindsAClosedConnection() {
        val gate = StartupWorkGate<String>()
        assertTrue(gate.defer("audio") { error("cancelled work ran") })
        assertTrue(gate.cancel("audio"))
        assertFalse(gate.cancel("audio"))
        gate.release()
    }

    @Test fun releaseClearsPendingWorkBeforeInvokingCallbacks() {
        val gate = StartupWorkGate<String>()
        gate.defer("audio") {
            assertFalse(gate.cancel("audio"))
            assertFalse(gate.defer("nested") { error("must not defer after release") })
        }
        gate.release()
    }
}
