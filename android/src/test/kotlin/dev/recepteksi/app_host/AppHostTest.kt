package dev.recepteksi.app_host

import android.app.Activity
import android.app.Application
import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Android 7 (oldest supported), 11 and 14, on the computer. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 26, 27, 28, 29, 30, 31, 33, 34, 35, 36], application = Application::class)
class AppHostTest {
    private val app: Application get() = RuntimeEnvironment.getApplication()
    private val meta = "dev.recepteksi.app_host.KEEP_SCREEN_ON"

    private fun aTv(yes: Boolean) = shadowOf(app.getSystemService(UiModeManager::class.java))
        .setCurrentModeType(if (yes) Configuration.UI_MODE_TYPE_TELEVISION else Configuration.UI_MODE_TYPE_NORMAL)

    private fun wish(change: Bundle.() -> Unit) {
        shadowOf(app.packageManager).getInternalMutablePackageInfo(app.packageName).applicationInfo!!.run {
            metaData = (metaData ?: Bundle()).apply(change)
        }
    }

    private fun held(): Boolean {
        val a = Robolectric.buildActivity(Activity::class.java).setup().get()
        KeepScreenOn.apply(a)
        return a.window.attributes.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON != 0
    }

    @Test
    fun `the screen is the system's until the app or its manifest says else`() {
        assertFalse(held())
        KeepScreenOn.set(app, true)
        assertTrue(held())
        KeepScreenOn.set(app, false)
        assertFalse(held())
    }

    @Test
    fun `the manifest can ask for it, everywhere or on a TV`() {
        wish { putBoolean(meta, true) }
        assertTrue(held())
        wish { putString(meta, "tv") }
        aTv(false)
        assertFalse(held())
        aTv(true)
        assertTrue(held())
    }

    @Test
    fun `the app's old choice wins over the default, a new one over both`() {
        aTv(true)
        wish {
            putString(meta, "tv")
            putString("$meta.IMPORT", "board/keepScreenOn")
        }
        app.getSharedPreferences("board", Context.MODE_PRIVATE).edit().putBoolean("keepScreenOn", false).commit()
        assertFalse(held())
        KeepScreenOn.set(app, true)
        assertTrue(held())
    }

    @Test
    fun `a phone that declares leanback is still a phone`() {
        aTv(false)
        val pm = shadowOf(app.packageManager)
        pm.setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
        pm.setSystemFeature(PackageManager.FEATURE_TOUCHSCREEN, true)
        assertFalse(Device.isTv(app))
        pm.setSystemFeature(PackageManager.FEATURE_TOUCHSCREEN, false)
        assertTrue(Device.isTv(app))
    }

    @Test
    fun `the TV's own sleep timer is told, never is zero`() {
        Settings.Secure.putLong(app.contentResolver, "attentive_timeout", 14_400_000L)
        assertEquals(14_400_000L, Device.info(app)["sleepMs"])
        Settings.Secure.putLong(app.contentResolver, "attentive_timeout", -1L)
        assertEquals(0L, Device.info(app)["sleepMs"])
    }

    @Test
    fun `an old choice that is written wrong, or is no yes or no, does not count`() {
        val old = app.getSharedPreferences("board", Context.MODE_PRIVATE).edit()
        old.putString("words", "true").putBoolean("on", true).commit()
        for (import in listOf("board", "board/", "board/on/x", "board/words", "board/missing")) {
            wish {
                putBoolean(meta, false)
                putString("$meta.IMPORT", import)
            }
            assertFalse(import, held())
        }
        wish { putString("$meta.IMPORT", "board/on") }
        assertTrue(held())
    }
}
