package com.shanthini.askagain

import android.content.Intent
import android.os.Build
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

        io.flutter.plugin.common.MethodChannel(engine.dartExecutor.binaryMessenger, "askagain/background")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val title = call.argument<String>("title") ?: "Creating Notes"
                        val body = call.argument<String>("body")
                            ?: "You can use other apps or lock your screen while AskAgain works."
                        GenerationForegroundService.cancelResultNotification(applicationContext)
                        val intent = Intent(applicationContext, GenerationForegroundService::class.java).apply {
                            action = GenerationForegroundService.ACTION_START
                            putExtra(GenerationForegroundService.EXTRA_TITLE, title)
                            putExtra(GenerationForegroundService.EXTRA_BODY, body)
                            putExtra(GenerationForegroundService.EXTRA_COMPLETED, -1)
                            putExtra(GenerationForegroundService.EXTRA_TOTAL, 0)
                        }
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                applicationContext.startForegroundService(intent)
                            } else {
                                applicationContext.startService(intent)
                            }
                            result.success(true)
                        } catch (e: Throwable) {
                            result.success(false)
                        }
                    }
                    "updateProgress" -> {
                        val title = call.argument<String>("title") ?: "Creating Notes"
                        val body = call.argument<String>("body") ?: ""
                        val completed = call.argument<Int>("completed") ?: -1
                        val total = call.argument<Int>("total") ?: 0
                        val intent = Intent(applicationContext, GenerationForegroundService::class.java).apply {
                            action = GenerationForegroundService.ACTION_UPDATE
                            putExtra(GenerationForegroundService.EXTRA_TITLE, title)
                            putExtra(GenerationForegroundService.EXTRA_BODY, body)
                            putExtra(GenerationForegroundService.EXTRA_COMPLETED, completed)
                            putExtra(GenerationForegroundService.EXTRA_TOTAL, total)
                        }
                        try {
                            applicationContext.startService(intent)
                        } catch (_: Throwable) {
                            val notification = GenerationForegroundService.buildProgressNotification(
                                applicationContext,
                                title,
                                body,
                                completed,
                                total,
                            )
                            val manager =
                                getSystemService(NOTIFICATION_SERVICE) as android.app.NotificationManager
                            manager.notify(
                                GenerationForegroundService.PROGRESS_NOTIFICATION_ID,
                                notification,
                            )
                        }
                        result.success(true)
                    }
                    "notifyResult" -> {
                        val title = call.argument<String>("title") ?: "AskAgain"
                        val body = call.argument<String>("body") ?: ""
                        try {
                            GenerationForegroundService.showResultNotification(
                                applicationContext,
                                title,
                                body,
                            )
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }
                    "stop" -> {
                        val intent = Intent(applicationContext, GenerationForegroundService::class.java).apply {
                            action = GenerationForegroundService.ACTION_STOP
                        }
                        try {
                            applicationContext.stopService(intent)
                        } catch (_: Throwable) {}
                        try {
                            val manager =
                                getSystemService(NOTIFICATION_SERVICE) as android.app.NotificationManager
                            manager.cancel(GenerationForegroundService.PROGRESS_NOTIFICATION_ID)
                        } catch (_: Throwable) {}
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
