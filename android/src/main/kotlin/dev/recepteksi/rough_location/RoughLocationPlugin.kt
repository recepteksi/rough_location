package dev.recepteksi.rough_location

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/** The channel to Dart, and the permission question. */
class RoughLocationPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {
    private lateinit var channel: MethodChannel
    private lateinit var app: Context
    private var binding: ActivityPluginBinding? = null

    /** A call waiting for the permission dialog. */
    private var waiting: MethodChannel.Result? = null

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        app = b.applicationContext
        channel = MethodChannel(b.binaryMessenger, "rough_location")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) =
        channel.setMethodCallHandler(null)

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        binding = b
        b.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        binding?.removeRequestPermissionsResultListener(this)
        binding = null
        deny() // The dialog went with the activity.
    }

    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) =
        onAttachedToActivity(b)

    override fun onDetachedFromActivityForConfigChanges() {
        binding?.removeRequestPermissionsResultListener(this)
        binding = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "available" -> result.success(Locator.available(app))
            "find" -> find(result)
            else -> result.notImplemented()
        }
    }

    private fun find(result: MethodChannel.Result) {
        if (app.checkSelfPermission(PERMISSION) == PackageManager.PERMISSION_GRANTED) {
            Locator.locate(app) { result.success(it) }
            return
        }
        deny() // An older question is answered by the newer one.
        val a = binding?.activity ?: return result.success(DENIED)
        waiting = result
        a.requestPermissions(arrayOf(PERMISSION), REQUEST)
    }

    private fun deny() {
        waiting?.success(DENIED)
        waiting = null
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST) return false
        val result = waiting ?: return true
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            waiting = null
            Locator.locate(app) { result.success(it) }
        } else {
            deny()
        }
        return true
    }

    private companion object {
        const val PERMISSION = Manifest.permission.ACCESS_COARSE_LOCATION
        const val REQUEST = 7501
        val DENIED = mapOf("result" to "denied")
    }
}
