package com.edmneg.edmn_customer

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // PKG-SCREEN-PROTECT-01: FLAG_SECURE while a sensitive screen (delivery code, payment /
    // wallet / account data, ID & verification photos, password & OTP) is visible. Flutter
    // reference-counts nested protected screens and sends secure/unsecure on the edges only.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "edmn/screen_protect").setMethodCallHandler { call, result ->
            when (call.method) {
                "secure" -> {
                    window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                "unsecure" -> {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
