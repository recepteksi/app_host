package dev.recepteksi.app_host

import android.app.ActivityManager
import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.content.res.Resources
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.provider.Settings

/** Facts about the device. */
internal object Device {
    private const val LOW_RAM = 2L * 1024 * 1024 * 1024

    fun info(c: Context): Map<String, Any> = mapOf(
        "version" to c.packageManager.getPackageInfo(c.packageName, 0).versionName.orEmpty(),
        "id" to c.packageName,
        "tv" to isTv(c),
        "lowRam" to lowRam(c),
        "sleepMs" to sleepMs(c),
        "keepScreenOn" to KeepScreenOn.on(c),
    )

    /**
     * Android TV / Google TV, or a TV firmware with leanback and no touchscreen. Some phone
     * firmwares declare leanback too; a touchscreen tells them apart.
     */
    fun isTv(c: Context): Boolean {
        val pm = c.packageManager
        return c.getSystemService(UiModeManager::class.java)?.currentModeType ==
            Configuration.UI_MODE_TYPE_TELEVISION ||
            (pm.hasSystemFeature(PackageManager.FEATURE_LEANBACK) &&
                !pm.hasSystemFeature(PackageManager.FEATURE_TOUCHSCREEN))
    }

    /** Android's own flag, or under 2 GB. */
    private fun lowRam(c: Context): Boolean {
        val am = c.getSystemService(ActivityManager::class.java) ?: return false
        val info = ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }
        return am.isLowRamDevice || info.totalMem < LOW_RAM
    }

    /**
     * The "turn off when the remote is not used" timer of Android 11+ TVs, 0 without one. It works
     * even while an app keeps the screen on.
     */
    private fun sleepMs(c: Context): Long = try {
        val res = Resources.getSystem()
        val id = res.getIdentifier("config_attentiveTimeout", "integer", "android")
        val factory = if (id == 0) -1L else res.getInteger(id).toLong()
        Settings.Secure.getLong(c.contentResolver, "attentive_timeout", factory).coerceAtLeast(0L)
    } catch (_: Exception) {
        0L
    }

    /** True when it cannot be told: let the request itself find out. */
    fun online(c: Context): Boolean = try {
        val cm = c.getSystemService(ConnectivityManager::class.java)
        cm.getNetworkCapabilities(cm.activeNetwork)
            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
    } catch (_: Exception) {
        true
    }
}
