package dev.recepteksi.rough_location

import org.mockito.Mockito.`when`
import org.mockito.Mockito.spy
import org.mockito.Mockito.mock
import org.mockito.Mockito.doThrow
import org.mockito.ArgumentMatchers.eq
import org.mockito.ArgumentMatchers.any
import android.content.ContextWrapper
import android.app.Application
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.SystemClock
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowLooper
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration
import java.util.concurrent.TimeUnit

/** Android 7 (oldest supported), 9, 11 and 14, on the computer. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 26, 27, 28, 29, 30, 31, 33, 34, 35, 36], application = Application::class)
class LocatorTest {
    private val app: Application get() = RuntimeEnvironment.getApplication()
    private val manager get() = app.getSystemService(LocationManager::class.java)
    private val shadow get() = shadowOf(manager)
    private val answers = mutableListOf<Map<String, Any>>()
    private val net = LocationManager.NETWORK_PROVIDER

    @Before
    fun aPhone() {
        ShadowSystemClock.advanceBy(Duration.ofHours(5)) // switched on five hours ago
        shadowOf(app).grantPermissions(android.Manifest.permission.ACCESS_COARSE_LOCATION)
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_LOCATION, true)
        for (p in manager.allProviders) shadow.setProviderEnabled(p, false)
        shadow.setProviderEnabled(net, true)
    }

    private fun at(lat: Double, age: Long = 0) = Location(net).apply {
        latitude = lat
        longitude = 29.0
        accuracy = 1000f
        time = System.currentTimeMillis() - age
        elapsedRealtimeNanos = SystemClock.elapsedRealtimeNanos() - age * 1_000_000
    }

    private fun find() = Locator.locate(app) { answers += it }

    private fun pass(ms: Long) = ShadowLooper.idleMainLooper(ms, TimeUnit.MILLISECONDS)

    @Test
    fun `a recent position answers at once`() {
        shadow.setLastKnownLocation(net, at(41.0, age = 60_000))
        find()
        assertEquals(listOf(mapOf("result" to "found", "lat" to 41.0, "lon" to 29.0)), answers)
    }

    @Test
    fun `an old position is not used, a fresh one is, once`() {
        shadow.setLastKnownLocation(net, at(10.0, age = 2 * 3_600_000))
        find()
        pass(100)
        assertTrue(answers.isEmpty())
        shadow.simulateLocation(at(41.0))
        pass(100)
        shadow.simulateLocation(at(42.0))
        pass(30_000)
        assertEquals(41.0, answers.single()["lat"])
    }

    @Test
    fun `no position in time is an answer too`() {
        find()
        pass(21_000)
        assertEquals("unavailable", answers.single()["result"])
    }

    @Test
    fun `location switched off is told apart`() {
        shadow.setProviderEnabled(net, false)
        if (android.os.Build.VERSION.SDK_INT >= 28) shadow.setLocationEnabled(false)
        find()
        assertEquals("off", answers.single()["result"])
    }

    @Test
    fun `a device without location says so`() {
        assertTrue(Locator.available(app))
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_LOCATION, false)
        assertFalse(Locator.available(app))
    }

    @Test
    fun `a provider switched off and on while waiting still answers, once`() {
        find()
        pass(100)
        shadow.setProviderEnabled(net, false)
        shadow.setProviderEnabled(net, true)
        // Before Android 10 the system tells this too, and an app without the method crashed.
        @Suppress("DEPRECATION")
        shadow.locationUpdateListeners.forEach { it.onStatusChanged(net, 2, null) }
        pass(100)
        shadow.simulateLocation(at(41.0))
        pass(30_000)
        assertEquals(1, answers.size)
    }

    @Test
    fun `a device that only listens to others has no location of its own`() {
        val c = object : ContextWrapper(app) {
            val passive = mock(LocationManager::class.java).also {
                `when`(it.allProviders).thenReturn(listOf(LocationManager.PASSIVE_PROVIDER))
            }
            override fun getSystemService(name: String): Any? =
                if (name == LOCATION_SERVICE) passive else super.getSystemService(name)
        }
        assertFalse(Locator.available(c))
    }

    @Test
    fun `one provider without a position does not end the wait for the others`() {
        shadow.setProviderEnabled(LocationManager.GPS_PROVIDER, true)
        val c = object : ContextWrapper(app) {
            val half = spy(manager)
            override fun getSystemService(name: String): Any? =
                if (name == LOCATION_SERVICE) half else super.getSystemService(name)
        }
        val broken = SecurityException("not this one")
        @Suppress("DEPRECATION")
        if (android.os.Build.VERSION.SDK_INT >= 30) {
            doThrow(broken).`when`(c.half).getCurrentLocation(eq(net), any(), any(), any())
        } else {
            doThrow(broken).`when`(c.half)
                .requestSingleUpdate(eq(net), any(android.location.LocationListener::class.java), any())
        }
        Locator.locate(c) { answers += it }
        pass(100)
        assertTrue("$answers", answers.isEmpty())
        pass(21_000)
        assertEquals("unavailable", answers.single()["result"])
    }
}
