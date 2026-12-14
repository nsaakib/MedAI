package com.example.med_ai

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognizerIntent
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    companion object {
        private var alarmChannel: MethodChannel? = null

        /** "Taken" was tapped on the round alarm screen: the app saves it if it is running. */
        fun alarmTaken() {
            alarmChannel?.invokeMethod("taken", null)
        }
    }

    private var medaiSpeechResult: MethodChannel.Result? = null
    private var speaker: TextToSpeech? = null
    private var voiceChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Not again when Android recreates the screen (rotation, low memory).
        if (savedInstanceState == null) openDoseAlarm(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openDoseAlarm(intent)
    }

    /** A medicine alarm (its full-screen intent, or a tap on it) opens the round Stop / Taken screen. */
    private fun openDoseAlarm(intent: Intent?) {
        val payload = intent?.getStringExtra("payload") ?: return
        if (intent.action != "SELECT_NOTIFICATION" || !payload.startsWith("medai-dose:")) return
        startActivity(Intent(this, DoseAlarmActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
            .putExtra(DoseAlarmActivity.EXTRA_PAYLOAD, payload)
            .putExtra(DoseAlarmActivity.EXTRA_NOTIFICATION, intent.getIntExtra("notificationId", -1)))
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Opens the default dialer with the number filled in. It never places the call.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "medai/dial")
            .setMethodCallHandler { call, result ->
                val number = call.arguments as? String
                if (call.method != "dial" || number.isNullOrEmpty()) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    startActivity(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null)))
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }
        alarmChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "medai/alarm").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "pendingTaken" -> {
                        val all = DoseAlarmActivity.pending(this@MainActivity)
                        result.success((0 until all.length()).map { i ->
                            val row = all.getJSONObject(i)
                            val ids = row.optJSONArray("ids")
                            mapOf("ids" to (0 until (ids?.length() ?: 0)).map { ids!!.getString(it) }, "day" to row.optString("day"))
                        })
                    }
                    "scheduleScreens" -> {
                        val rows = (call.arguments as? List<*>) ?: emptyList<Any>()
                        val items = rows.mapNotNull { row ->
                            val m = row as? Map<*, *> ?: return@mapNotNull null
                            val at = (m["at"] as? Number)?.toLong() ?: return@mapNotNull null
                            val payload = m["payload"] as? String ?: return@mapNotNull null
                            Triple(at, payload, (m["id"] as? Number)?.toInt() ?: -1)
                        }
                        result.success(DoseScreens.schedule(this@MainActivity, items))
                    }
                    // While the phone is in use, Android shows the alarm screen only for apps
                    // allowed to "display over other apps".
                    "canShowOverApps" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this@MainActivity)
                    )
                    "openShowOverApps" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "clearTaken" -> {
                        DoseAlarmActivity.clear(this@MainActivity, (call.arguments as? Int) ?: 0)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        voiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "medai/voice")
        voiceChannel!!.setMethodCallHandler { call, result ->
                if (call.method == "speak") {
                    speak(call.argument<String>("text") ?: "", call.argument<String>("language") ?: "bn-BD", result)
                    return@setMethodCallHandler
                }
                if (call.method == "stopSpeaking") {
                    speaker?.stop()
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method != "dictate") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (medaiSpeechResult != null) {
                    result.error("busy", "Speech recognition is already open.", null)
                    return@setMethodCallHandler
                }
                val language = if (call.arguments == "bn-BD") "bn-BD" else "en-US"
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                }
                medaiSpeechResult = result
                try {
                    startActivityForResult(intent, 4847)
                } catch (_: Exception) {
                    medaiSpeechResult = null
                    result.error("unavailable", "No speech recognition service is available.", null)
                }
            }
    }

    /**
     * Reads an AI answer aloud with the phone's own text-to-speech: free, and the text stays on
     * the phone. Returns false when the phone has no voice for that language.
     */
    private fun speak(text: String, language: String, result: MethodChannel.Result) {
        val say = {
            val engine = speaker!!
            val locale = Locale.forLanguageTag(language)
            val support = engine.setLanguage(locale)
            if (support == TextToSpeech.LANG_MISSING_DATA || support == TextToSpeech.LANG_NOT_SUPPORTED) {
                result.success(false)
            } else {
                engine.setSpeechRate(0.9f)
                engine.speak(text.take(TextToSpeech.getMaxSpeechInputLength() - 1), TextToSpeech.QUEUE_FLUSH, null, "medai-answer")
                result.success(true)
            }
        }
        if (speaker != null) { say(); return }
        speaker = TextToSpeech(this) { status ->
            if (status == TextToSpeech.SUCCESS) {
                // Tells the chat when reading ends, so its button turns back to "Listen".
                speaker?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) {}
                    override fun onDone(id: String?) = finished()
                    @Deprecated("Deprecated in Java")
                    override fun onError(id: String?) = finished()
                })
                say()
            } else {
                speaker = null
                result.success(false)
            }
        }
    }

    private fun finished() {
        runOnUiThread { voiceChannel?.invokeMethod("spokenDone", null) }
    }

    override fun onDestroy() {
        speaker?.shutdown()
        speaker = null
        alarmChannel = null
        voiceChannel = null
        super.onDestroy()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4847) return
        val reply = medaiSpeechResult
        medaiSpeechResult = null
        reply?.success(if (resultCode == RESULT_OK)
            data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
            else null)
    }
}
