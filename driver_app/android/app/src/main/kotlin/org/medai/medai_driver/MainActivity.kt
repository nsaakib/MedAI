package org.medai.medai_driver

import android.content.Context
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var screenLock: PowerManager.WakeLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.medai.driver/screen")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "wake" -> {
                        val seconds = (call.argument<Int>("seconds") ?: 90).coerceIn(10, 600)
                        wake(seconds * 1000L)
                        result.success(null)
                    }
                    "release" -> {
                        releaseScreen()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Turns the screen on and keeps it lit while a new offer rings. The phone stays locked:
    // only the lock-screen notification is visible, never the offer details.
    @Suppress("DEPRECATION")
    private fun wake(millis: Long) {
        releaseScreen()
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        screenLock = power.newWakeLock(
            PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
            "medai:offer"
        ).apply { acquire(millis) }
    }

    private fun releaseScreen() {
        screenLock?.let { if (it.isHeld) it.release() }
        screenLock = null
    }

    override fun onDestroy() {
        releaseScreen()
        super.onDestroy()
    }
}
