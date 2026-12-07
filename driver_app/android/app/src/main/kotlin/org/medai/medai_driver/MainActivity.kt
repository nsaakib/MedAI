package org.medai.medai_driver

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        /** Android fixes a channel's sound when it is created, so this id must change if the sound does. */
        const val CHANNEL = "offers_alarm"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.medai.driver/screen")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "showOffer" -> {
                        showOffer(
                            call.argument<Int>("id") ?: 0,
                            call.argument<Int>("seconds") ?: 90,
                            call.argument<Map<String, String>>("text") ?: emptyMap(),
                        )
                        result.success(null)
                    }
                    "cancelOffer" -> {
                        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(call.argument<Int>("id") ?: 0)
                        OfferAlarmActivity.close()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Owner's decision 2026-12-06: a new offer rings like an alarm (also on silent), repeats until answered,
    // and wakes a locked phone with a small alarm screen that shows no patient details.
    private fun showOffer(id: Int, seconds: Int, text: Map<String, String>) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val alarm = Uri.parse("content://settings/system/alarm_alert")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && manager.getNotificationChannel(CHANNEL) == null) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL, text["channel"] ?: "Ambulance offers", NotificationManager.IMPORTANCE_HIGH).apply {
                description = text["channelDescription"]
                setSound(alarm, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 800, 400, 800, 400, 800)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
        }
        val window = seconds.coerceIn(10, 600)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val alarmScreen = Intent(this, OfferAlarmActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
            .putExtra(OfferAlarmActivity.EXTRA_TITLE, text["title"])
            .putExtra(OfferAlarmActivity.EXTRA_BODY, text["lockedBody"])
            .putExtra(OfferAlarmActivity.EXTRA_BUTTON, text["unlock"])
            .putExtra(OfferAlarmActivity.EXTRA_SECONDS_LABEL, text["secondsLeft"])
            .putExtra(OfferAlarmActivity.EXTRA_DEADLINE, System.currentTimeMillis() + window * 1000L)
        val openApp = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL).setTimeoutAfter(window * 1000L)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_MAX).setSound(alarm)
        }
        val note = builder
            .setSmallIcon(R.drawable.ic_stat_medai)
            .setContentTitle(text["title"])
            .setContentText(text["body"])
            .setCategory(Notification.CATEGORY_CALL)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(true)
            .setContentIntent(PendingIntent.getActivity(this, id, openApp, flags))
            .setFullScreenIntent(PendingIntent.getActivity(this, id + 1, alarmScreen, flags), true)
            .build()
        note.flags = note.flags or Notification.FLAG_INSISTENT  // repeat sound and vibration until cancelled
        manager.notify(id, note)
    }

    override fun onResume() {
        super.onResume()
        // The driver is in the app now: the alarm screen is no longer needed.
        OfferAlarmActivity.close()
    }
}
