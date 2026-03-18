package com.example.appbridgenewplus

import android.app.Notification
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.offline.Download
import androidx.media3.exoplayer.offline.DownloadManager
import androidx.media3.exoplayer.offline.DownloadService
import androidx.media3.exoplayer.scheduler.Scheduler

@UnstableApi
class VideoDownloadService : DownloadService(
    1, // FOREGROUND_NOTIFICATION_ID
    DEFAULT_FOREGROUND_NOTIFICATION_UPDATE_INTERVAL,
    "com.example.appbridgenewplus.DOWNLOAD_CHANNEL",
    R.string.download_channel_name, // Now using our newly defined resource
    0
) {
    override fun getDownloadManager(): DownloadManager {
        return VideoCacheManager.getDownloadManager(this)
    }

    override fun getScheduler(): Scheduler? {
        return null
    }

    override fun getForegroundNotification(
        downloads: MutableList<Download>,
        notMetRequirements: Int
    ): Notification {
        val channelId = "com.example.appbridgenewplus.DOWNLOAD_CHANNEL"
        
        val builder = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            Notification.Builder(this, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle(getString(R.string.app_name)) // Using our app_name resource
            .setContentText("Downloading video in background...")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .build()
    }
}
