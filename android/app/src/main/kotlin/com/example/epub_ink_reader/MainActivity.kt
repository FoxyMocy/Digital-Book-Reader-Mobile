package com.example.epub_ink_reader

import android.content.Intent
import android.net.Uri
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var interceptVolumeKeys = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "epub_ink_reader/volume_keys").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "setEnabled") {
                    interceptVolumeKeys = call.arguments as? Boolean ?: false
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
        // saf_util's pickFiles doesn't persist access; keep read access to picked books across restarts.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "epub_ink_reader/storage").setMethodCallHandler { call, result ->
            if (call.method == "persistRead") {
                try {
                    contentResolver.takePersistableUriPermission(
                        Uri.parse(call.arguments as String),
                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    )
                    result.success(true)
                } catch (e: SecurityException) {
                    result.success(false)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    // Handled at the activity level so page turns work even while the EPUB WebView has focus.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val isVolume = event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || event.keyCode == KeyEvent.KEYCODE_VOLUME_UP
        if (!interceptVolumeKeys || !isVolume) return super.dispatchKeyEvent(event)
        if (event.action == KeyEvent.ACTION_DOWN) {
            channel?.invokeMethod("turn", if (event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) 1 else -1)
        }
        return true
    }
}
