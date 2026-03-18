package com.example.appbridgenewplus
import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.util.Log

/**
 * 快捷方式中转
 */
class ShortcutDispatcherActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val incomingUri = intent.data // Get the data URI from the incoming shortcut intent
        var shortcutUrlFromUri: String? = null

        incomingUri?.let { uri ->
            // Extract shortcut_url from the URI's query parameters
            if (uri.scheme == "appbridgenew" && uri.host == "shortcut") {
                shortcutUrlFromUri = uri.getQueryParameter("shortcut_url")
            }
        }

        val mainIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            // Put the extracted shortcutUrlFromUri as an extra for MainActivity (optional, but good for consistency)
            shortcutUrlFromUri?.let { putExtra("shortcut_url", it) }
            // Explicitly set the data URI for the main Intent to the incomingUri
            incomingUri?.let { data = it }
            // Set flags to bring an existing task to the foreground or create a new one
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
        }

        // Start the main activity
        startActivity(mainIntent)

        // Finish this dispatcher activity so it's not in the back stack
        finish()
    }
}