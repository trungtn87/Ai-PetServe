package com.trungtn87.petserve.health

import org.junit.Assert.*
import org.junit.Test
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

class StepDataTest {
    // No real Health Connect calls. Both test callbacks complete synchronously.
    private fun read(granted: Boolean, revoked: Boolean = false, blocked: Boolean = false): Map<String, Any> {
        var allowed = granted
        var data: Map<String, Any>? = null
        suspend {
            StepData.readGranted({ allowed }) {
                check(granted)
                if (revoked) allowed = false
                if (blocked || revoked) throw SecurityException("sample 9182")
                listOf(mapOf("day" to "2026-12-25", "steps" to 9182L))
            }
        }.startCoroutine(Continuation(EmptyCoroutineContext) { data = it.getOrThrow() })
        return checkNotNull(data)
    }

    @Test fun missingPermissionNeverReads() = assertEquals(mapOf("state" to "denied"), read(false))
    @Test fun revokedWhileReading() = assertEquals(mapOf("state" to "denied"), read(true, revoked = true))
    @Test fun blockedWithPermission() = assertEquals(mapOf("state" to "foreground"), read(true, blocked = true))
    @Test fun allowedReturnsDays() = assertEquals("ok", read(true)["state"])
}
