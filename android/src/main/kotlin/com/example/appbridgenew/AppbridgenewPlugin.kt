package com.example.appbridgenew

//
//  AppbridgenewPlugin.kt
//  appbridgenewplus
//
//  Created by Appbridgenew on 2024/7/1.
//  此文件是 Appbridgenew Flutter 插件的 Android 主实现。
//  它负责处理来自 Flutter 的方法调用，并桥接到原生的 Android 功能。
//  包含事件发送、下载管理、环境信息获取、UI 操作、存储、权限、设备信息、分享、通知、认证支付以及多媒体内容处理等模块。
//

import android.annotation.TargetApi
import android.app.Activity
import android.app.ActivityManager
import android.app.DownloadManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.database.Cursor
import android.graphics.drawable.Icon
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.StatFs
import android.provider.Settings
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import androidx.annotation.NonNull
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import java.io.BufferedReader
import java.io.File
import java.io.FileReader
import java.security.MessageDigest // 添加在顶部
import java.util.concurrent.TimeUnit
import kotlin.text.toRegex // 新增
import android.util.Log
import androidx.media3.common.util.UnstableApi
import io.flutter.plugin.common.PluginRegistry.ActivityResultListener

// ExoPlayer imports
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.PlaybackException

import com.arthenica.ffmpegkit.FFmpegKit
import com.arthenica.ffmpegkit.FFmpegSession
import com.arthenica.ffmpegkit.FFmpegSessionCompleteCallback
import com.arthenica.ffmpegkit.LogCallback
import com.arthenica.ffmpegkit.StatisticsCallback
import com.arthenica.ffmpegkit.Statistics
import com.arthenica.ffmpegkit.ReturnCode
import com.arthenica.ffmpegkit.SessionState
import com.arthenica.ffmpegkit.FFprobeKit // For getting duration from M3U8
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch


