package dev.recepteksi.rough_location

import android.annotation.SuppressLint
import android.content.Context
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper

/**
 * One approximate position (the permission is checked by the caller), from Android's own
 * LocationManager, so without Google Play services. A recent last position answers at once; else
 * every enabled provider is asked for a fresh one, the first wins, at most [TIMEOUT_MS].
 *
 * Answers once, on the main thread: "found" with lat and lon, "off" (location is switched off in
 * the settings) or "unavailable".
 */
internal object Locator {
    private const val TIMEOUT_MS = 20_000L
    private const val FRESH_MS = 30 * 60_000L

    /** The device has a location service at all (most phones and tablets, few TVs). */
    fun available(c: Context): Boolean =
        c.packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_LOCATION) &&
            c.getSystemService(LocationManager::class.java)?.allProviders
                ?.any { it != LocationManager.PASSIVE_PROVIDER } == true

    @SuppressLint("MissingPermission")
    fun locate(c: Context, answer: (Map<String, Any>) -> Unit) {
        val lm = c.getSystemService(LocationManager::class.java)
        if (lm == null) return answer(mapOf("result" to "unavailable"))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && !lm.isLocationEnabled) {
            return answer(mapOf("result" to "off"))
        }
        val providers = lm.getProviders(true).filter { it != LocationManager.PASSIVE_PROVIDER }
        val now = System.currentTimeMillis()
        val recent = lm.getProviders(true)
            .mapNotNull { p -> attempt("the last position of $p", null) { lm.getLastKnownLocation(p) } }
            .filter { now - it.time < FRESH_MS }
            .maxByOrNull { it.time }
        if (recent != null) return answer(found(recent))
        val asked = listOf(LocationManager.NETWORK_PROVIDER, "fused", LocationManager.GPS_PROVIDER)
            .filter { it in providers }
        if (asked.isEmpty()) return answer(mapOf("result" to if (providers.isEmpty()) "off" else "unavailable"))

        // Every enabled provider at once; the first fix wins (which one answers differs per phone).
        val main = Handler(Looper.getMainLooper())
        var done = false
        var empty = 0
        val stops = mutableListOf<() -> Unit>()
        fun once(r: Map<String, Any>) {
            if (done) return
            done = true
            stops.forEach { it() }
            answer(r)
        }
        fun nothing() {
            if (++empty == asked.size) once(mapOf("result" to "unavailable"))
        }
        for (provider in asked) {
            val refused = attempt("asking $provider", true) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    val cancel = CancellationSignal()
                    stops += { cancel.cancel() }
                    lm.getCurrentLocation(provider, cancel, c.mainExecutor) { l ->
                        if (l == null) nothing() else once(found(l))
                    }
                } else {
                    val listener = object : LocationListener {
                        override fun onLocationChanged(l: Location) = once(found(l))
                        @Deprecated("Deprecated in Java")
                        override fun onStatusChanged(p: String?, s: Int, e: android.os.Bundle?) {}
                        override fun onProviderEnabled(p: String) {}
                        override fun onProviderDisabled(p: String) {}
                    }
                    stops += { lm.removeUpdates(listener) }
                    @Suppress("DEPRECATION")
                    lm.requestSingleUpdate(provider, listener, Looper.getMainLooper())
                }
                false
            }
            if (refused) nothing()
        }
        main.postDelayed({ once(mapOf("result" to "unavailable")) }, TIMEOUT_MS)
    }

    private fun found(l: Location): Map<String, Any> =
        mapOf("result" to "found", "lat" to l.latitude, "lon" to l.longitude)
}
