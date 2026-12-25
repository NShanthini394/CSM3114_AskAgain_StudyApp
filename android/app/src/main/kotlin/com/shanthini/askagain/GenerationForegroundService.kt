package com.shanthini.askagain

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat

class GenerationForegroundService : Service() {
    companion object {
        const val ACTION_START = "com.shanthini.askagain.action.START_GENERATION"
        const val ACTION_UPDATE = "com.shanthini.askagain.action.UPDATE_GENERATION"
        const val ACTION_STOP = "com.shanthini.askagain.action.STOP_GENERATION"

        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_COMPLETED = "completed"
        const val EXTRA_TOTAL = "total"

        const val PROGRESS_CHANNEL_ID = "askagain_generation_progress_v2"
        const val RESULT_CHANNEL_ID = "askagain_generation_result_v2"
        const val PROGRESS_NOTIFICATION_ID = 1001
        const val RESULT_NOTIFICATION_ID = 1002

        private const val BRAND_BLUE = 0xFF3657D6.toInt()
        private const val WAKELOCK_TAG = "AskAgain:GenerationWakeLock"
        private const val WIFILOCK_TAG = "AskAgain:GenerationWifiLock"

        fun ensureChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            val progressChannel = NotificationChannel(
                PROGRESS_CHANNEL_ID,
                "AI generation progress",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description =
                    "Shows live status while AskAgain creates notes or questions in the background."
                setShowBadge(false)
            }
            manager.createNotificationChannel(progressChannel)

            val resultChannel = NotificationChannel(
                RESULT_CHANNEL_ID,
                "AI generation results",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description =
                    "Notifies you when AI notes or question generation finishes or fails."
                setShowBadge(true)
            }
            manager.createNotificationChannel(resultChannel)
        }

        private fun launchPendingIntent(context: Context): PendingIntent? {
            val intent =
                context.packageManager.getLaunchIntentForPackage(context.packageName)
                    ?: return null
            intent.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                }
            return PendingIntent.getActivity(context, 0, intent, flags)
        }

        fun buildProgressNotification(
            context: Context,
            title: String,
            body: String,
            completed: Int,
            total: Int,
        ): Notification {
            ensureChannels(context)
            val determinate = total > 0 && completed >= 0
            val builder = NotificationCompat.Builder(context, PROGRESS_CHANNEL_ID)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setSmallIcon(R.drawable.ic_review)
                .setColor(BRAND_BLUE)
                .setOngoing(true)
                .setAutoCancel(false)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setCategory(NotificationCompat.CATEGORY_PROGRESS)
                .setProgress(
                    if (determinate) total else 0,
                    if (determinate) completed.coerceIn(0, total) else 0,
                    !determinate,
                )
            launchPendingIntent(context)?.let { builder.setContentIntent(it) }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setForegroundServiceBehavior(
                    NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE,
                )
            }
            return builder.build()
        }

        fun showResultNotification(context: Context, title: String, body: String) {
            ensureChannels(context)
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val builder = NotificationCompat.Builder(context, RESULT_CHANNEL_ID)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setSmallIcon(R.drawable.ic_review)
                .setColor(BRAND_BLUE)
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .setCategory(NotificationCompat.CATEGORY_STATUS)
            launchPendingIntent(context)?.let { builder.setContentIntent(it) }
            manager.notify(RESULT_NOTIFICATION_ID, builder.build())
        }

        fun cancelResultNotification(context: Context) {
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(RESULT_NOTIFICATION_ID)
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopGeneration()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "Creating Notes"
                val body = intent.getStringExtra(EXTRA_BODY)
                    ?: "You can use other apps or lock your screen while AskAgain works."
                val completed = intent.getIntExtra(EXTRA_COMPLETED, -1)
                val total = intent.getIntExtra(EXTRA_TOTAL, 0)
                acquireLocks()
                val notification = buildProgressNotification(this, title, body, completed, total)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        PROGRESS_NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                    )
                } else {
                    startForeground(PROGRESS_NOTIFICATION_ID, notification)
                }
            }
            ACTION_UPDATE -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "Creating Notes"
                val body = intent.getStringExtra(EXTRA_BODY) ?: ""
                val completed = intent.getIntExtra(EXTRA_COMPLETED, -1)
                val total = intent.getIntExtra(EXTRA_TOTAL, 0)
                val notification = buildProgressNotification(this, title, body, completed, total)
                val manager =
                    getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.notify(PROGRESS_NOTIFICATION_ID, notification)
            }
        }
        return START_NOT_STICKY
    }

    @SuppressLint("WakelockTimeout")
    private fun acquireLocks() {
        try {
            if (wakeLock?.isHeld != true) {
                val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKELOCK_TAG).apply {
                    setReferenceCounted(false)
                    acquire(15 * 60 * 1000L)
                }
            }
        } catch (_: Throwable) {}
        try {
            if (wifiLock?.isHeld != true) {
                val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                } else {
                    @Suppress("DEPRECATION")
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
                }
                wifiLock = wifi.createWifiLock(mode, WIFILOCK_TAG).apply {
                    setReferenceCounted(false)
                    acquire()
                }
            }
        } catch (_: Throwable) {}
    }

    private fun releaseLocks() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Throwable) {}
        wakeLock = null
        try {
            if (wifiLock?.isHeld == true) wifiLock?.release()
        } catch (_: Throwable) {}
        wifiLock = null
    }

    private fun stopGeneration() {
        releaseLocks()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        releaseLocks()
        super.onDestroy()
    }
}