@UnstableApi
class AppbridgenewPlugin : FlutterPlugin, MethodCallHandler,
    ActivityAware, ActivityResultListener {

    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var mActivity: Activity? = null
    private var connectivityManager: ConnectivityManager? = null // 新增
    private var networkCallback: ConnectivityManager.NetworkCallback? = null // 新增
    private var downloadCompleteReceiver: BroadcastReceiver? = null // 新增
    private var lastNetworkType: String? = null
    private val INSTALL_UNKNOWN_APPS_REQUEST_CODE = 12348
    private val downloadProgressHandler = Handler(Looper.getMainLooper())
    private val downloadProgressRunnable = object : Runnable {
        override fun run() {
            checkDownloadProgress()
            downloadProgressHandler.postDelayed(this, 1000) // Poll every 1 second
        }
    }

    companion object {
        private val players = mutableMapOf<String, ExoPlayer>()
        private val m3u8DownloadTasks =
            mutableMapOf<String, FFmpegSession>() // taskId -> FFmpegSession
        private val m3u8DownloadProgressTrackers =
            mutableMapOf<String, Pair<Long, Long>>() // taskId -> (lastTimestamp, lastBytes)
            private val m3u8TaskTotalBytes = mutableMapOf<String, Int>()
            private val m3u8ToMp4TaskDurations = mutableMapOf<String, Double>() // taskId -> totalBytes (if available)
            private val previousStatistics = mutableMapOf<String, Statistics>()

        fun getVideoPlayer(id: String): ExoPlayer? = players[id]
        fun releaseVideoPlayer(id: String) {
            players[id]?.release()
            players.remove(id)
            // Emit player.stop event when player is released
            staticChannel?.invokeMethod(
                "onVideoStateChanged", mapOf("id" to id, "state" to "player.stop")
            )
        }

        var staticChannel: MethodChannel? = null
        lateinit var staticContext: Context
        var activeVideoPlayerActivity: VideoPlayerActivity? = null // 新增：对当前活动的 VideoPlayerActivity 的引用
        val downloadIdMap = mutableMapOf<Long, String>()
        val dartDownloadIdMap = mutableMapOf<String, Long>()
        val activePollingDownloads = mutableSetOf<Long>()
        val pathToFileIdMap = mutableMapOf<String, Long>()
        private val downloadSpeedTracker =
            mutableMapOf<Long, Pair<Long, Long>>() // downloadId -> (timestamp, bytesSoFar)
        private val lastKnownGoodSpeeds =
            mutableMapOf<Long, Double>() // downloadId -> last non-zero speed

        // 辅助函数，用于生成 SHA1 哈希值
        fun sha1(input: String): String {
            val md = MessageDigest.getInstance("SHA-1")
            val hash = md.digest(input.toByteArray())
            return hash.fold("") { str, it: Byte -> str + "%02x".format(it) }
        }

        // 辅助函数，用于获取 M3U8 视频片段的专用缓存目录
        fun getM3u8CacheDir(context: Context, id: String): File {
            val cacheDir = File(context.cacheDir, "m3u8_video_cache")
            val videoCacheDir = File(cacheDir, id)
            videoCacheDir.mkdirs()
            return videoCacheDir
        }

        // 辅助函数，用于获取 M3U8 缩略图的专用缓存目录
        fun getThumbnailCacheDir(context: Context, id: String): File {
            val cacheDir = File(context.cacheDir, "m3u8_thumbnail_cache")
            val thumbnailCacheDir = File(cacheDir, id)
            thumbnailCacheDir.mkdirs()
            return thumbnailCacheDir
        }

        // 辅助函数，用于记录目录内容
        // 辅助函数，用于记录 FFprobe 信息
        fun logFFprobeInfo(tag: String, info: Map<String, Any?>) {
            Log.d(tag, "FFprobe Info: durationMs=${info["durationMs"]}, totalSizeBytes=${info["totalSizeBytes"]}")
        }
        // 辅助函数，用于使用 FFprobe 获取 M3U8 流信息
        private fun getM3u8StreamInfo(url: String): Map<String, Any?> {
            // 用于从 M3U8 获取时长和大小的命令（注意：大小可能是近似值或清单大小）
            val command = "-v error -show_entries format=duration,size -of default=noprint_wrappers=1:nokey=1 \"$url\""
            val session = FFprobeKit.execute(command)

            if (ReturnCode.isSuccess(session.returnCode)) {
                val output = session.allLogsAsString
                val lines = output.trim().split("\n")
                if (lines.size >= 2) {
                    val durationSeconds = lines[0].toDoubleOrNull() ?: 0.0
                    val sizeBytes = lines[1].toLongOrNull() ?: 0L // 这可能是近似值或仅是清单大小

                    return mapOf(
                        "durationMs" to (durationSeconds * 1000).toLong(),
                        "totalSizeBytes" to sizeBytes
                    )
                }
            }
            return mapOf("durationMs" to 0L, "totalSizeBytes" to 0L)
        }

    }

    override fun onAttachedToEngine(@NonNull flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        context = flutterPluginBinding.applicationContext
        channel =
            MethodChannel(flutterPluginBinding.binaryMessenger, "com.example.appbridgenew/app")
        channel.setMethodCallHandler(this)
        staticChannel = channel
        staticContext = context

        // 初始化并注册 NetworkCallback 以监听 network.change 事件
        connectivityManager =
            context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        networkCallback = @TargetApi(Build.VERSION_CODES.LOLLIPOP)
        object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                super.onAvailable(network)
                sendNetworkChangeEvent()
            }

            override fun onLost(network: Network) {
                super.onLost(network)
                sendNetworkChangeEvent()
            }

            override fun onCapabilitiesChanged(
                network: Network,
                networkCapabilities: NetworkCapabilities
            ) {
                super.onCapabilitiesChanged(network, networkCapabilities)
                sendNetworkChangeEvent()
            }
        }
        connectivityManager?.registerDefaultNetworkCallback(networkCallback!!) // 注册网络变化监听
        sendNetworkChangeEvent() // 发送初始网络状态

        // 注册 BroadcastReceiver 以监听下载完成事件
        downloadCompleteReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == DownloadManager.ACTION_DOWNLOAD_COMPLETE) {
                    val downloadId = intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -1L)
                    if (downloadId != -1L) {
                        val downloadManager =
                            context?.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        val query = DownloadManager.Query().setFilterById(downloadId)
                        var cursor: Cursor? = null
                        try {
                            cursor = downloadManager.query(query)
                            if (cursor != null && cursor.moveToFirst()) {
                                val statusColumn =
                                    cursor.getColumnIndex(DownloadManager.COLUMN_STATUS)
                                val reasonColumn =
                                    cursor.getColumnIndex(DownloadManager.COLUMN_REASON)
                                val bytesDownloadedColumn =
                                    cursor.getColumnIndex(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
                                val bytesTotalColumn =
                                    cursor.getColumnIndex(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
                                val localUriColumn =
                                    cursor.getColumnIndex(DownloadManager.COLUMN_LOCAL_URI)

                                val status = cursor.getInt(statusColumn)
                                val reason = cursor.getInt(reasonColumn)
                                val bytesDownloaded = cursor.getLong(bytesDownloadedColumn)
                                val bytesTotal = cursor.getLong(bytesTotalColumn)
                                val localUri = cursor.getString(localUriColumn)
                                val downloadUrl = downloadIdMap[downloadId]

                                val downloadStatus = when (status) {
                                    DownloadManager.STATUS_SUCCESSFUL -> "completed"
                                    DownloadManager.STATUS_FAILED -> "failed"
                                    DownloadManager.STATUS_PAUSED -> "paused" // 对于 COMPLETE 操作不应该发生
                                    else -> "未知"
                                }

                                staticChannel?.invokeMethod(
                                    "onDownloadUpdate", mapOf(
                                        "id" to downloadId.toString(),
                                        "status" to downloadStatus,
                                        "progress" to if (bytesTotal > 0) ((bytesDownloaded * 100) / bytesTotal).toInt() else 0,
                                        "path" to localUri,
                                        "error" to (if (downloadStatus == "failed") reason.toString() else null)
                                    )
                                )
                                downloadIdMap.remove(downloadId) // Clean up
                            }
                        } catch (e: Exception) {
                            // 下载完成广播错误处理
                        } finally {
                            cursor?.close()
                        }
                    }
                }
            }
        }
        context.registerReceiver(
            downloadCompleteReceiver,
            IntentFilter(DownloadManager.ACTION_DOWNLOAD_COMPLETE),
            Context.RECEIVER_NOT_EXPORTED
        )
    }

    @TargetApi(Build.VERSION_CODES.LOLLIPOP)
    override fun onDetachedFromEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        staticChannel = null // 关键：清除静态通道
        players.values.forEach { it.release() }
        players.clear()

        networkCallback?.let {
            connectivityManager?.unregisterNetworkCallback(it)
        }
        connectivityManager = null
        networkCallback = null
        downloadProgressHandler.removeCallbacks(downloadProgressRunnable)

        downloadCompleteReceiver?.let {
            context.unregisterReceiver(it)
        }
        downloadCompleteReceiver = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        mActivity = binding.activity
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        mActivity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        mActivity = binding.activity
    }

    override fun onDetachedFromActivity() {
        mActivity = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {

        if (requestCode == INSTALL_UNKNOWN_APPS_REQUEST_CODE) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (mActivity?.packageManager?.canRequestPackageInstalls() == true) {
                    // 成功
                } else {
                    // 失败
                }
            }
            return true
        }
        return false
    }

    private fun sendNetworkChangeEvent() {
        val currentNetworkType = getCurrentNetworkType()
        if (currentNetworkType != lastNetworkType) {
            lastNetworkType = currentNetworkType
            mActivity?.runOnUiThread {
                staticChannel?.invokeMethod(
                    "onNetworkChange",
                    mapOf("networkType" to currentNetworkType)
                )
            }
        }
    }

    private fun getCurrentNetworkType(): String {
        val capabilities =
            connectivityManager?.getNetworkCapabilities(connectivityManager?.activeNetwork)
        if (capabilities != null) {
            if (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                return "wifi"
            } else if (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)) {
                return "cellular"
            } else if (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) {
                return "ethernet"
            }
        }
        return "none"
    }

    override fun onMethodCall(
        @NonNull call: MethodCall,
        @NonNull result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        when (call.method) {
            "video.open" -> {
                val id = call.argument<String>("id")
                val url = call.argument<String>("url")
                val title = call.argument<String>("title")
                if (id == null || url == null) {
                    result.error("INVALID_ARGS", "ID 和 URL 是必需的。", null)
                    return
                }
                initVideoPlayer(id, url, title)
                result.success(mapOf("status" to "已启动", "id" to id))
            }
            "playVideo" -> {
                players[call.argument<String>("id")]?.play(); result.success(true)
            }
            "pauseVideo" -> {
                players[call.argument<String>("id")]?.pause(); result.success(true)
            }
            "seekVideo" -> {
                val id = call.argument<String>("id")
                val position = call.argument<Long>("positionMs")
                if (position != null) players[id]?.seekTo(position)
                result.success(true)
            }
            "stopVideo" -> {
                val id = call.argument<String>("id")
                if (id != null) releaseVideoPlayer(id)
                result.success(true)
            }
            "setVolume" -> {
                val id = call.argument<String>("id")
                val volume = call.argument<Double>("volume")
                if (volume != null) players[id]?.volume = volume.toFloat()
                result.success(true)
            }
            "setPlaybackRate" -> {
                val id = call.argument<String>("id")
                val rate = call.argument<Double>("rate")
                if (rate != null) players[id]?.setPlaybackSpeed(rate.toFloat())
                result.success(true)
            }
            "enterPipMode" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    if (mActivity != null) {
                        try {
                            val aspectRatio = android.util.Rational(16, 9)
                            val params = android.app.PictureInPictureParams.Builder()
                                .setAspectRatio(aspectRatio)
                                .build()
                            mActivity?.enterPictureInPictureMode(params)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("PIP_ERROR", "Failed to enter PIP mode: ${e.message}", e.toString())
                        }
                    } else {
                        result.error("PIP_ERROR", "No active activity to enter PIP mode.", null)
                    }
                } else {
                    result.error("PIP_ERROR", "PIP mode is not supported on this device.", null)
                }
                return
            }
            "exitPipMode" -> {
                if (mActivity != null) {
                    val intent = mActivity?.packageManager?.getLaunchIntentForPackage(context.packageName)
                    if (intent != null) {
                        intent.addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                        mActivity?.startActivity(intent)
                    }
                }
                result.success(true)
                return
            }
            "novel.open" -> {
                val intent = Intent(context, NovelReaderActivity::class.java).apply {
                    putExtra("NOVEL_ID", call.argument<String>("id"))
                    putExtra("NOVEL_URL", call.argument<String>("url")!!)
                    putExtra("NOVEL_TITLE", call.argument<String>("title")!!)
                }
                mActivity?.startActivity(intent)
                result.success(
                    mapOf(
                        "status" to "launched",
                        "id" to call.argument<String>("id")
                    )
                )
            }
            "novelReaderDismissed" -> {
                mActivity?.runOnUiThread { channel.invokeMethod("novelReaderDismissed", null) }
                result.success(true)
            }
            "getPlatformVersion" -> result.success("Android ${Build.VERSION.RELEASE}")
            "getStatus" -> handleGetStatus(result)
            "getEnv" -> handleGetEnv(result)
            "setVpn" -> handleSetVpn(
                call.argument<Boolean>("on") ?: false,
                call.argument<Map<String, Any>>("config"),
                result
            )
            "addShortcuts" -> addShortcut(
                call.argument<String>("title")!!,
                call.argument<String>("url")!!,
                result
            )
            "setAppIcon" -> setAppIcon(call.argument<String>("styleId")!!, result)
            "openSystemSettings" -> handleOpenSystemSettings(
                call.argument<String>("section")!!,
                result
            )
            "exitApp" -> {
                if (mActivity != null) {
                    mActivity?.finishAndRemoveTask()
                    result.success(true)
                } else {
                    result.error(
                        "ACTIVITY_UNAVAILABLE",
                        "Activity is not available to exit the app.",
                        null
                    )
                }
            }
            "minimizeApp" -> {
                if (mActivity != null) {
                    mActivity?.moveTaskToBack(true)
                    result.success(true)
                } else {
                    result.error(
                        "ACTIVITY_UNAVAILABLE",
                        "Activity is not available to minimize the app.",
                        null
                    )
                }
            }
            "getStorageInfo" -> handleGetStorageInfo(result)
            "getMemoryInfo" -> handleGetMemoryInfo(result)
            "getCpuInfo" -> handleGetCpuInfo(result)
            "getInstallationIds" -> handleGetInstallationIds(result)
            "getToken" -> handleGetToken(result)
            "refreshToken" -> handleRefreshToken(result)
            "pay" -> handleMakePayment(
                call.argument<String>("productId")!!,
                call.argument<String>("payType")!!,
                null,
                result
            )
            "m3u8Download" -> handleM3u8Download(call, result)
            "m3u8Pause" -> handleM3u8Pause(call, result)
            "m3u8Resume" -> handleM3u8Resume(call, result)
            "m3u8Cancel" -> handleM3u8Cancel(call, result)
            "m3u8Status" -> handleM3u8Status(call, result)
            "m3u8ToMp4" -> handleM3u8ToMp4(call, result)
            "downloadStart" -> handleDownloadStart(call, result)
            "apkDownload" -> handleApkDownload(call, result)
            "apkInstall" -> installApk(call.argument<String>("path")!!, result)
            "apkOpen" -> handleOpenApp(call.argument<String>("packageName")!!, result)
            "apkIsInstalled" -> isAppInstalled(call.argument<String>("packageName")!!, result)
            "clearCache" -> handleClearCache(call.argument<String>("type")!!, result)
            "clearImageCache" -> handleClearCache("images", result)
            "clearWebViewData" -> handleClearCache("webview", result)
            "openDeepLink" -> handleOpenDeepLink(call.argument<String>("url")!!, result)
            "parseDeepLink" -> {
                val url = call.argument<String>("url")
                handleParseDeepLink(url, result)
            }
            "isVpnEnabled" -> handleIsVpnEnabled(result)
            "isNetworkRestricted" -> handleIsNetworkRestricted(result)
            "isLowMemory" -> handleIsLowMemory(result)
            "getWebViewCacheSize" -> handleGetWebViewCacheSize(result)
            "checkM3u8CacheStatus" -> handleCheckM3u8CacheStatus(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleCheckM3u8CacheStatus(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")
        if (url == null) {
            result.error("INVALID_ARGUMENT", "URL is required for checkM3u8CacheStatus.", null)
            return
        }

        try {
            val m3u8Id = sha1(url)
            val m3u8CacheDir = getM3u8CacheDir(context, m3u8Id)
            val mp4File = File(m3u8CacheDir, "${m3u8Id}.mp4") // Change to .mp4
            val isCached = mp4File.exists() && mp4File.isFile // Simplify check, directory will exist if mp4File exists
            val thumbnailPaths: MutableList<String> = mutableListOf()
            var thumbnailInterval: Int = 0
            val thumbnailsDir = getThumbnailCacheDir(context, m3u8Id)

            if (isCached) {
                if (thumbnailsDir.exists() && thumbnailsDir.isDirectory && thumbnailsDir.listFiles()?.isNotEmpty() == true) {
                    val existingThumbnails = thumbnailsDir.listFiles { file ->
                        file.isFile && file.extension == "jpg"
                    }?.map { it.absolutePath }?.sorted() ?: listOf()

                    thumbnailPaths.addAll(existingThumbnails)
                    thumbnailInterval = 10
                }
            }

            if (isCached) {
                val localPath = "file://${mp4File.absolutePath}"
                result.success(mapOf(
                    "isCached" to true,
                    "localPath" to localPath,
                    "thumbnailPaths" to thumbnailPaths,
                    "thumbnailInterval" to thumbnailInterval
                ))
            } else {
                result.success(mapOf(
                    "isCached" to false,
                    "thumbnailPaths" to thumbnailPaths,
                    "thumbnailInterval" to thumbnailInterval
                ))
            }
        } catch (e: Exception) {
            result.error("CACHE_CHECK_ERROR", "Failed to check M3U8 cache: ${e.message}", null)
        }
    }

    private fun copyFile(sourceFile: File, destFile: File): Boolean {
        return try {
            destFile.parentFile?.mkdirs()
            sourceFile.inputStream().use { input ->
                destFile.outputStream().use { output ->
                    input.copyTo(output)
                }
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun handleIsVpnEnabled(result: io.flutter.plugin.common.MethodChannel.Result) {
        try {
            val connectivityManager =
                context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            var isVpn = false
            for (network in connectivityManager.allNetworks) {
                val capabilities = connectivityManager.getNetworkCapabilities(network)
                if (capabilities != null && capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) {
                    isVpn = true
                    break
                }
            }
            result.success(isVpn)
        } catch (e: Exception) {
            result.error("VPN_ERROR", "Failed to check VPN status: ${e.message}", null)
        }
    }

    private fun handleGetWebViewCacheSize(result: io.flutter.plugin.common.MethodChannel.Result) {
        if (mActivity == null) {
            result.error("NO_ACTIVITY", "Plugin is not attached to an activity.", null)
            return
        }

        mActivity?.runOnUiThread {
            try {
                var totalCacheSize: Long = 0

                val webViewCacheDir = File(context.cacheDir, "webview")
                if (webViewCacheDir.exists()) {
                    totalCacheSize += webViewCacheDir.walkTopDown().filter { it.isFile }
                        .map { it.length() }.sum()
                }
                if (context.cacheDir.exists()) {
                    totalCacheSize += context.cacheDir.walkTopDown().filter { it.isFile }
                        .map { it.length() }.sum()
                }
                result.success(totalCacheSize)
            } catch (e: Exception) {
                result.error(
                    "CACHE_SIZE_ERROR",
                    "Failed to get WebView cache size: ${e.message}",
                    null
                )
            }
        }
    }

    private fun clearWebViewData(result: MethodChannel.Result) {
        if (mActivity == null) {
            result.success(false)
            return
        }
        mActivity?.runOnUiThread {
            try {
                val cookieManager = CookieManager.getInstance()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                    cookieManager.removeAllCookies(null)
                } else {
                    CookieManager.getInstance().removeAllCookie()
                }

                WebStorage.getInstance().deleteAllData()

                val webView = WebView(context)
                webView.clearCache(true)
                webView.destroy()

                result.success(true)
            } catch (e: Exception) {
                result.error("WEBVIEW_CLEAR_ERROR", e.message, null)
            }
        }
    }

    private fun initVideoPlayer(id: String, url: String, title: String?) {
        releaseVideoPlayer(id)
        val player = ExoPlayer.Builder(context).build().apply {
            setMediaItem(MediaItem.fromUri(url))
            prepare()
            playWhenReady = true
        }
        player.addListener(object : Player.Listener {
            private var isSeeking = false

            override fun onPlaybackStateChanged(playbackState: Int) {
                val event = when (playbackState) {
                    Player.STATE_IDLE -> "player.空闲"
                    Player.STATE_BUFFERING -> "player.缓冲中"
                    Player.STATE_READY -> "player.就绪"
                    Player.STATE_ENDED -> "player.ended"
                    else -> null
                }
                event?.let {
                    mActivity?.runOnUiThread {
                        channel.invokeMethod(
                            "onVideoStateChanged",
                            mapOf("id" to id, "state" to it)
                        )
                    }
                }
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                val event = if (isPlaying) "player.play" else "player.pause"
                mActivity?.runOnUiThread {
                    channel.invokeMethod(
                        "onVideoStateChanged",
                        mapOf("id" to id, "state" to event)
                    )
                }
            }

            override fun onPlayerError(error: PlaybackException) {
                mActivity?.runOnUiThread {
                    channel.invokeMethod(
                        "onVideoStateChanged", mapOf(
                            "id" to id,
                            "state" to "player.error",
                            "code" to error.errorCode.toString(),
                            "message" to error.message
                        )
                    )
                }
            }

            override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) {
                mActivity?.runOnUiThread {
                    channel.invokeMethod(
                        "onVideoStateChanged", mapOf(
                            "id" to id,
                            "state" to "player.rate.change",
                            "speed" to playbackParameters.speed
                        )
                    )
                }
            }

            override fun onPositionDiscontinuity(
                oldPosition: Player.PositionInfo,
                newPosition: Player.PositionInfo,
                reason: Int
            ) {
                if (reason == Player.DISCONTINUITY_REASON_SEEK) {
                    mActivity?.runOnUiThread {
                        channel.invokeMethod(
                            "onVideoStateChanged", mapOf(
                                "id" to id,
                                "state" to "player.seek",
                                "position" to newPosition.positionMs,
                                "oldPosition" to oldPosition.positionMs
                            )
                        )
                    }
                }
            }

            override fun onVolumeChanged(volume: Float) {
                val event = if (volume == 0f) "player.muted" else "player.unmuted"
                mActivity?.runOnUiThread {
                    channel.invokeMethod(
                        "onVideoStateChanged",
                        mapOf("id" to id, "state" to event, "volume" to volume)
                    )
                }
            }
        })
        players[id] = player
        val intent = Intent(mActivity ?: context, VideoPlayerActivity::class.java).apply {
            putExtra("videoId", id)
            putExtra("title", title)
            if (mActivity == null) {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        }
        (mActivity ?: context).startActivity(intent)
    }

    private fun handleGetStatus(result: MethodChannel.Result) {
        val statusMap = mutableMapOf<String, Any>()
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val appProcesses = activityManager.runningAppProcesses
        val packageName = context.packageName
        var isForeground = false
        if (appProcesses != null) {
            for (processInfo in appProcesses) {
                if (processInfo.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND &&
                    processInfo.processName == packageName) {
                    isForeground = true
                    break
                }
            }
        }
        statusMap["foreground"] = isForeground

        val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        statusMap["powerSave"] = powerManager.isPowerSaveMode

        val connectivityManager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        var isVpn = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            for (network in connectivityManager.allNetworks) {
                val capabilities = connectivityManager.getNetworkCapabilities(network)
                if (capabilities != null && capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) {
                    isVpn = true
                    break
                }
            }
        }
        statusMap["vpnEnabled"] = isVpn

        var isNetworkRestricted = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val capabilities = connectivityManager.getNetworkCapabilities(connectivityManager.activeNetwork)
            if (capabilities != null) {
                isNetworkRestricted = !capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            }
        } else {
            val activeNetworkInfo = connectivityManager.activeNetworkInfo
            if (activeNetworkInfo != null && activeNetworkInfo.isConnected) {
                isNetworkRestricted = connectivityManager.isActiveNetworkMetered
            }
        }
        statusMap["networkRestricted"] = isNetworkRestricted
        result.success(statusMap)
    }

    private fun handleOpenDeepLink(
        url: String?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        if (url == null) {
            result.error("INVALID_ARGUMENT", "URL is required for openDeepLink.", null)
            return
        }
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("DEEPLINK_ERROR", "Failed to open deeplink: ${e.message}", null)
        }
    }

    private fun handleGetEnv(result: io.flutter.plugin.common.MethodChannel.Result) {
        val envInfo = mutableMapOf<String, Any?>()
        envInfo["appId"] = context.packageName
        envInfo["isDebug"] =
            (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0

        try {
            val packageInfo = context.packageManager.getPackageInfo(context.packageName, 0)
            envInfo["appName"] =
                packageInfo.applicationInfo.loadLabel(context.packageManager).toString()
            envInfo["appVersion"] = packageInfo.versionName
            envInfo["buildNumber"] = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                packageInfo.longVersionCode.toString()
            } else {
                packageInfo.versionCode.toString()
            }
        } catch (e: PackageManager.NameNotFoundException) {
            result.success(envInfo)
        }
    }

    private fun handleSetVpn(
        on: Boolean,
        config: Map<String, Any>?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        val intent = Intent(Settings.ACTION_VPN_SETTINGS)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

        if (mActivity != null && mActivity?.packageManager?.let { intent.resolveActivity(it) } != null) {
            mActivity?.startActivity(intent)
            result.success(mapOf("action" to "open_vpn_settings", "success" to true, "message" to "VPN settings opened successfully."))
        } else if (context.packageManager?.let { intent.resolveActivity(it) } != null) {
            context.startActivity(intent)
            result.success(mapOf("action" to "open_vpn_settings", "success" to true, "message" to "VPN settings opened successfully."))
        } else {
            result.error("VPN_SETTINGS_UNAVAILABLE", "No activity found to handle VPN settings intent.", mapOf("action" to "open_vpn_settings", "success" to false, "message" to "VPN settings activity not found."))
        }
    }

    private fun handleIsNetworkRestricted(result: io.flutter.plugin.common.MethodChannel.Result) {
        val connectivityManager =
            context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        var isRestricted = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val capabilities =
                connectivityManager.getNetworkCapabilities(connectivityManager.activeNetwork)
            if (capabilities != null) {
                isRestricted =
                    !capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            }
        } else {
            val activeNetworkInfo = connectivityManager.activeNetworkInfo
            if (activeNetworkInfo != null && activeNetworkInfo.isConnected) {
                isRestricted = connectivityManager.isActiveNetworkMetered
            }
        }
        result.success(isRestricted)
    }

    private fun handleIsLowMemory(result: io.flutter.plugin.common.MethodChannel.Result) {
        val activityManager =
            context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memoryInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memoryInfo)
        result.success(memoryInfo.lowMemory)
    }

    private fun addShortcut(
        title: String,
        url: String,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N_MR1) {
            val shortcutManager = context.getSystemService(ShortcutManager::class.java)

            val shortcutIntent = Intent(context, ShortcutDispatcherActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK

                if (url != "about:blank" && url.isNotEmpty()) {
                    val encodedUrl = Uri.encode(url)
                    data = Uri.parse("appbridgenew://shortcut?shortcut_url=$encodedUrl")
                } else {
                    data = Uri.parse("appbridgenew://shortcut")
                }
            }

            val dynamicShortcut = ShortcutInfo.Builder(context, title)
                .setShortLabel(title)
                .setLongLabel("打开 $title")
                .setIcon(Icon.createWithResource(context, getCurrentLauncherIconResId()))
                .setIntent(shortcutIntent)
                .build()

            try {
                shortcutManager.dynamicShortcuts = listOf(dynamicShortcut)
                result.success(true)
            } catch (e: Exception) {
                result.error("DYNAMIC_SHORTCUT_ERROR", "Failed to set dynamic shortcut: ${e.message}", null)
            }
        } else {
            result.error(
                "UNAVAILABLE",
                "Dynamic shortcuts are not supported on this device (API < 25).",
                null
            )
        }
    }

    private fun getCurrentLauncherIconResId(): Int {
        val packageManager = context.packageManager
        val packageName = context.packageName

        val allLauncherComponentNames = listOf(
            ComponentName(packageName, "$packageName.MainActivity"),
            ComponentName(packageName, "$packageName.DefaultLauncherAlias"),
            ComponentName(packageName, "$packageName.FestivalLauncherAlias")
        )

        for (componentName in allLauncherComponentNames) {
            try {
                val state = packageManager.getComponentEnabledSetting(componentName)
                if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                    val activityInfo =
                        packageManager.getActivityInfo(
                            componentName,
                            PackageManager.GET_META_DATA
                        )
                    return activityInfo.iconResource
                }
            } catch (e: PackageManager.NameNotFoundException) {
                // Ignore
            }
        }
        return context.applicationInfo.icon
    }

    private fun setAppIcon(
        styleId: String,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        val packageManager = context.packageManager
        val packageName = context.packageName

        val allComponentNames = listOf(
            ComponentName(packageName, "$packageName.MainActivity"),
            ComponentName(packageName, "$packageName.DefaultLauncherAlias"),
            ComponentName(packageName, "$packageName.FestivalLauncherAlias")
        )

        var success = false
        var targetComponentName: ComponentName? = null

        if (styleId.equals("MainActivity", true) || styleId.equals(
                "default",
                true
            )) {
            targetComponentName = ComponentName(packageName, "$packageName.MainActivity")
        } else if (styleId.equals("DefaultLauncherAlias", true)) {
            targetComponentName =
                ComponentName(packageName, "$packageName.DefaultLauncherAlias")
        } else if (styleId.equals("FestivalLauncherAlias", true) || styleId.equals(
                "festival",
                true
            )) {
            targetComponentName =
                ComponentName(packageName, "$packageName.FestivalLauncherAlias")
        }

        if (targetComponentName != null) {
            for (component in allComponentNames) {
                val state = if (component == targetComponentName) {
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                } else {
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                }
                packageManager.setComponentEnabledSetting(
                    component,
                    state,
                    PackageManager.DONT_KILL_APP
                )
            }
            success = true
        }

        if (success) {
            result.success(true)
        } else {
            result.error(
                "INVALID_STYLE_ID",
                "No matching app icon style found for: $styleId",
                null
            )
        }
    }

    private fun handleOpenSystemSettings(
        section: String?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        val intent = when (section) {
            "general" -> Intent(Settings.ACTION_SETTINGS)
            "wifi" -> Intent(Settings.ACTION_WIFI_SETTINGS)
            "bluetooth" -> Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
            "notifications" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
            }

            "location" -> Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
            "sound" -> Intent(Settings.ACTION_SOUND_SETTINGS)
            "display" -> Intent(Settings.ACTION_DISPLAY_SETTINGS)
            "security" -> Intent(Settings.ACTION_SECURITY_SETTINGS)
            "apps" -> Intent(Settings.ACTION_APPLICATION_SETTINGS)
            "date" -> Intent(Settings.ACTION_DATE_SETTINGS)
            "locale" -> Intent(Settings.ACTION_LOCALE_SETTINGS)
            else -> null
        }

        if (intent != null) {
            try {
                if (mActivity != null) {
                    mActivity?.startActivity(intent)
                } else {
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    context.startActivity(intent)
                }
                result.success(true)
            } catch (e: Exception) {
                result.error(
                    "UNAVAILABLE",
                    "Could not open settings section: ${e.message}",
                    null
                )
            }
        } else {
            result.error(
                "INVALID_ARGUMENT",
                "Unknown or unsupported settings section: $section",
                null
            )
        }
    }

    private fun handleGetStorageInfo(result: io.flutter.plugin.common.MethodChannel.Result) {
        val bytesInMb = 1024L * 1024L
        var totalBytes = 0L
        var freeBytes = 0L

        try {
            val internalStat = StatFs(Environment.getDataDirectory().path)
            totalBytes += internalStat.blockCountLong * internalStat.blockSizeLong
            freeBytes += internalStat.availableBlocksLong * internalStat.blockSizeLong
        } catch (e: Exception) {
            // Ignore
        }

        if (Environment.getExternalStorageState() == Environment.MEDIA_MOUNTED) {
            try {
                val externalStat = StatFs(Environment.getExternalStorageDirectory().path)
                totalBytes += externalStat.blockCountLong * externalStat.blockSizeLong
                freeBytes += externalStat.availableBlocksLong * externalStat.blockSizeLong
            } catch (e: Exception) {
                // Ignore
            }
        }

        val storageInfo = mutableMapOf(
            "total" to totalBytes / bytesInMb,
            "free" to freeBytes / bytesInMb,
            "unit" to "MB"
        )
        result.success(storageInfo)
    }

    private fun handleGetMemoryInfo(result: io.flutter.plugin.common.MethodChannel.Result) {
        val bytesInMb = 1024L * 1024L
        val activityManager =
            context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memoryInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memoryInfo)

        val memoryMap = mapOf(
            "total" to memoryInfo.totalMem / bytesInMb,
            "free" to memoryInfo.availMem / bytesInMb,
            "lowMemory" to memoryInfo.lowMemory,
            "unit" to "MB"
        )
        result.success(memoryMap)
    }


    private fun handleGetCpuInfo(result: io.flutter.plugin.common.MethodChannel.Result) {
        try {
            val cpuInfo = mutableMapOf<String, Any>()
            cpuInfo["cores"] = Runtime.getRuntime().availableProcessors()
            cpuInfo["arch"] = System.getProperty("os.arch") ?: "unknown"
            var cpuFrequency = "unknown"

            try {
                val reader = BufferedReader(FileReader("/proc/cpuinfo"))
                var line: String?
                while (reader.readLine().also { line = it } != null) {
                    if (line!!.startsWith("cpu MHz")) {
                        cpuFrequency = "${line!!.split(":")[1].trim()} MHz"
                        break
                    }
                }
                reader.close()
            } catch (e: Exception) {
                // Ignore
            }
            cpuInfo["frequency"] = cpuFrequency
            result.success(cpuInfo)
        } catch (e: Exception) {
            result.error("CPU_ERROR", "Failed to get CPU info: ${e.message}", null)
        }
    }

    private fun handleParseDeepLink(
        url: String?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        val targetUrl = url ?: mActivity?.intent?.dataString
        if (targetUrl == null) {
            result.error("DEEPLINK_PARSE_ERROR", "No URL provided for DeepLink parsing.", null)
            return
        }

        try {
            val uri = Uri.parse(targetUrl)
            val params = mutableMapOf<String, String>()
            uri.queryParameterNames.forEach { key ->
                params[key] = uri.getQueryParameter(key) ?: ""
            }
            val parsedData = mapOf(
                "originalUrl" to targetUrl,
                "scheme" to uri.scheme,
                "host" to uri.host,
                "path" to uri.path,
                "query" to uri.query,
                "params" to params
            )
            result.success(parsedData)
        } catch (e: Exception) {
            result.error("DEEPLINK_PARSE_ERROR", "Failed to parse deeplink: ${e.message}", null)
        }
    }

    private fun handleGetInstallationIds(result: io.flutter.plugin.common.MethodChannel.Result) {
        val prefs = context.getSharedPreferences("app_prefs", Context.MODE_PRIVATE)
        var installationId = prefs.getString("installation_id", null)

        if (installationId == null) {
            installationId = java.util.UUID.randomUUID().toString()
            prefs.edit().putString("installation_id", installationId).apply()
        }

        val androidId =
            Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID)

        result.success(
            mapOf(
                "installationId" to installationId,
                "androidId" to androidId
            )
        )
    }

    private fun handleGetToken(result: io.flutter.plugin.common.MethodChannel.Result) {
        result.success(mapOf("token" to "dummy-token"))
    }

    private fun handleRefreshToken(result: io.flutter.plugin.common.MethodChannel.Result) {
        result.success(mapOf("token" to "dummy-refreshed-token"))
    }

    private fun handleMakePayment(
        productId: String?,
        payType: String?,
        paymentDetails: Map<String, Any>?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        result.success(mapOf("orderId" to "dummy-order-id", "status" to "success"))
    }

    private fun handleDownloadStart(
        call: MethodCall,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        val url = call.argument<String>("url")
        if (url == null) {
            result.error("INVALID_ARGUMENT", "URL is required for download.", null)
            return
        }

        try {
            val downloadManager =
                context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val request = DownloadManager.Request(Uri.parse(url))

            val fileName =
                call.argument<String>("fileName") ?: url.substring(url.lastIndexOf('/') + 1)

            request.setTitle(fileName)
            request.setDescription("Downloading file...")
            request.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            request.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, fileName)
            request.allowScanningByMediaScanner()

            val downloadId = downloadManager.enqueue(request)

            downloadIdMap[downloadId] = url
            downloadProgressHandler.post(downloadProgressRunnable)
            result.success(mapOf("id" to downloadId.toString(), "status" to "downloading"))

        } catch (e: Exception) {
            result.error("DOWNLOAD_ERROR", "Failed to start download: ${e.message}", null)
        }
    }

    @TargetApi(Build.VERSION_CODES.FROYO)
    private fun handleM3u8Download(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        val url = call.argument<String>("url")
        val duration = call.argument<Int>("duration")
        if (id == null || url == null) {
            result.error("INVALID_ARGUMENT", "ID and URL are required for M3U8 download.", null)
            return
        }

        // 使用 ExoPlayer VideoCacheManager 实现原生缓存
        VideoCacheManager.startDownload(context, id, url, duration)
        result.success(mapOf("id" to id, "status" to "downloading"))
    }

    private fun handleApkDownload(
        call: MethodCall,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        val url = call.argument<String>("url")
        if (url == null) {
            result.error("INVALID_ARGUMENT", "URL is required for APK download.", null)
            return
        }

        try {
            val downloadManager =
                context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            val request = DownloadManager.Request(Uri.parse(url))

            val fileName = url.substring(url.lastIndexOf('/') + 1)

            request.setTitle(fileName)
            request.setDescription("Downloading APK...")
            request.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
            request.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, fileName)
            request.allowScanningByMediaScanner()

            val downloadId = downloadManager.enqueue(request)

            downloadIdMap[downloadId] = url
            downloadProgressHandler.post(downloadProgressRunnable)
            result.success(mapOf("id" to downloadId.toString(), "status" to "downloading"))

        } catch (e: Exception) {
            result.error("DOWNLOAD_ERROR", "Failed to start APK download: ${e.message}", null)
        }
    }

    fun checkDownloadProgress() {
        if (downloadIdMap.isEmpty()) {
            downloadProgressHandler.removeCallbacks(downloadProgressRunnable)
            return
        }

        val query = DownloadManager.Query()
        val activeDownloadIds = downloadIdMap.keys.toLongArray()
        if (activeDownloadIds.isEmpty()) {
            downloadProgressHandler.removeCallbacks(downloadProgressRunnable)
            return
        }
        query.setFilterById(*activeDownloadIds)

        var cursor: Cursor? = null
        try {
            val downloadManager =
                context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
            cursor = downloadManager.query(query)

            if (cursor == null || !cursor.moveToFirst()) {
                return
            }

            val idColumn = cursor.getColumnIndex(DownloadManager.COLUMN_ID)
            val statusColumn = cursor.getColumnIndex(DownloadManager.COLUMN_STATUS)
            val bytesDownloadedColumn =
                cursor.getColumnIndex(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
            val bytesTotalColumn =
                cursor.getColumnIndex(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
            val reasonColumn = cursor.getColumnIndex(DownloadManager.COLUMN_REASON)

            val downloadsToRemove = mutableListOf<Long>()

            do {
                val downloadId = cursor.getLong(idColumn)
                val status = cursor.getInt(statusColumn)
                val bytesDownloaded = cursor.getLong(bytesDownloadedColumn)
                val bytesTotal = cursor.getLong(bytesTotalColumn)
                val reason = cursor.getInt(reasonColumn)

                val currentTime = System.currentTimeMillis()
                val lastProgress = downloadSpeedTracker[downloadId]
                var calculatedSpeed = 0.0

                if (lastProgress != null) {
                    val timeDiffSeconds = (currentTime - lastProgress.first) / 1000.0
                    val bytesDiff = bytesDownloaded - lastProgress.second

                    if (timeDiffSeconds > 0 && bytesDiff > 0) {
                        calculatedSpeed = bytesDiff / timeDiffSeconds / 1024.0 // Convert to KB/s
                        lastKnownGoodSpeeds[downloadId] = calculatedSpeed
                    }
                    downloadSpeedTracker[downloadId] = Pair(currentTime, bytesDownloaded)
                } else {
                    downloadSpeedTracker[downloadId] = Pair(currentTime, bytesDownloaded)
                }

                val speedToReport =
                    if (calculatedSpeed > 0) calculatedSpeed else lastKnownGoodSpeeds[downloadId]
                        ?: 0.0

                val percentage =
                    if (bytesTotal > 0) ((bytesDownloaded * 100) / bytesTotal).toInt() else 0

                when (status) {
                    DownloadManager.STATUS_PENDING, DownloadManager.STATUS_RUNNING, DownloadManager.STATUS_PAUSED -> {
                        staticChannel?.invokeMethod(
                            "onDownloadUpdate", mapOf(
                                "id" to downloadId.toString(),
                                "status" to getStatusString(status),
                                "progress" to percentage,
                                "bytesDownloaded" to bytesDownloaded, // New
                                "bytesTotal" to bytesTotal,         // New
                                "path" to null,
                                "error" to null,
                                "speed" to speedToReport
                            )
                        )
                    }

                    DownloadManager.STATUS_SUCCESSFUL -> {
                        staticChannel?.invokeMethod(
                            "onDownloadUpdate", mapOf(
                                "id" to downloadId.toString(),
                                "status" to "completed",
                                "progress" to 100,
                                "path" to getDownloadFilePath(downloadId),
                                "error" to null,
                                "speed" to 0.0
                            )
                        )
                        downloadsToRemove.add(downloadId)
                    }

                    DownloadManager.STATUS_FAILED -> {
                        staticChannel?.invokeMethod(
                            "onDownloadUpdate", mapOf(
                                "id" to downloadId.toString(),
                                "status" to "failed",
                                "progress" to percentage,
                                "path" to null,
                                "error" to reason.toString(),
                                "speed" to 0.0
                            )
                        )
                        downloadsToRemove.add(downloadId)
                    }

                    else -> {
                        downloadsToRemove.add(downloadId)
                    }
                }
            } while (cursor.moveToNext())

            downloadsToRemove.forEach {
                downloadIdMap.remove(it)
                downloadSpeedTracker.remove(it)
                lastKnownGoodSpeeds.remove(it)
            }

        } catch (e: Exception) {
            // Ignore
        } finally {
            cursor?.close()
        }
    }

    private fun installApk(
        path: String?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        if (mActivity == null) {
            result.error("NO_ACTIVITY", "Plugin is not attached to an activity.", null)
            return
        }
        if (path == null) {
            result.error("INVALID_ARGUMENT", "Path to APK cannot be null.", null)
            return
        }

        val parsedUri = Uri.parse(path)
        val intentUri: Uri
        var apkFile: File? = null

        if (parsedUri.scheme == "content") {
            intentUri = parsedUri
        } else {
            val filePath = if (parsedUri.scheme == "file") parsedUri.path else path
            if (filePath == null) {
                result.error(
                    "INVALID_PATH",
                    "Could not determine file path from URI: $path",
                    null
                )
                return
            }
            apkFile = File(filePath)

            if (!apkFile.exists()) {
                result.error(
                    "FILE_NOT_FOUND",
                    "APK file not found at path: ${apkFile.absolutePath}",
                    null
                )
                return
            }
            intentUri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                apkFile
            )
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (!context.packageManager.canRequestPackageInstalls()) {
                val intent =
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).setData(Uri.parse("package:${context.packageName}"))
                mActivity?.startActivityForResult(intent, INSTALL_UNKNOWN_APPS_REQUEST_CODE)
                result.error(
                    "INSTALL_PERMISSION_REQUIRED",
                    "Permission to install unknown apps is required.",
                    null
                )
                return
            }
        }

        try {
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(intentUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("INSTALL_ERROR", "Failed to install APK: ${e.message}", null)
        }
    }

    private fun handleOpenApp(
        packageName: String?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        if (packageName == null) {
            result.error("INVALID_ARGUMENT", "Package name cannot be null.", null)
            return
        }
        val launchIntent = context.packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent != null) {
            try {
                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(launchIntent)
                result.success(true)
            } catch (e: Exception) {
                result.error("ACTIVITY_NOT_FOUND", "Could not launch app: ${e.message}", null)
            }
        } else {
            result.error(
                "APP_NOT_FOUND",
                "App with package name '$packageName' not found or has no launchable activity.",
                null
            )
        }
    }

    private fun isAppInstalled(
        packageName: String?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        if (packageName == null) {
            result.error("INVALID_ARGUMENT", "Package name cannot be null.", null)
            return
        }
        try {
            context.packageManager.getPackageInfo(packageName, PackageManager.GET_ACTIVITIES)
            result.success(true)
        } catch (e: PackageManager.NameNotFoundException) {
            result.success(false)
        }
    }

    private fun handleClearCache(
        type: String?,
        result: io.flutter.plugin.common.MethodChannel.Result
    ) {
        when (type) {
            "app", "images" -> {
                val appCacheSuccess = clearAppCache()
                val appDataSuccess = clearAppData()
                result.success(appCacheSuccess && appDataSuccess)
            }
            "webview" -> {
                clearWebViewData(result)
            }
            "storage" -> {
                val success = clearAppData()
                result.success(success)
            }
            "all" -> {
                val appCacheSuccess = clearAppCache()
                val appDataSuccess = clearAppData()

                clearWebViewData(object : MethodChannel.Result {
                    override fun success(res: Any?) {
                        val webViewSuccess = res as? Boolean ?: false
                        val finalSuccess = appCacheSuccess && appDataSuccess && webViewSuccess
                        result.success(finalSuccess)
                    }

                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        result.error(errorCode, errorMessage, errorDetails)
                    }

                    override fun notImplemented() {
                        result.notImplemented()
                    }
                })
            }
            else -> {
                val success = clearAppCache()
                result.success(success)
            }
        }
    }

    private fun clearAppCache(): Boolean {
        var success = true
        try {
            success = context.cacheDir.deleteRecursively() && context.codeCacheDir.deleteRecursively()

            if (Environment.getExternalStorageState() == Environment.MEDIA_MOUNTED) {
                context.externalCacheDir?.deleteRecursively()
            }

            val moviesDir = context.getExternalFilesDir(Environment.DIRECTORY_MOVIES)
            if (moviesDir != null && moviesDir.exists()) {
                moviesDir.listFiles()?.forEach { file ->
                    file.deleteRecursively()
                }
            }
        } catch (e: Exception) {
            success = false
        }
        return success
    }

    private fun clearAppData(): Boolean {
        var success = true
        try {
            val prefs = context.getSharedPreferences("app_prefs", Context.MODE_PRIVATE)
            prefs.edit().clear().apply()

            val appDataDir = File(context.applicationInfo.dataDir)
            if (appDataDir.exists()) {
                val children = appDataDir.list()
                children?.forEach { child ->
                    if (!child.contains("lib")) {
                        val childFile = File(appDataDir, child)
                        if (childFile.isDirectory) {
                            childFile.deleteRecursively()
                        } else {
                            childFile.delete()
                        }
                    }
                }
            }
        } catch (e: Exception) {
            success = false
        }
        return success
    }

    private fun getDownloadFilePath(downloadId: Long): String? {
        val downloadManager =
            context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
        val query = DownloadManager.Query().setFilterById(downloadId)
        var cursor: Cursor? = null
        try {
            cursor = downloadManager.query(query)
            if (cursor != null && cursor.moveToFirst()) {
                val localUriColumn = cursor.getColumnIndex(DownloadManager.COLUMN_LOCAL_URI)
                return cursor.getString(localUriColumn)
            }
        } catch (e: Exception) {
            // Ignore
        } finally {
            cursor?.close()
        }
        return null
    }

    private fun handleM3u8Pause(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        if (id == null) {
            result.error("INVALID_ARGUMENT", "ID is required for M3u8 pause.", null)
            return
        }
        VideoCacheManager.pauseDownload(context, id)
        result.success(mapOf("id" to id, "status" to "paused"))
    }

    private fun handleM3u8Resume(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        if (id == null) {
            result.error("INVALID_ARGUMENT", "ID is required for M3u8 resume.", null)
            return
        }
        VideoCacheManager.resumeDownload(context, id)
        result.success(mapOf("id" to id, "status" to "resumed"))
    }

    private fun handleM3u8Cancel(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        if (id == null) {
            result.error("INVALID_ARGUMENT", "ID is required for M3u8 cancel.", null)
            return
        }
        VideoCacheManager.cancelDownload(context, id)
        result.success(mapOf("id" to id, "status" to "canceled"))
    }

    private fun handleM3u8Status(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")
        if (id == null) {
            result.error("INVALID_ARGUMENT", "ID is required for M3u8 status.", null)
            return
        }
        val statusMap = VideoCacheManager.getDownloadStatus(context, id)
        result.success(statusMap)
    }

    private fun handleM3u8ToMp4(call: MethodCall, result: MethodChannel.Result) {
                var id = call.argument<String>("id")
                val url = call.argument<String>("url")
                val saveToDir = call.argument<String>("saveToDir")
                val headers = call.argument<Map<String, String>>("headers")
        
                if (url == null) {
                    result.error("INVALID_ARGUMENT", "URL is required for M3U8 download.", null)
                    return
                }
        
                if (id == null) {
                    id = "m3u8-to-mp4-${System.currentTimeMillis()}"
                }
        
                val outputFile = File(context.filesDir, "$id.mp4")
        
                val headerString = if (headers != null && headers.isNotEmpty()) {
                    headers.entries.joinToString(separator = "\r\n", prefix = "-headers '", postfix = "'") {
                        "${it.key}: ${it.value}"
                    }
                } else {
                    ""
                }
        
                        CoroutineScope(Dispatchers.IO).launch {
            val mediaInformationSession = FFprobeKit.getMediaInformation(url) // Renamed for clarity
            val duration = mediaInformationSession.getMediaInformation().getDuration()?.toDoubleOrNull()
            if (duration != null) {
                m3u8ToMp4TaskDurations[id] = duration
            }
                    // val command = "-i $url -c copy ${outputFile.absolutePath}" // Original command
            val command = "-v debug -i $url -c copy ${outputFile.absolutePath}"
            Log.d("FFmpegKit", "FFmpeg command: $command")
            Log.d("FFmpegKit", "Output file path used for FFmpeg: ${outputFile.absolutePath}")
        
            FFmpegKit.executeAsync(command, { session ->
                val returnCode = session.returnCode
                Log.d("FFmpegKit", "FFmpeg session completed. Return code: $returnCode. State: ${session.state}. Fail stack trace: ${session.failStackTrace}")
                Handler(Looper.getMainLooper()).post {
                    if (ReturnCode.isSuccess(returnCode)) {
                        // SUCCESS
                        MediaScannerConnection.scanFile(context, arrayOf(outputFile.toString()), null) { path, uri ->
                            Log.i("MediaScanner", "Scanned $path:")
                            Log.i("MediaScanner", "-> uri=$uri")
                        }
                        channel.invokeMethod("onM3u8DownloadProgress", mapOf(
                            "id" to id,
                            "status" to "completed",
                            "progress" to 100,
                            "path" to outputFile.absolutePath,
                            "speed" to "0.00 KB/s" // Add speed for completion
                        ))
                    } else {
                        // FAILURE
                        channel.invokeMethod("onM3u8DownloadProgress", mapOf(
                            "id" to id,
                            "status" to "failed",
                            "error" to session.failStackTrace,
                            "speed" to "0.00 KB/s" // Add speed for failure
                        ))
                    }
                }
            }, { log ->
                Log.d("FFmpegKit", "FFmpeg log: ${log.message}")
            }, { statistics ->
                // PROGRESS
                Handler(Looper.getMainLooper()).post {
                    Log.d("FFmpegKit", "FFmpeg Statistics: time=${statistics.time}, size=${statistics.size}, videoFrameNumber=${statistics.videoFrameNumber}")
                    val currentDuration = m3u8ToMp4TaskDurations[id]
                    val progress = if (currentDuration != null && currentDuration > 0) {
                        (statistics.time / 1000 * 100 / currentDuration).toInt().coerceIn(0, 100)
                    } else {
                        0
                    }

                    // SPEED CALCULATION
                    var speed = 0.0 // Default speed
                    val prevStats = previousStatistics[id]
                    if (prevStats != null) {
                        val timeDiff = statistics.time - prevStats.time
                        if (timeDiff > 0) {
                            val sizeDiff = statistics.size - prevStats.size
                            speed = (sizeDiff.toDouble() / (timeDiff / 1000.0)) / 1024.0 // KB/s
                        }
                    }
                    previousStatistics[id] = statistics // Update previous statistics for the next iteration

                    val formattedSpeed = if (speed >= 1024) {
                        "%.2f MB/s".format(speed / 1024.0)
                    } else {
                        "%.2f KB/s".format(speed)
                    }

                    Log.d("FFmpegKit", "Calculated Progress before invokeMethod: $progress (time=${statistics.time}, duration=$currentDuration, speed=$formattedSpeed)")
                    channel.invokeMethod("onM3u8DownloadProgress", mapOf(
                        "id" to id,
                        "status" to "downloading",
                        "progress" to progress,
                        "speed" to formattedSpeed
                    ))
                }
            })
                }
                result.success(mapOf("id" to id, "status" to "downloading"))
            }


    private fun getStatusString(status: Int): String {
        return when (status) {
            DownloadManager.STATUS_PENDING -> "pending"
            DownloadManager.STATUS_RUNNING -> "running"
            DownloadManager.STATUS_PAUSED -> "paused"
            DownloadManager.STATUS_SUCCESSFUL -> "completed"
            DownloadManager.STATUS_FAILED -> "failed"
            else -> "unknown"
        }
    }
}
