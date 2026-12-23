package dev.recepteksi.app_host

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.view.WindowManager

/**
 * The screen neither dims nor sleeps while the app is seen. Kept over restarts and put on the
 * window before the first frame. Until it is chosen, the app's manifest decides (README).
 */
internal object KeepScreenOn {
    private const val PREFS = "app_host"
    private const val KEY = "keepScreenOn"
    private const val META = "dev.recepteksi.app_host.KEEP_SCREEN_ON"

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun on(c: Context): Boolean {
        val p = prefs(c)
        if (p.contains(KEY)) return p.getBoolean(KEY, false)
        imported(c)?.let { return it }
        return when (meta(c, META)) {
            "true" -> true
            "tv" -> Device.isTv(c)
            else -> false
        }
    }

    fun set(c: Context, on: Boolean) = prefs(c).edit().putBoolean(KEY, on).apply()

    fun apply(a: Activity) {
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (on(a)) a.window.addFlags(flag) else a.window.clearFlags(flag)
    }

    /** The app's own setting from before it used this plugin, "file/key". */
    private fun imported(c: Context): Boolean? {
        val (file, key) = meta(c, "$META.IMPORT")?.split("/")?.takeIf { it.size == 2 } ?: return null
        return c.getSharedPreferences(file, Context.MODE_PRIVATE).all[key] as? Boolean
    }

    /** aapt stores "true" as a boolean, so not getString. */
    @Suppress("DEPRECATION")
    private fun meta(c: Context, name: String): String? = try {
        c.packageManager.getApplicationInfo(c.packageName, PackageManager.GET_META_DATA)
            .metaData?.get(name)?.toString()
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }
}
