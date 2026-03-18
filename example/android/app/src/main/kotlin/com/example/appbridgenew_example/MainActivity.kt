package com.example.appbridgenewplus_example

import android.content.Intent
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.net.Uri // Import Uri
import android.content.res.Configuration // New import for Configuration
import com.example.appbridgenewplus.AppbridgenewplusPlugin // New import for AppbridgenewplusPlugin

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.example.appbridgenewplus_example/shortcut_channel"
    private lateinit var channel: MethodChannel

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Log.d("MainActivity", "onCreate called. savedInstanceState: $savedInstanceState")
        val currentIntent = intent

        // Extract shortcut_url from Intent.data URI
        var shortcutUrlFromUri: String? = null
        currentIntent.data?.let { uri ->
            if (uri.scheme == "appbridgenew" && uri.host == "shortcut") {
                shortcutUrlFromUri = uri.getQueryParameter("shortcut_url")
            }
        }

        // Send shortcutUrl to Flutter via MethodChannel if it exists
        shortcutUrlFromUri?.let { url ->
            channel.invokeMethod("receiveShortcutUrl", url)
        }
    }

    override fun onStart() {
        super.onStart()
        Log.d("MainActivity", "onStart called.")
    }

    override fun onResume() {
        super.onResume()
        Log.d("MainActivity", "onResume called.")
    }

    override fun onPause() {
        super.onPause()
        Log.d("MainActivity", "onPause called.")
    }

    override fun onStop() {
        super.onStop()
        Log.d("MainActivity", "onStop called.")
    }

    override fun onDestroy() {
        super.onDestroy()
        Log.d("MainActivity", "onDestroy called.")
    }

    // Override onConfigurationChanged to pass to the plugin
                override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
                    super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
                    Log.d("MainActivity", "onPictureInPictureModeChanged. isInPictureInPictureMode: $isInPictureInPictureMode")
                    if (AppbridgenewplusPlugin.staticChannel == null) {
                        Log.e("MainActivity", "AppbridgenewplusPlugin.staticChannel is null. Cannot send PiP event to Flutter.")
                    } else {
                        AppbridgenewplusPlugin.staticChannel?.invokeMethod(
                            "onPiPModeChanged", // A new, more general method name for PiP events
                            mapOf("isInPictureInPictureMode" to isInPictureInPictureMode)
                        )
                    }
                }    }
    