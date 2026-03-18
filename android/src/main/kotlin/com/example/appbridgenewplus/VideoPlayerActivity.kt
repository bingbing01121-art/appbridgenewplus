package com.example.appbridgenewplus
import android.animation.Animator
import android.animation.ObjectAnimator
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Menu
import android.view.MenuItem
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import android.util.Log
import android.app.PictureInPictureParams
import android.util.Rational
import android.content.res.Configuration
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.Toolbar
import androidx.core.content.ContextCompat
import androidx.media3.ui.PlayerView
import java.util.Random

class VideoPlayerActivity : AppCompatActivity(), PlayerView.FullscreenButtonClickListener {

    private lateinit var playerView: PlayerView
    private lateinit var danmakuContainer: FrameLayout
    private var isFullscreen = false
    private var isCurrentlyInPiP = false // 新增：追踪 PiP 状态
    private val danmakuHandler = Handler(Looper.getMainLooper())
    var videoId: String? = null
    private val random = Random()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_video_player)

        videoId = intent.getStringExtra("videoId")
        val videoTitle = intent.getStringExtra("title")

        val toolbar: Toolbar = findViewById(R.id.video_toolbar)
        setSupportActionBar(toolbar)
        supportActionBar?.setDisplayHomeAsUpEnabled(true)
        supportActionBar?.setDisplayShowTitleEnabled(false)
        val customTitleTextView: TextView = findViewById(R.id.toolbar_title)
        customTitleTextView.text = videoTitle ?: "视频播放器"

        playerView = findViewById(R.id.player_view)
        playerView.setFullscreenButtonClickListener(this)
        danmakuContainer = findViewById(R.id.danmaku_container)

        invalidateOptionsMenu() 

        if (videoId == null) {
            finish()
            return
        }

        val player = AppbridgenewplusPlugin.getVideoPlayer(videoId!!)
        if (player == null) {
            finish()
            return
        }
        
        playerView.player = player
        AppbridgenewplusPlugin.activeVideoPlayerActivity = this
    }

    override fun onFullscreenButtonClick(isFullScreen: Boolean) {
        this.isFullscreen = isFullScreen
        setSystemUiVisibility()
    }

    private fun setSystemUiVisibility() {
        if (isCurrentlyInPiP) {
            // 画中画模式下强制隐藏一切 UI 装饰
            supportActionBar?.hide()
            window.addFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN)
            return
        }

        if (isFullscreen) {
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                or View.SYSTEM_UI_FLAG_FULLSCREEN
                or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
            )
            supportActionBar?.hide()
            window.addFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN)
        } else {
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_VISIBLE
            supportActionBar?.show()
            window.clearFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN)
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        this.isCurrentlyInPiP = isInPictureInPictureMode
        
        // 发送事件给 Flutter
        AppbridgenewplusPlugin.staticChannel?.invokeMethod(
            "onPiPModeChanged",
            mapOf("isInPictureInPictureMode" to isInPictureInPictureMode)
        )

        if (isInPictureInPictureMode) {
            supportActionBar?.hide() // 强制隐藏标题栏
            playerView.useController = false // 隐藏播放控制条
        } else {
            setSystemUiVisibility() // 恢复正常显示逻辑
            playerView.useController = true
        }
    }

    override fun onResume() {
        super.onResume()
        if (!isCurrentlyInPiP) {
            setSystemUiVisibility()
        }
    }

    override fun onPause() {
        super.onPause()
        // 如果不是正在退出，且支持 PiP，则尝试进入
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !isFinishing && playerView.player != null) {
            val aspectRatio = Rational(16, 9)
            val pipParams = PictureInPictureParams.Builder()
                .setAspectRatio(aspectRatio)
                .build()
            enterPictureInPictureMode(pipParams)
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        if (videoId != null) {
            AppbridgenewplusPlugin.releaseVideoPlayer(videoId!!)
        }
        if (AppbridgenewplusPlugin.activeVideoPlayerActivity == this) {
            AppbridgenewplusPlugin.activeVideoPlayerActivity = null
        }
    }
}
