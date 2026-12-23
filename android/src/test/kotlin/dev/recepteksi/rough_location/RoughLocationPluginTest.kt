package dev.recepteksi.rough_location

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.ContextWrapper
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.SystemClock
import io.flutter.plugin.common.PluginRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.mockito.Mockito.mock
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLog
import org.robolectric.shadows.ShadowLooper

/** The answers Dart gets, and the permission question. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 26, 27, 28, 29, 30, 31, 33, 34, 35, 36], application = Application::class)
class RoughLocationPluginTest {
    private val app: Application get() = RuntimeEnvironment.getApplication()
    private val manager get() = app.getSystemService(LocationManager::class.java)
    private val coarse = Manifest.permission.ACCESS_COARSE_LOCATION
    private val plugin = RoughLocationPlugin()
    private val dart by lazy { FlutterSide(app, plugin) }
    private val screen: Activity by lazy { Robolectric.buildActivity(Activity::class.java).setup().get() }
    private val denied = mapOf("result" to "denied")

    @Before
    fun aPhoneThatKnowsWhereItIs() {
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_LOCATION, true)
        for (p in manager.allProviders) shadowOf(manager).setProviderEnabled(p, false)
        val net = LocationManager.NETWORK_PROVIDER
        shadowOf(manager).setProviderEnabled(net, true)
        shadowOf(app).grantPermissions(coarse)
        shadowOf(manager).setLastKnownLocation(net, Location(net).apply {
            latitude = 41.0
            longitude = 29.0
            accuracy = 1000f
            time = System.currentTimeMillis()
            elapsedRealtimeNanos = SystemClock.elapsedRealtimeNanos()
        })
        shadowOf(app).denyPermissions(coarse)
    }

    private fun attach() = plugin.onAttachedToActivity(dart.on(screen))

    private fun answer(result: Int?, code: Int = asked()) =
        (dart.listeners.single() as PluginRegistry.RequestPermissionsResultListener)
            .onRequestPermissionsResult(code, arrayOf(coarse), listOfNotNull(result).toIntArray())

    private fun asked() = shadowOf(screen).lastRequestedPermission.requestCode

    @Test
    fun `allowed before, it answers without a question`() {
        assertEquals(true, dart.call("available"))
        shadowOf(app).grantPermissions(coarse)
        assertEquals(41.0, (dart.call("find") as Map<*, *>)["lat"])
        assertEquals(FlutterSide.NOTHING, dart.call("sing"))
    }

    @Test
    fun `asked and allowed`() {
        attach()
        assertEquals(FlutterSide.LATER, dart.call("find"))
        assertEquals(listOf(coarse), shadowOf(screen).lastRequestedPermission.requestedPermissions.toList())
        assertFalse("another plugin's question", answer(PackageManager.PERMISSION_GRANTED, code = 1))
        shadowOf(app).grantPermissions(coarse)
        assertTrue(answer(PackageManager.PERMISSION_GRANTED))
        assertEquals(29.0, (dart.late.single() as Map<*, *>)["lon"])
        assertTrue("answered already", answer(PackageManager.PERMISSION_GRANTED))
        assertEquals(1, dart.late.size)
    }

    @Test
    fun `asked and refused, or the question was closed`() {
        attach()
        dart.call("find")
        answer(PackageManager.PERMISSION_DENIED)
        dart.call("find")
        answer(null)
        assertEquals(listOf(denied, denied), dart.late)
    }

    @Test
    fun `every call is answered, whatever happens to the question`() {
        assertEquals("no screen to ask on", denied, dart.call("find"))
        attach()
        dart.call("find")
        dart.call("find")
        assertEquals("a newer question answers the older one", listOf(denied), dart.late)
        plugin.onDetachedFromActivityForConfigChanges()
        assertEquals("the phone only turned", 1, dart.late.size)
        plugin.onReattachedToActivityForConfigChanges(dart.on(screen))
        plugin.onDetachedFromActivity()
        assertEquals("the question went with the screen", listOf(denied, denied), dart.late)
        plugin.onDetachedFromActivity()
        plugin.onDetachedFromActivityForConfigChanges()
        plugin.onDetachedFromEngine(dart.binding)
        assertNull(dart.handler)
    }

    private fun locate(service: Any?): Map<String, Any> {
        val answers = mutableListOf<Map<String, Any>>()
        Locator.locate(object : ContextWrapper(app) {
            override fun getSystemService(name: String): Any? =
                if (name == Context.LOCATION_SERVICE) service else super.getSystemService(name)
        }) { answers += it }
        ShadowLooper.idleMainLooper()
        return answers.single()
    }

    @Test
    fun `a device without the service says so`() {
        assertEquals("unavailable", locate(null)["result"])
    }

    /** Android's service when the permission was taken back this moment: every question throws. */
    private fun refusing(vararg providers: String): LocationManager = mock(LocationManager::class.java) {
        when (it.method.name) {
            "isLocationEnabled" -> true
            "getProviders", "getAllProviders" -> providers.toList()
            "removeUpdates" -> null
            else -> throw SecurityException("no permission")
        }
    }

    @Test
    fun `taken back between question and answer it is logged and answered`() {
        val r = locate(refusing(LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER))
        assertEquals("unavailable", r["result"])
        val said = ShadowLog.getLogsForTag("rough_location").map { it.msg }
        assertEquals("$said", 2, said.count { "asking" in it && "SecurityException" in it })
    }

    @Test
    fun `a device with only an odd provider has no position`() {
        assertEquals("unavailable", locate(refusing("beacons"))["result"])
        assertEquals("off", locate(refusing(LocationManager.PASSIVE_PROVIDER))["result"])
    }
}
