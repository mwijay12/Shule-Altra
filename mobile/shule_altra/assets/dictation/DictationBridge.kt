package com.shulealtra.shule_altra_mobile

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.MethodChannel

/**
 * The microphone, through the recogniser that already ships with Android.
 * Installed next to Flutter's own MainActivity by `tool/configure_android.py`,
 * so the generated scaffold still owns `android/`.
 *
 * Contract with `lib/services/voice_dictation.dart`:
 *   in   start {localeId} / stop
 *   out  words {text} / level {level} / done {text} / error {code, message}
 *
 * Every failure is reported with a code the Dart side turns into words a person
 * can act on — no bare error, and never a silent empty success.
 */
class DictationBridge(private val activity: Activity, private val channel: MethodChannel) {
    private var recognizer: SpeechRecognizer? = null

    fun start(localeId: String) {
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION_REQUEST)
            send("error", mapOf("code" to "permission_denied", "message" to "Microphone permission was not granted."))
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(activity)) {
            send("error", mapOf("code" to "not_available", "message" to "No speech recogniser is installed."))
            return
        }
        activity.runOnUiThread {
            stop()
            val speech = SpeechRecognizer.createSpeechRecognizer(activity)
            recognizer = speech
            speech.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) = Unit
                override fun onBeginningOfSpeech() = Unit

                override fun onRmsChanged(rmsdB: Float) {
                    // rmsdB is roughly -2..10 on Android; map it to 0..1 for the wave.
                    send("level", mapOf("level" to ((rmsdB + 2f) / 12f).coerceIn(0f, 1f).toDouble()))
                }

                override fun onBufferReceived(buffer: ByteArray?) = Unit
                override fun onEndOfSpeech() = Unit

                override fun onError(error: Int) {
                    send("error", mapOf("code" to errorCode(error), "message" to "Recogniser error $error"))
                    stop()
                }

                override fun onResults(results: Bundle?) {
                    val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""
                    send("done", mapOf("text" to text))
                    stop()
                }

                // A partial guess: the field shows the phrase so far.
                override fun onPartialResults(partialResults: Bundle?) {
                    val text = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""
                    if (text.isNotEmpty()) send("words", mapOf("text" to text))
                }

                override fun onEvent(eventType: Int, params: Bundle?) = Unit
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                if (localeId.isNotEmpty()) putExtra(RecognizerIntent.EXTRA_LANGUAGE, localeId)
            }
            speech.startListening(intent)
        }
    }

    fun stop() {
        activity.runOnUiThread {
            recognizer?.let {
                it.stopListening()
                it.destroy()
            }
            recognizer = null
        }
    }

    private fun send(method: String, args: Any?) {
        activity.runOnUiThread { channel.invokeMethod(method, args) }
    }

    private fun errorCode(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission_denied"
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED,
        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language_not_supported"
        else -> "failed"
    }

    companion object {
        private const val PERMISSION_REQUEST = 4101
        const val CHANNEL = "shule_altra/dictation"
    }
}
