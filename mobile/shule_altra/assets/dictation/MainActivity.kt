package com.shulealtra.shule_altra_mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The app's only activity: Flutter's stock one plus one channel, the microphone.
 *
 * Installed by `tool/configure_android.py`, because the Android scaffold is
 * generated at build time and must never be committed. The bridge lives beside
 * it so both halves are reviewed in the same place as the Dart that calls them.
 */
class MainActivity : FlutterActivity() {
    private var dictation: DictationBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DictationBridge.CHANNEL)
        val bridge = DictationBridge(this, channel)
        dictation = bridge
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    bridge.start(call.argument<String>("localeId") ?: "")
                    result.success(null)
                }
                "stop" -> {
                    bridge.stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        dictation?.stop()
        super.onDestroy()
    }
}
