package com.chemcal.chemcal

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/// Hands shared ChemCal files and links to Dart. Reading happens here
/// because a content:// Uri from Gmail or WhatsApp can only be opened by the
/// receiving activity's ContentResolver.
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pending: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Only a fresh launch carries a new share; a recreated activity
        // (rotation, dark-mode change) must not import the same file again.
        if (savedInstanceState == null) pending = readIncoming(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takeInitial") {
                    result.success(pending)
                    pending = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        readIncoming(intent)?.let { channel?.invokeMethod("incoming", it) }
    }

    private fun readIncoming(intent: Intent?): Map<String, String>? {
        if (intent == null) return null
        // Reopening ChemCal from the Recents screen replays the intent that
        // first launched it. That share was already handled, so ignore it,
        // or the same formula would be offered for import again.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        return try {
            when (intent.action) {
                Intent.ACTION_VIEW -> {
                    val uri = intent.data ?: return null
                    // Links carry the formula in the address itself; files
                    // arrive as content:// or file:// and are read here.
                    if (uri.scheme == "chemcal" || uri.scheme == "https") mapOf("text" to uri.toString())
                    else mapOf("text" to readText(uri))
                }
                Intent.ACTION_SEND -> {
                    val stream = streamExtra(intent)
                    val text = intent.getStringExtra(Intent.EXTRA_TEXT)
                    when {
                        stream != null -> mapOf("text" to readText(stream))
                        text != null -> mapOf("text" to text)
                        else -> null
                    }
                }
                else -> null
            }
        } catch (e: TooLarge) {
            mapOf("error" to "This file is too large to be a ChemCal formula.")
        } catch (e: Exception) {
            mapOf("error" to "The shared file could not be read.")
        }
    }

    @Suppress("DEPRECATION")
    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else intent.getParcelableExtra(Intent.EXTRA_STREAM)

    private fun readText(uri: Uri): String {
        val input = contentResolver.openInputStream(uri) ?: throw IllegalStateException("no stream")
        input.use {
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val n = it.read(buffer)
                if (n < 0) break
                out.write(buffer, 0, n)
                if (out.size() > MAX_BYTES) throw TooLarge()
            }
            return out.toString(Charsets.UTF_8.name())
        }
    }

    private class TooLarge : Exception()

    companion object {
        const val CHANNEL = "chemcal/incoming"
        const val MAX_BYTES = 256 * 1024
    }
}
