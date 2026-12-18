package com.shanthini.askagain

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: io.flutter.embedding.engine.FlutterEngine) {
        super.configureFlutterEngine(engine)
        io.flutter.plugin.common.MethodChannel(engine.dartExecutor.binaryMessenger, "askagain/config")
            .setMethodCallHandler { call, result ->
                if (call.method == "configured") {
                    result.success(resources.getIdentifier("google_app_id", "string", packageName) != 0)
                } else if (call.method == "googleClientId") {
                    val id = resources.getIdentifier("default_web_client_id", "string", packageName)
                    result.success(if (id == 0) null else getString(id))
                } else result.notImplemented()
            }
    }
}
