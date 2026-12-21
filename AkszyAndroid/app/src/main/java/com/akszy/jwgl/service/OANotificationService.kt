package com.akszy.jwgl.service

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.akszy.jwgl.MainActivity
import com.akszy.jwgl.R
import com.akszy.jwgl.network.OAIMClient
import kotlinx.coroutines.*

object NotificationHelper {
    const val CHANNEL_IM = "oa_im_messages"
    const val CHANNEL_KEEPALIVE = "oa_im_keepalive"
    const val KEEPALIVE_NOTIFICATION_ID = 1001

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val imChannel = NotificationChannel(
            CHANNEL_IM,
            "OA 即时消息",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "同事发送的办公 OA 即时私信提醒"
            enableVibration(true)
            setShowBadge(true)
        }
        val keepaliveChannel = NotificationChannel(
            CHANNEL_KEEPALIVE,
            "OA 消息后台保活",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "保持 WebSocket 在线以便息屏或切后台时接收消息"
            setShowBadge(false)
        }
        nm.createNotificationChannel(imChannel)
        nm.createNotificationChannel(keepaliveChannel)
    }

    fun hasPostPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun showIncomingMessageNotification(
        context: Context,
        title: String,
        body: String,
        peerId: String,
        unreadTotal: Int
    ) {
        ensureChannels(context)
        if (!hasPostPermission(context)) return

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(MainActivity.EXTRA_OPEN_TAB, 1)
            putExtra(MainActivity.EXTRA_CHAT_PEER_ID, peerId)
        }
        val pi = PendingIntent.getActivity(
            context,
            peerId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(context, CHANNEL_IM)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title.ifBlank { "OA 新消息" })
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setNumber(unreadTotal.coerceAtLeast(1))
            .setContentIntent(pi)
            .build()

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(peerId.hashCode() and 0x7FFFFFFF, notification)
    }

    fun cancelPeerNotification(context: Context, peerId: String) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(peerId.hashCode() and 0x7FFFFFFF)
    }
}

class OAKeepAliveService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        NotificationHelper.ensureChannels(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            this.flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(MainActivity.EXTRA_OPEN_TAB, 1)
        }
        val pi = PendingIntent.getActivity(
            this,
            99,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val n = NotificationCompat.Builder(this, NotificationHelper.CHANNEL_KEEPALIVE)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("阿克苏教务 · OA 即时消息在线")
            .setContentText("保持后台长连接以接收同事消息提醒")
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(pi)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NotificationHelper.KEEPALIVE_NOTIFICATION_ID,
                n,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(NotificationHelper.KEEPALIVE_NOTIFICATION_ID, n)
        }

        scope.launch {
            runCatching { OAIMClient.ensureConnectedAndRefresh(applicationContext) }
        }
        return START_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelf(startId)
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    companion object {
        fun start(context: Context) {
            val intent = Intent(context, OAKeepAliveService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, OAKeepAliveService::class.java))
        }
    }
}
