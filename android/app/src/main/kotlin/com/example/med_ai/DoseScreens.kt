package com.example.med_ai

import android.app.ActivityOptions
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Opens the round Stop / Taken screen at each alarm time the way alarm-clock apps do.
 * A notification's full-screen intent is skipped by Android 14 when the screen is off but not
 * on the lock screen; an alarm-clock alarm opens the screen in every case. The notification
 * with its sound is still posted by the app's own scheduler.
 */
object DoseScreens {
    private const val PREFS = "medai_alarm"
    private const val COUNT = "screens"
    private const val BASE = 7300

    private fun pendingFor(context: Context, index: Int, payload: String?, notificationId: Int, create: Boolean): PendingIntent? {
        val intent = Intent(context, DoseAlarmActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
        if (payload != null) {
            intent.putExtra(DoseAlarmActivity.EXTRA_PAYLOAD, payload)
            intent.putExtra(DoseAlarmActivity.EXTRA_NOTIFICATION, notificationId)
        }
        val flags = PendingIntent.FLAG_IMMUTABLE or
            (if (create) PendingIntent.FLAG_UPDATE_CURRENT else PendingIntent.FLAG_NO_CREATE)
        // Android 14+ blocks an alarm from opening a screen while the phone is in use unless the
        // app that made it allows it (and, in practice, may "display over other apps").
        val options = if (Build.VERSION.SDK_INT >= 34) {
            ActivityOptions.makeBasic().setPendingIntentCreatorBackgroundActivityStartMode(
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
            ).toBundle()
        } else null
        return PendingIntent.getActivity(context, BASE + index, intent, flags, options)
    }

    /** Replaces every screen alarm with [items]: (time in ms, payload, notification id). */
    fun schedule(context: Context, items: List<Triple<Long, String, Int>>): Boolean {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        for (i in 0 until prefs.getInt(COUNT, 0)) {
            pendingFor(context, i, null, -1, false)?.let { alarms.cancel(it); it.cancel() }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarms.canScheduleExactAlarms()) {
            prefs.edit().putInt(COUNT, 0).apply()
            return false
        }
        val now = System.currentTimeMillis()
        val upcoming = items.filter { it.first > now }.sortedBy { it.first }.take(48)
        upcoming.forEachIndexed { i, (at, payload, id) ->
            val open = pendingFor(context, i, payload, id, true)!!
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(at, open), open)
        }
        prefs.edit().putInt(COUNT, upcoming.size).apply()
        return true
    }
}
