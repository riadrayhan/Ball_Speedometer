package com.riad.ball_speedometer.bridge

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import androidx.annotation.MainThread
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat

/** Pure permission-state rules (JVM-tested). */
object PermissionLogic {
    const val GRANTED = "granted"
    const val DENIED = "denied"
    const val PERMANENTLY_DENIED = "permanentlyDenied"

    /** permanentlyDenied = asked before, not granted, and the system no longer offers a rationale. */
    fun status(granted: Boolean, askedBefore: Boolean, showRationale: Boolean): String = when {
        granted -> GRANTED
        askedBefore && !showRationale -> PERMANENTLY_DENIED
        else -> DENIED
    }

    /**
     * A first-ever request that came back denied while the system offered no rationale before or
     * after was dismissed (back / tap outside), not answered: Android 11+ only counts explicit
     * denials toward "don't ask again". Such a request should not count as "asked before".
     */
    fun looksDismissed(
        granted: Boolean,
        askedBefore: Boolean,
        rationaleBefore: Boolean,
        rationaleAfter: Boolean,
    ): Boolean = !granted && !askedBefore && !rationaleBefore && !rationaleAfter
}

/**
 * CAMERA runtime permission for the channel methods `cameraPermissionStatus` /
 * `requestCameraPermission`. Remembers in SharedPreferences whether the app has asked before, which
 * is what separates "denied" from "permanentlyDenied". Main thread only.
 */
class CameraPermission(private val activity: Activity) {
    private val prefs = activity.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val pending = mutableListOf<(String) -> Unit>()
    private var askedBeforeRequest = false
    private var rationaleBeforeRequest = false

    fun isGranted(): Boolean =
        ContextCompat.checkSelfPermission(activity, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    fun status(): String =
        PermissionLogic.status(isGranted(), prefs.getBoolean(KEY_ASKED, false), shouldShowRationale())

    /** Shows the system dialog (unless granted); [callback] gets the resulting status once. */
    @MainThread
    fun request(callback: (String) -> Unit) {
        if (isGranted()) {
            callback(PermissionLogic.GRANTED)
            return
        }
        pending += callback
        if (pending.size > 1) return // The dialog is already up; every caller gets its answer.
        askedBeforeRequest = prefs.getBoolean(KEY_ASKED, false)
        rationaleBeforeRequest = shouldShowRationale()
        prefs.edit().putBoolean(KEY_ASKED, true).apply()
        ActivityCompat.requestPermissions(activity, arrayOf(Manifest.permission.CAMERA), REQUEST_CODE)
    }

    /** Forwarded from the activity; true if the result belonged to [request]. */
    @MainThread
    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val granted = isGranted()
        val dismissed = PermissionLogic.looksDismissed(
            granted, askedBeforeRequest, rationaleBeforeRequest, shouldShowRationale(),
        )
        if (dismissed) {
            // Tolerate one dismissal; a second one (or a policy that blocks the dialog) must lead
            // the user to the settings page instead of re-requesting forever.
            val dismissals = prefs.getInt(KEY_DISMISSALS, 0)
            if (dismissals < MAX_TOLERATED_DISMISSALS) {
                prefs.edit().putBoolean(KEY_ASKED, false).putInt(KEY_DISMISSALS, dismissals + 1).apply()
            }
        }
        val result = status()
        val callbacks = pending.toList()
        pending.clear()
        callbacks.forEach { it(result) }
        return true
    }

    /** Answers outstanding requests with the current status (the activity is going away). */
    @MainThread
    fun dispose() {
        if (pending.isEmpty()) return
        val result = status()
        val callbacks = pending.toList()
        pending.clear()
        callbacks.forEach { it(result) }
    }

    private fun shouldShowRationale(): Boolean =
        ActivityCompat.shouldShowRequestPermissionRationale(activity, Manifest.permission.CAMERA)

    companion object {
        /** Fits in the 16 low bits required by FragmentActivity-based hosts. */
        const val REQUEST_CODE = 0x5B5D
        private const val PREFS_NAME = "speed_plugin"
        private const val KEY_ASKED = "camera_permission_asked"
        private const val KEY_DISMISSALS = "camera_permission_dismissals"
        private const val MAX_TOLERATED_DISMISSALS = 1
    }
}
