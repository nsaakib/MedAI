package com.example.med_ai

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.animation.ValueAnimator
import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject

/**
 * Owner's design, 2026-12-07: when a medicine alarm rings, a round pop-up shows the time and
 * two big buttons, Stop and Taken, also over the lock screen. One alarm covers every medicine
 * due at that time. It shows only this alarm's medicine names, never the rest of the record:
 * "Taken" is kept here and the app saves it in the encrypted record when it next runs.
 */
class DoseAlarmActivity : Activity() {
    companion object {
        const val EXTRA_PAYLOAD = "payload"
        const val EXTRA_NOTIFICATION = "notificationId"
        private const val PREFS = "medai_alarm"
        private const val TAKEN = "taken"

        fun pending(context: Context): JSONArray =
            try { JSONArray(context.getSharedPreferences(PREFS, MODE_PRIVATE).getString(TAKEN, "[]")) } catch (_: Exception) { JSONArray() }

        fun clear(context: Context, count: Int) {
            val all = pending(context)
            val rest = JSONArray()
            for (i in count until all.length()) rest.put(all.get(i))
            context.getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(TAKEN, rest.toString()).apply()
        }
    }

    private lateinit var data: JSONObject
    private lateinit var circle: LinearLayout
    private lateinit var ring: View
    private var pulse: AnimatorSet? = null
    private val later = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        data = try {
            JSONObject((intent.getStringExtra(EXTRA_PAYLOAD) ?: "").removePrefix("medai-dose:"))
        } catch (_: Exception) {
            finish(); return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = Color.parseColor("#081872")
        window.navigationBarColor = Color.parseColor("#176BFF")
        setContentView(build())
        ringing()
    }

    private fun s(key: String, fallback: String = "") = data.optString(key, fallback)
    private fun dp(v: Int) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun text(value: String, size: Float, color: String, bold: Boolean = false) = TextView(this).apply {
        text = value
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        setTextColor(Color.parseColor(color))
        gravity = Gravity.CENTER
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    private fun pill(label: String, fill: String?, line: String?, ink: String, onTap: () -> Unit) = Button(this).apply {
        text = label
        isAllCaps = false
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 21f)
        setTextColor(Color.parseColor(ink))
        typeface = Typeface.DEFAULT_BOLD
        stateListAnimator = null
        background = GradientDrawable().apply {
            cornerRadius = dp(32).toFloat()
            setColor(Color.parseColor(fill ?: "#FFFFFF"))
            if (line != null) setStroke(dp(3), Color.parseColor(line))
        }
        setOnClickListener { onTap() }
    }

    private fun build(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(22), dp(40), dp(22), dp(24))
        }
        root.addView(text(s("heading"), 20f, "#FFFFFF", bold = true))

        val size = dp(320)
        val stage = FrameLayout(this)
        ring = View(this).apply {
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(Color.parseColor("#12B4F9")) }
        }
        stage.addView(ring, FrameLayout.LayoutParams(size, size, Gravity.CENTER))
        circle = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(18), dp(18), dp(18), dp(18))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.WHITE)
                setStroke(dp(8), Color.parseColor("#5C7BEF"))
            }
            elevation = dp(10).toFloat()
        }
        stage.addView(circle, FrameLayout.LayoutParams(size, size, Gravity.CENTER))
        root.addView(stage, LinearLayout.LayoutParams(dp(350), dp(350)).apply { topMargin = dp(18) })

        root.addView(text(s("count"), 17f, "#DCE4FB", bold = true).apply { gravity = Gravity.START },
            LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(14) })
        val list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val names = data.optJSONArray("medicines") ?: JSONArray()
        for (i in 0 until names.length()) {
            list.addView(text(names.optString(i), 20f, "#FFFFFF", bold = true).apply {
                gravity = Gravity.START or Gravity.CENTER_VERTICAL
                setPadding(dp(16), dp(12), dp(16), dp(12))
                background = GradientDrawable().apply { cornerRadius = dp(18).toFloat(); setColor(Color.parseColor("#26FFFFFF")) }
            }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) })
        }
        root.addView(list, LinearLayout.LayoutParams(-1, -2))

        return ScrollView(this).apply {
            isFillViewport = true
            background = GradientDrawable(GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.parseColor("#081872"), Color.parseColor("#1A3FD0"), Color.parseColor("#176BFF")))
            addView(root)
        }
    }

    private fun startPulse() {
        pulse?.cancel()
        ring.alpha = 0.5f
        val grow = { prop: String -> ObjectAnimator.ofFloat(ring, prop, 1f, 1.13f).apply { repeatCount = ValueAnimator.INFINITE; duration = 1500 } }
        val fade = ObjectAnimator.ofFloat(ring, "alpha", 0.5f, 0f).apply { repeatCount = ValueAnimator.INFINITE; duration = 1500 }
        pulse = AnimatorSet().apply { playTogether(grow("scaleX"), grow("scaleY"), fade); start() }
    }

    private fun stopPulse() {
        pulse?.cancel()
        ring.alpha = 0f
    }

    private fun ringing() {
        circle.removeAllViews()
        circle.addView(text(s("clock"), 50f, "#081872", bold = true))
        circle.addView(text(s("slot"), 19f, "#081872", bold = true).apply { setPadding(dp(10), dp(4), dp(10), dp(12)) })
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        row.addView(pill(s("stop", "Stop"), null, "#081872", "#081872") { stopped() }, LinearLayout.LayoutParams(dp(110), dp(62)))
        row.addView(pill(s("taken", "Taken"), "#0A7A5C", null, "#FFFFFF") { taken() },
            LinearLayout.LayoutParams(dp(110), dp(62)).apply { leftMargin = dp(8) })
        circle.addView(row)
        startPulse()
    }

    private fun silence() {
        val id = intent.getIntExtra(EXTRA_NOTIFICATION, -1)
        if (id != -1) (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(id)
    }

    private fun stopped() {
        silence()
        stopPulse()
        circle.removeAllViews()
        circle.addView(text(s("stoppedTitle"), 26f, "#081872", bold = true))
        circle.addView(text(s("stoppedBody"), 17f, "#33427A").apply { setPadding(dp(18), dp(6), dp(18), dp(12)) })
        circle.addView(pill(s("takeNow", "Taken"), "#0A7A5C", null, "#FFFFFF") { taken() }, LinearLayout.LayoutParams(dp(200), dp(62)))
    }

    private fun taken() {
        silence()
        stopPulse()
        val all = pending(this)
        all.put(JSONObject().put("ids", data.optJSONArray("ids") ?: JSONArray()).put("day", s("day")))
        getSharedPreferences(PREFS, MODE_PRIVATE).edit().putString(TAKEN, all.toString()).apply()
        MainActivity.alarmTaken()
        circle.removeAllViews()
        circle.addView(text("✓", 64f, "#0A7A5C", bold = true))
        circle.addView(text(s("takenDone"), 28f, "#081872", bold = true))
        (circle.background as? GradientDrawable)?.setStroke(dp(8), Color.parseColor("#7FE3C4"))
        later.postDelayed({ finish() }, 2500)
    }

    override fun onDestroy() {
        pulse?.cancel()
        later.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
}
