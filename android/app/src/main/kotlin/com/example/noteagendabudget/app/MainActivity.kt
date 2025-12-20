package com.noteagendabudget.app

import android.app.Activity
import android.content.Intent
import android.speech.RecognizerIntent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.*

class MainActivity : FlutterFragmentActivity() {

    // ⚠️ Doit correspondre au channel utilisé dans main.dart
    // => MethodChannel('com.notesagenda.speech_input/channel')
    private val CHANNEL = "com.notesagenda.speech_input/channel"
    private var resultCallback: MethodChannel.Result? = null
    private val VOICE_REQUEST_CODE = 1001

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startVoiceInput" -> {
                        resultCallback = result
                        startVoiceRecognition()
                    }
                    "getInitialScreen" -> {
                        val screen = intent?.getStringExtra("route")
                        result.success(screen)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startVoiceRecognition() {
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
            )
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale.getDefault())
            putExtra(RecognizerIntent.EXTRA_PROMPT, "Parlez maintenant…")
        }

        try {
            startActivityForResult(intent, VOICE_REQUEST_CODE)
        } catch (e: Exception) {
            resultCallback?.error("ERROR", "Speech not supported", null)
            resultCallback = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == VOICE_REQUEST_CODE && resultCode == Activity.RESULT_OK) {
            val matches = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
            val spokenText = matches?.getOrNull(0) ?: ""
            resultCallback?.success(spokenText)
        } else {
            resultCallback?.success("")
        }
        resultCallback = null
    }
}
