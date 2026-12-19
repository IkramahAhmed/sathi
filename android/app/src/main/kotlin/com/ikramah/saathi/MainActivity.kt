package com.ikramah.saathi

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Besides hosting Flutter, it receives text shared from other apps ("Share → Saathi", for
 * example a WhatsApp message) and hands it to the Dart side over the `saathi/share` channel.
 */
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "saathi/share").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "takeInitial") result.success(takeShared(intent)) else result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        takeShared(intent)?.let { channel?.invokeMethod("shared", it) }
    }

    /** The shared text, once: it is removed from the intent so a restart does not repeat it. */
    private fun takeShared(intent: Intent?): String? {
        if (intent == null || intent.action != Intent.ACTION_SEND) return null
        if (intent.type?.startsWith("text/") != true) return null
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim()
        intent.removeExtra(Intent.EXTRA_TEXT)
        return text?.takeIf { it.isNotEmpty() }?.take(2000)
    }
}
