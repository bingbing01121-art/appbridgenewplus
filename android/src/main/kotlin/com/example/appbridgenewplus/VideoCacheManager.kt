package com.example.appbridgenewplus
import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.exoplayer.offline.Download
import androidx.media3.exoplayer.offline.DownloadManager
import androidx.media3.exoplayer.offline.DownloadRequest
import androidx.media3.exoplayer.offline.DownloadService
import java.io.File
import java.util.concurrent.Executor

@UnstableApi
object VideoCacheManager {
    private const val TAG = "VideoCacheManager"
    private var downloadManager: DownloadManager? = null
    private var cache: SimpleCache? = null
    private val handler = Handler(Looper.getMainLooper())
    private var progressRunnable: Runnable? = null

    // 速度计算相关的状态存储
    private val lastBytesMap = mutableMapOf<String, Long>()
    private val lastTimeMap = mutableMapOf<String, Long>()
    private val smoothedSpeedMap = mutableMapOf<String, Double>() // 存储平滑后的速度 (KB/s)
    private val m3u8TaskDurations = mutableMapOf<String, Int>() // 存储M3U8任务的总时长（秒）

    @Synchronized
    fun getCache(context: Context): SimpleCache {
        if (cache == null) {
            val cacheDir = File(context.applicationContext.cacheDir, "exoplayer_video_cache")
            val evictor = LeastRecentlyUsedCacheEvictor(500 * 1024 * 1024)
            cache = SimpleCache(
                cacheDir,
                evictor,
                StandaloneDatabaseProvider(context.applicationContext)
            )
            Log.d(TAG, "Cache initialized at: ${cacheDir.absolutePath}")
        }
        return cache!!
    }

    @Synchronized
    fun getDownloadManager(context: Context): DownloadManager {
        if (downloadManager == null) {
            val dataSourceFactory = DefaultHttpDataSource.Factory()
            downloadManager = DownloadManager(
                context.applicationContext,
                StandaloneDatabaseProvider(context.applicationContext),
                getCache(context),
                dataSourceFactory,
                java.util.concurrent.Executor { it.run() }
            ).apply {
                maxParallelDownloads = 3
                addListener(object : DownloadManager.Listener {
                    override fun onDownloadChanged(
                        downloadManager: DownloadManager,
                        download: Download,
                        finalException: Exception?
                    ) {
                        notifyProgress(download)
                    }
                })
            }
        }
        return downloadManager!!
    }

    fun startDownload(context: Context, id: String, url: String, duration: Int?) {
        Log.d(TAG, "startDownload requested: id=$id, url=$url, duration=$duration")
        if (duration != null && duration > 0) {
            m3u8TaskDurations[id] = duration
        }
        val mimeType = if (url.contains(".m3u8")) MimeTypes.APPLICATION_M3U8 else null
        val downloadRequest =
            DownloadRequest.Builder(id, Uri.parse(url)).setMimeType(mimeType).build()

        try {
            DownloadService.start(context, VideoDownloadService::class.java) // Explicitly start the service
            getDownloadManager(context).addDownload(downloadRequest) // Use addDownload from DownloadManager
        } catch (e: Exception) {
            Log.e(TAG, "Failed to send download command: ${e.message}")
        }
        startPolling(context)
    }

