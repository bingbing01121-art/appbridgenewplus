package com.example.appbridgenewplus
import android.app.DownloadManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class AppDownloadReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null || intent == null) return

        val action = intent.action
        if (DownloadManager.ACTION_DOWNLOAD_COMPLETE == action) {
            val downloadId = intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -1L)
            if (downloadId != -1L) {
                val query = DownloadManager.Query()
                query.setFilterById(downloadId)
                val downloadManager = context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                val cursor = downloadManager.query(query)

                if (cursor.moveToFirst()) {
                    val statusIndex = cursor.getColumnIndex(DownloadManager.COLUMN_STATUS)
                    val status = cursor.getInt(statusIndex)

                    val dartId = AppbridgenewplusPlugin.downloadIdMap[downloadId]
                    if (dartId != null) {
                        val message: Map<String, Any?> // Explicitly define type to allow nulls
                        when (status) {
                            DownloadManager.STATUS_SUCCESSFUL -> {
                                val localUriIndex = cursor.getColumnIndex(DownloadManager.COLUMN_LOCAL_URI)
                                val localUri = cursor.getString(localUriIndex)
                                val localPath = localUri?.removePrefix("file://")

                                Log.d("AppDownloadReceiver", "Download successful for $dartId at $localPath")
                                message = mapOf(
                                    "id" to dartId,
                                    "status" to "completed",
                                    "progress" to 100,
                                    "path" to localPath
                                )
                            }
                            DownloadManager.STATUS_FAILED -> {
                                val reasonIndex = cursor.getColumnIndex(DownloadManager.COLUMN_REASON)
                                val reason = cursor.getInt(reasonIndex)
                                Log.e("AppDownloadReceiver", "Download failed for $dartId, reason: $reason")
                                message = mapOf(
                                    "id" to dartId,
                                    "status" to "failed",
                                    "progress" to -1,
                                    "error" to "Download failed with reason: $reason"
                                )
                            }
                            DownloadManager.STATUS_PAUSED -> {
                                Log.d("AppDownloadReceiver", "Download paused for $dartId")
                                message = mapOf(
                                    "id" to dartId,
                                    "status" to "paused",
                                    "progress" to 0 // Progress will be updated by polling
                                )
                            }
                            else -> {
                                Log.d("AppDownloadReceiver", "Download status changed for $dartId: $status")
                                message = mapOf(
                                    "id" to dartId,
                                    "status" to "unknown",
                                    "progress" to 0
                                )
                            }
                        }
                        // Send completion/failure status back to Dart
                        AppbridgenewplusPlugin.staticChannel?.invokeMethod("onDownloadUpdate", message)

                        // Remove from active polling list when download is complete or failed
                        if (status == DownloadManager.STATUS_SUCCESSFUL || status == DownloadManager.STATUS_FAILED) {
                            AppbridgenewplusPlugin.activePollingDownloads.remove(downloadId)
                            Log.d("AppDownloadReceiver", "Download $dartId finished, removed from polling list.")
                        }
                    }
                }
                cursor.close()
            }
        }
    }
}
