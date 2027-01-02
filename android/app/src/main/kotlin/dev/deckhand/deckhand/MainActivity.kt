package dev.deckhand.deckhand

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import android.os.SystemClock
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A fragment activity, because the fingerprint prompt needs one.
class MainActivity : FlutterFragmentActivity() {
    private val main = Handler(Looper.getMainLooper())
    private val clearLater = Runnable { clearSecret() }

    // When a copied secret is due to be removed. Zero after a start, so one from before is removed at once.
    private var clearAt = 0L

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Another app could draw over a button and have it tapped unseen.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) window.setHideOverlayWindows(true)
        // Keeps secrets and logs out of screenshots and the recent apps list. Left off in debug builds for testing.
        if (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) {
            window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    // The other end is lib/core/device.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dev.deckhand/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                // Goes on while the phone sleeps, and doesn't change with the date.
                "uptime" -> result.success(SystemClock.elapsedRealtime())
                "copySensitive" -> {
                    copySecret(call.argument<String>("text") ?: "", (call.argument<Int>("seconds") ?: 60) * 1000L)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun clipboard() = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager

    private fun copySecret(text: String, keepMs: Long) {
        val clip = ClipData.newPlainText(SECRET_LABEL, text)
        // ClipDescription.EXTRA_IS_SENSITIVE, spelled out because older phones don't have the constant.
        clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
        clipboard().setPrimaryClip(clip)
        clearAt = SystemClock.elapsedRealtime() + keepMs
        main.removeCallbacks(clearLater)
        main.postDelayed(clearLater, keepMs)
    }

    // While another app is in front there is nothing to see here, and it is tried again when this one has the focus.
    private fun clearSecret() {
        if (SystemClock.elapsedRealtime() < clearAt) return
        val clipboard = clipboard()
        // Something copied since then has another label, and stays.
        if (clipboard.primaryClipDescription?.label?.toString() != SECRET_LABEL) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            clipboard.clearPrimaryClip()
        } else {
            clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) clearSecret()
    }

    override fun onDestroy() {
        main.removeCallbacks(clearLater)
        super.onDestroy()
    }

    private companion object {
        const val SECRET_LABEL = "deckhand-secret"
    }
}