    private fun startPolling(context: Context) {
        if (progressRunnable != null) return
        progressRunnable = object : Runnable {
            override fun run() {
                val dm = getDownloadManager(context)
                val cursor = dm.downloadIndex.getDownloads()
                try {
                    while (cursor.moveToNext()) {
                        notifyProgress(cursor.download)
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error in polling: ${e.message}")
                } finally {
                    cursor.close()
                }
                handler.postDelayed(this, 1000)
            }
        }
        handler.post(progressRunnable!!)
    }

    private const val ESTIMATED_BITRATE_KBPS = 500 // 500 kbps

    private fun notifyProgress(download: Download) {
        val id = download.request.id
        val status = when (download.state) {
            Download.STATE_QUEUED -> "queued"
            Download.STATE_STOPPED -> "stopped"
            Download.STATE_DOWNLOADING -> "downloading"
            Download.STATE_COMPLETED -> "completed"
            Download.STATE_FAILED -> "failed"
            Download.STATE_REMOVING -> "canceled"
            Download.STATE_RESTARTING -> "restarting"
            else -> "unknown" // Fallback for any unexpected state
        }
        Log.d(TAG, "M3U8 Download: ID=${id}, State=${status}, BytesDownloaded=${download.bytesDownloaded}, TotalBytes=${download.contentLength}") // Added debug log


        val bytesDownloaded = download.bytesDownloaded
        // val sizeInMb = bytesDownloaded / (1024.0 * 1024.0) // This line was not used, can be commented out or removed

        val currentTime = System.currentTimeMillis()
        val lastBytes = lastBytesMap[id] ?: 0L
        val lastTime = lastTimeMap[id] ?: 0L

        var currentSpeedKbps = 0.0

        if (lastTime > 0 && currentTime > lastTime) {
            val bytesDiff = bytesDownloaded - lastBytes
            // 确保 bytesDiff 不为负数，它应该只增加或保持不变
            val effectiveBytesDiff = if (bytesDiff < 0) 0L else bytesDiff
            val timeDiffSeconds = (currentTime - lastTime) / 1000.0
            if (timeDiffSeconds > 0) {
                // 计算当前瞬时速度 (KB/s)
                val instantSpeed = (effectiveBytesDiff / 1024.0) / timeDiffSeconds

                // 指数移动平均 (EMA) 平滑算法：让速度显示更平稳
                // 新速度 = 0.3 * 瞬时速度 + 0.7 * 历史平滑速度
                val lastSmoothedSpeed = smoothedSpeedMap[id] ?: instantSpeed
                currentSpeedKbps = (instantSpeed * 0.3) + (lastSmoothedSpeed * 0.7)

                // 针对 M3U8 小文件下载的波动保护：如果速度突然降为0，保留一小部分惯性，不直接显示0
                if (instantSpeed == 0.0 && lastSmoothedSpeed > 10) {
                    currentSpeedKbps = lastSmoothedSpeed * 0.5
                }

                smoothedSpeedMap[id] = currentSpeedKbps
            }
        }

        lastBytesMap[id] = bytesDownloaded
        lastTimeMap[id] = currentTime

        // 格式化速度字符串
        val formattedSpeed = if (currentSpeedKbps >= 1024) {
            "%.2f MB/s".format(currentSpeedKbps / 1024.0)
        } else {
            "%.2f KB/s".format(currentSpeedKbps)
        }

        val progress = if (download.percentDownloaded != -1f) {
            download.percentDownloaded.toInt().coerceIn(0, 100)
        } else {
            val duration = m3u8TaskDurations[id]
            Log.d(TAG, "M3U8 Download: ID=${id}, Duration=${duration}")
            if (duration != null && duration > 0) {
                val totalBytes = duration * ESTIMATED_BITRATE_KBPS * 1000 / 8
                if (totalBytes > 0) {
                    val calculatedProgress = (bytesDownloaded * 100 / totalBytes).toInt().coerceIn(0, 100)
                    Log.d(TAG, "M3U8 Download: ID=${id}, Calculated Progress=${calculatedProgress}")
                    calculatedProgress
                } else {
                    0
                }
            } else {
                0
            }
        }

        val payload = mapOf(
            "id" to id,
            "status" to status,
            "progress" to progress,
            "bytesDownloaded" to bytesDownloaded,
            "bytesTotal" to download.contentLength,
            "speed" to formattedSpeed
        )

        handler.post {
            try {
                Log.d(TAG, "Notifying M3U8 progress: $payload")
                AppbridgenewplusPlugin.staticChannel?.invokeMethod("onM3u8DownloadProgress", payload)
            } catch (e: Exception) {
            }
        }
    }

    fun pauseDownload(context: Context, id: String) {
        Log.d(TAG, "pauseDownload requested: id=$id")
        getDownloadManager(context).setStopReason(id, 1) // Using 1 for user-initiated pause
    }

    fun resumeDownload(context: Context, id: String) {
        Log.d(TAG, "resumeDownload requested: id=$id")
        getDownloadManager(context).setStopReason(id, 0) // stopReason 0 to resume
    }

    fun cancelDownload(context: Context, id: String) {
        Log.d(TAG, "cancelDownload requested: id=$id")
        getDownloadManager(context).removeDownload(id)
    }

    fun getDownloadStatus(context: Context, id: String): Map<String, Any> {
        val downloadManager = getDownloadManager(context)
        val download = downloadManager.downloadIndex.getDownload(id)

        return if (download != null) {
            val status = when (download.state) {
                Download.STATE_QUEUED -> "queued"
                Download.STATE_STOPPED -> "stopped"
                Download.STATE_DOWNLOADING -> "downloading"
                Download.STATE_COMPLETED -> "completed"
                Download.STATE_FAILED -> "failed"
                Download.STATE_REMOVING -> "canceled"
                Download.STATE_RESTARTING -> "restarting"
                else -> "unknown"
            }
            mapOf(
                "id" to id,
                "status" to status,
                "progress" to download.percentDownloaded.toInt().coerceIn(0, 100),
                "bytesDownloaded" to download.bytesDownloaded,
                "bytesTotal" to download.contentLength,
                "message" to "Download status retrieved."
            )
        } else {
            mapOf(
                "id" to id,
                "status" to "not_found",
                "message" to "Download task not found."
            )
        }
    }
}
