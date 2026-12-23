package dev.recepteksi.app_host

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/** The channel to Dart, and the link that opened the app. */
class AppHostPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.NewIntentListener {
    private lateinit var channel: MethodChannel
    private lateinit var app: Context
    private var binding: ActivityPluginBinding? = null
    private var link: String? = null

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        app = b.applicationContext
        channel = MethodChannel(b.binaryMessenger, "app_host")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) =
        channel.setMethodCallHandler(null)

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        attach(b)
        keep(b.activity.intent)
    }

    // The same activity again: its link was already kept or taken.
    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) = attach(b)

    private fun attach(b: ActivityPluginBinding) {
        binding = b
        b.addOnNewIntentListener(this)
        KeepScreenOn.apply(b.activity)
    }

    override fun onDetachedFromActivity() {
        binding?.removeOnNewIntentListener(this)
        binding = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onNewIntent(intent: Intent): Boolean {
        keep(intent)
        return false
    }

    private fun keep(i: Intent?) {
        if (i?.action == Intent.ACTION_VIEW) link = i.dataString ?: link
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "filesDir" -> result.success(app.filesDir.absolutePath)
            "info" -> result.success(Device.info(app))
            "online" -> result.success(Device.online(app))
            "setKeepScreenOn" -> {
                KeepScreenOn.set(app, call.arguments == true)
                binding?.activity?.let { KeepScreenOn.apply(it) }
                result.success(null)
            }
            "takeLink" -> {
                result.success(link)
                link = null
            }
            "openSettings" -> result.success(
                (call.arguments == "date" && start(Intent(Settings.ACTION_DATE_SETTINGS))) ||
                    start(Intent(Settings.ACTION_SETTINGS)),
            )
            "openUrl" -> result.success(
                start(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String))),
            )
            else -> result.notImplemented()
        }
    }

    private fun start(i: Intent): Boolean = try {
        (binding?.activity ?: app).startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: Exception) {
        false
    }
}
