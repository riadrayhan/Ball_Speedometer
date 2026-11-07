package com.riad.ball_speedometer.camera

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.riad.ball_speedometer.engine.Vec2
import com.riad.ball_speedometer.engine.downVectorInBuffer as engineDownVectorInBuffer

/**
 * Gravity direction for the image "vertical" and the level indicator. Uses TYPE_GRAVITY, or a
 * low-pass filtered TYPE_ACCELEROMETER when the device has no fused gravity sensor. Registered
 * only while the camera runs ([start]/[stop] on the main thread); readings may be queried from any
 * thread.
 */
class GravitySensor(context: Context) : SensorEventListener {
    /** Gravity in device natural coordinates (x right, y up, z out of the screen), m/s². */
    data class Reading(val x: Double, val y: Double, val z: Double, val filtered: Boolean)

    private val sensorManager = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
    private val gravity: Sensor? = sensorManager?.getDefaultSensor(Sensor.TYPE_GRAVITY)
    private val accelerometer: Sensor? =
        if (gravity == null) sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) else null
    private val handler = Handler(Looper.getMainLooper())

    @Volatile
    private var latest: Reading? = null
    private var lowPassState: DoubleArray? = null
    private var registered = false

    /** True when the device has a sensor that can report gravity. */
    val isAvailable: Boolean get() = gravity != null || accelerometer != null

    /** Starts listening; returns false if no usable sensor exists. Idempotent. */
    fun start(): Boolean {
        if (registered) return true
        val manager = sensorManager ?: return false
        val sensor = gravity ?: accelerometer ?: return false
        lowPassState = null
        latest = null
        registered = try {
            manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_UI, handler)
        } catch (e: RuntimeException) {
            Log.w(TAG, "Could not register ${sensor.name}", e)
            false
        }
        return registered
    }

    /** Stops listening and forgets the last reading. Idempotent. */
    fun stop() {
        if (registered) {
            try {
                sensorManager?.unregisterListener(this)
            } catch (e: RuntimeException) {
                Log.w(TAG, "unregisterListener failed", e)
            }
        }
        registered = false
        lowPassState = null
        latest = null
    }

    val reading: Reading? get() = latest

    /** Gravity in buffer coords for a camera with [sensorOrientation], or null when unknown / undefined. */
    fun downVectorInBuffer(sensorOrientation: Int): Vec2? {
        val r = latest ?: return null
        return engineDownVectorInBuffer(r.x, r.y, sensorOrientation)
    }

    /** See [SensorMath.rollDegrees]; null without a reading or when the phone points straight up/down. */
    fun rollDegrees(sensorOrientation: Int, rotationDegrees: Int): Double? {
        val down = downVectorInBuffer(sensorOrientation) ?: return null
        return SensorMath.rollDegrees(down, rotationDegrees)
    }

    /** See [SensorMath.pitchDegrees]. */
    fun pitchDegrees(): Double? {
        val r = latest ?: return null
        return SensorMath.pitchDegrees(r.x, r.y, r.z)
    }

    override fun onSensorChanged(event: SensorEvent) {
        val v = event.values
        if (v.size < 3) return
        val x = v[0].toDouble()
        val y = v[1].toDouble()
        val z = v[2].toDouble()
        if (!x.isFinite() || !y.isFinite() || !z.isFinite()) return
        latest = if (event.sensor.type == Sensor.TYPE_GRAVITY) {
            Reading(x, y, z, filtered = false)
        } else {
            val g = SensorMath.lowPass(lowPassState, x, y, z, ACCEL_LOW_PASS_ALPHA)
            lowPassState = g
            Reading(g[0], g[1], g[2], filtered = true)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit

    private companion object {
        const val TAG = "GravitySensor"

        /** ≈0.6 s time constant at SENSOR_DELAY_UI (~16 Hz): rejects hand shake, follows re-aiming. */
        const val ACCEL_LOW_PASS_ALPHA = 0.9
    }
}
