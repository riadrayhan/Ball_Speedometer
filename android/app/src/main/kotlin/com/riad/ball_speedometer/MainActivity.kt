package com.riad.ball_speedometer

import com.riad.ball_speedometer.bridge.SpeedPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Hosts the Flutter UI and the native speed plugin. FlutterActivity is a LifecycleOwner, so
 * CameraX binds to this activity's lifecycle and pauses with it.
 */
class MainActivity : FlutterActivity() {
    private var speedPlugin: SpeedPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        speedPlugin?.dispose()
        speedPlugin = SpeedPlugin.register(this, flutterEngine)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        speedPlugin?.dispose()
        speedPlugin = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        speedPlugin?.onRequestPermissionsResult(requestCode)
    }

    override fun onDestroy() {
        // cleanUpFlutterEngine normally runs first; this covers hosts that skip it.
        speedPlugin?.dispose()
        speedPlugin = null
        super.onDestroy()
    }
}
