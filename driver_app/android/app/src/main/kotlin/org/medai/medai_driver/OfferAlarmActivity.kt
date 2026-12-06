package org.medai.medai_driver

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.lang.ref.WeakReference

/**
 * A small alarm screen shown over the lock screen, like an incoming call, while a new offer rings.
 * It shows only "New ambulance offer" and a countdown. Patient and trip details stay in the app,
 * behind the phone's PIN: the button asks Android to unlock first, then opens the app.
 */
class OfferAlarmActivity : Activity() {
    companion object {
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_BUTTON = "button"
        const val EXTRA_SECONDS_LABEL = "secondsLabel"
        const val EXTRA_DEADLINE = "deadline"
        private var current: WeakReference<OfferAlarmActivity>? = null

        /** Closes the alarm screen when the offer was answered, expired or given to someone else. */
        fun close() {
            current?.get()?.finish()
            current = null
        }
    }

    private val ticker = Handler(Looper.getMainLooper())
    private lateinit var count: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        current = WeakReference(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        // The screen stays on while this is visible, which is only while the offer rings.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.statusBarColor = Color.parseColor("#12181D")
        window.navigationBarColor = Color.parseColor("#12181D")
        setContentView(build())
        tick()
    }

    private fun dp(v: Int) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics).toInt()

    private fun text(value: String?, size: Float, color: String, bold: Boolean = false) = TextView(this).apply {
        text = value ?: ""
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        setTextColor(Color.parseColor(color))
        gravity = Gravity.CENTER
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    private fun build(): LinearLayout {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(28), dp(48), dp(28), dp(48))
            background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(Color.parseColor("#163A2E"), Color.parseColor("#12181D")))
        }
        root.addView(text(intent.getStringExtra(EXTRA_TITLE), 26f, "#1FBF86", bold = true))
        count = text("", 88f, "#EEF3F1", bold = true)
        root.addView(count, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(36) })
        root.addView(text(intent.getStringExtra(EXTRA_SECONDS_LABEL), 16f, "#9FB0AA"))
        root.addView(text(intent.getStringExtra(EXTRA_BODY), 17f, "#9FB0AA"),
            LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(36) })
        val open = Button(this).apply {
            text = intent.getStringExtra(EXTRA_BUTTON)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 20f)
            setTextColor(Color.parseColor("#06261A"))
            typeface = Typeface.DEFAULT_BOLD
            isAllCaps = false
            background = GradientDrawable().apply { setColor(Color.parseColor("#1FBF86")); cornerRadius = dp(20).toFloat() }
            setOnClickListener { unlockAndOpen() }
        }
        root.addView(open, LinearLayout.LayoutParams(-1, dp(68)).apply { topMargin = dp(40) })
        return root
    }

    private fun tick() {
        val left = ((intent.getLongExtra(EXTRA_DEADLINE, 0L) - System.currentTimeMillis()) / 1000).coerceAtLeast(0)
        count.text = left.toString()
        count.setTextColor(Color.parseColor(if (left <= 20) "#F2B441" else "#EEF3F1"))
        if (left <= 0) finish() else ticker.postDelayed({ tick() }, 1000)
    }

    private fun openApp() {
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }

    private fun unlockAndOpen() {
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard.isKeyguardLocked) {
            keyguard.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = openApp()
            })
        } else openApp()
    }

    override fun onDestroy() {
        ticker.removeCallbacksAndMessages(null)
        if (current?.get() === this) current = null
        super.onDestroy()
    }
}
