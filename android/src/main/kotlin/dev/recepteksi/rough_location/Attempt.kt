package dev.recepteksi.rough_location

import android.util.Log

/** Does [work]. When the system refuses, the log says what and why, and the answer is [otherwise]. */
internal fun <T> attempt(what: String, otherwise: T, work: () -> T): T = try {
    work()
} catch (e: Exception) {
    Log.w("rough_location", "$what: $e")
    otherwise
}
