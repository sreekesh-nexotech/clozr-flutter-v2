package com.nexotech.clozrapp

import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Field Pulse: whether a Google Maps key was built in (MAPS_API_KEY in
        // local.properties). Without one the Dart side shows a placeholder
        // instead of a blank map.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "clozr/maps")
            .setMethodCallHandler { call, result ->
                if (call.method == "hasKey") {
                    val key = try {
                        packageManager
                            .getApplicationInfo(packageName, PackageManager.GET_META_DATA)
                            .metaData?.getString("com.google.android.geo.API_KEY")
                    } catch (e: Exception) {
                        null
                    }
                    result.success(!key.isNullOrBlank())
                } else {
                    result.notImplemented()
                }
            }
    }
}
