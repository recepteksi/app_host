package dev.recepteksi.app_host

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLog

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class AttemptTest {
    @Test
    fun `an error is an answer, and never goes unnoticed`() {
        assertEquals(1, attempt("counting", 2) { 1 })
        assertTrue(ShadowLog.getLogsForTag("app_host").isEmpty())
        assertEquals(2, attempt("counting", 2) { throw SecurityException("no") })
        assertEquals(
            "counting: java.lang.SecurityException: no",
            ShadowLog.getLogsForTag("app_host").single().msg,
        )
    }
}
