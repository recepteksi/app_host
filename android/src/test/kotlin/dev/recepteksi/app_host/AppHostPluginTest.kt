package dev.recepteksi.app_host

import android.app.Activity
import android.app.ActivityManager
import android.app.Application
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.provider.Settings
import android.view.WindowManager
import io.flutter.plugin.common.PluginRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowNetworkCapabilities

/** The answers Dart gets. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 26, 27, 28, 29, 30, 31, 33, 34, 35, 36], application = Application::class)
class AppHostPluginTest {
    private val app: Application get() = RuntimeEnvironment.getApplication()
    private val plugin = AppHostPlugin()
    private val dart by lazy { FlutterSide(app, plugin) }

    private fun screen(intent: Intent? = null): Activity =
        Robolectric.buildActivity(Activity::class.java, intent).setup().get()

    private fun link(url: String) = Intent(Intent.ACTION_VIEW, Uri.parse(url))

    private fun Activity.held() =
        window.attributes.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON != 0

    @Test
    fun `the app and the device`() {
        shadowOf(app.packageManager).getInternalMutablePackageInfo(app.packageName).versionName = "1.2.3"
        shadowOf(app.getSystemService(ActivityManager::class.java)).setIsLowRamDevice(true)
        val info = dart.call("info") as Map<*, *>
        assertEquals("1.2.3" to app.packageName, info["version"] to info["id"])
        assertEquals(false to true, info["tv"] to info["lowRam"])
        assertEquals(false, info["keepScreenOn"])
        assertEquals(app.filesDir.absolutePath, dart.call("filesDir"))
        assertEquals(FlutterSide.NOTHING, dart.call("sing"))
    }

    @Test
    fun `a device with enough memory is not called a small one`() {
        shadowOf(app.getSystemService(ActivityManager::class.java)).run {
            setIsLowRamDevice(false)
            setMemoryInfo(ActivityManager.MemoryInfo().apply { totalMem = 4L shl 30 })
        }
        assertEquals(false, (dart.call("info") as Map<*, *>)["lowRam"])
    }

    @Test
    fun `online with an internet connection only`() {
        val manager = app.getSystemService(ConnectivityManager::class.java)
        val abilities = ShadowNetworkCapabilities.newInstance()
        shadowOf(manager).setNetworkCapabilities(manager.activeNetwork, abilities)
        assertEquals(false, dart.call("online"))
        shadowOf(abilities).addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        assertEquals(true, dart.call("online"))
        shadowOf(manager).setDefaultNetworkActive(false)
        shadowOf(manager).setActiveNetworkInfo(null)
        assertEquals("no network at all", false, dart.call("online"))
    }

    @Test
    fun `the screen is held at once, and by the next start`() {
        dart.call("setKeepScreenOn", true) // no screen yet
        val a = screen()
        plugin.onAttachedToActivity(dart.on(a))
        assertTrue(a.held())
        dart.call("setKeepScreenOn", false)
        assertFalse(a.held())
        dart.call("setKeepScreenOn", true)
        assertTrue(a.held())
        assertEquals(true, (dart.call("info") as Map<*, *>)["keepScreenOn"])
    }

    @Test
    fun `the link that opened the app is given once, also over a turn of the phone`() {
        val a = screen(link("app://first"))
        plugin.onAttachedToActivity(dart.on(a))
        assertEquals("app://first", dart.call("takeLink"))
        plugin.onDetachedFromActivityForConfigChanges()
        assertTrue(dart.listeners.isEmpty())
        plugin.onReattachedToActivityForConfigChanges(dart.on(a))
        assertNull("already taken", dart.call("takeLink"))
        val listener = dart.listeners.single() as PluginRegistry.NewIntentListener
        assertFalse("others may want it too", listener.onNewIntent(link("app://second")))
        listener.onNewIntent(Intent(Intent.ACTION_MAIN))
        listener.onNewIntent(Intent(Intent.ACTION_VIEW))
        assertEquals("app://second", dart.call("takeLink"))
        plugin.onDetachedFromActivity()
        plugin.onDetachedFromActivity()
    }

    @Test
    fun `an app opened without an intent has no link`() {
        val a = screen().apply { intent = null }
        plugin.onAttachedToActivity(dart.on(a))
        assertNull(dart.call("takeLink"))
    }

    private fun opened(): Intent? = shadowOf(app).nextStartedActivity

    @Test
    fun `settings and links open, with a screen or without`() {
        assertEquals(true, dart.call("openSettings", "all"))
        assertEquals(Settings.ACTION_SETTINGS, opened()!!.action)
        plugin.onAttachedToActivity(dart.on(screen()))
        assertEquals(true, dart.call("openSettings", "date"))
        assertEquals(Settings.ACTION_DATE_SETTINGS, opened()!!.action)
        assertEquals(true, dart.call("openUrl", "https://example.com/?a=1&b=2"))
        assertEquals("https://example.com/?a=1&b=2", opened()!!.dataString)
    }

    @Test
    fun `nothing there to open them is an honest no`() {
        shadowOf(app).checkActivities(true)
        assertEquals(false, dart.call("openSettings", "date"))
        assertEquals(false, dart.call("openUrl", "nobody://knows"))
    }

    @Test
    fun `a system without the asked service answers all the same`() {
        val bare = object : android.content.ContextWrapper(app) {
            override fun getSystemService(name: String): Any? =
                if (name == Context.CONNECTIVITY_SERVICE || name == Context.ACTIVITY_SERVICE ||
                    name == Context.UI_MODE_SERVICE
                ) null else super.getSystemService(name)
        }
        assertTrue("let the request itself find out", Device.online(bare))
        assertFalse(Device.isTv(bare))
        assertEquals(false, Device.info(bare)["lowRam"])
    }

    @Test
    fun `after the engine is gone nothing listens`() {
        dart.call("info")
        plugin.onDetachedFromEngine(dart.binding)
        assertNull(dart.handler)
    }
}
