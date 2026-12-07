package com.example.my_flutter_app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "resq/navigation"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "openGoogleMaps") {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    val mode = call.argument<String>("mode") ?: "w"
                    if (lat == null || lng == null) {
                        result.error("INVALID_ARGS", "Missing coordinates", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val navUri = Uri.parse("google.navigation:q=$lat,$lng&mode=$mode")
                        val mapIntent = Intent(Intent.ACTION_VIEW, navUri).apply {
                            setPackage("com.google.android.apps.maps")
                        }
                        startActivity(mapIntent)
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        val travelMode = if (mode == "d") "driving" else "walking"
                        val webUri = Uri.parse(
                            "https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=$travelMode"
                        )
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, webUri))
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }
    }
}
