package com.trungtn87.zmini.station

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UnlockRuleTest {
    @Test fun swipesOnlyANonSecureLockScreen() {
        // Không đòi thấy cửa sổ app: Android thường ẩn nó sau màn hình khóa.
        assertTrue(swipeUnlockAllowed(locked = true, secure = false))
        assertFalse(swipeUnlockAllowed(locked = true, secure = true))
        assertFalse(swipeUnlockAllowed(locked = false, secure = false))
    }

    @Test fun reportsUnverifiedLockWhenSwipeFailsOrScreenStaysLocked() {
        assertNull(unlockResult(null, stillLocked = false))
        assertEquals("UNVERIFIED_LOCK", unlockResult(null, stillLocked = true))
        assertEquals("UNVERIFIED_LOCK", unlockResult("FAILED", stillLocked = false))
        assertEquals("UNVERIFIED_LOCK", unlockResult("OTHER_APP", stillLocked = true))
    }
}
