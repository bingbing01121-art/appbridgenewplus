package com.example.appbridgenewplus
import android.annotation.TargetApi
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.view.LayoutInflater
import android.view.Menu
import android.view.MenuItem
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsetsController // Added
import android.widget.ImageButton
import android.widget.RelativeLayout
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.Toolbar
import androidx.core.content.ContextCompat
import androidx.fragment.app.Fragment
import androidx.viewpager2.adapter.FragmentStateAdapter
import androidx.viewpager2.widget.ViewPager2
import com.example.appbridgenewplus.AppbridgenewplusPlugin
import com.example.appbridgenewplus.R
import io.flutter.Log
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.InputStreamReader
import java.util.Locale
import android.graphics.drawable.ColorDrawable // Added for ActionBar background

class NovelReaderActivity : AppCompatActivity() {

    private var novelId: String? = null
    private var novelUrl: String? = null
    private var novelTitle: String? = null

    // Channel for communicating back to Flutter
    private var channel: MethodChannel? = null

    // UI elements
    private lateinit var viewPager: ViewPager2
    private lateinit var bottomNavBar: RelativeLayout
    private lateinit var prevPageButton: ImageButton
    private lateinit var nextPageButton: ImageButton
    private lateinit var favoriteButton: ImageButton
    private lateinit var themeToggleButton: ImageButton
    private lateinit var addBookmarkButton: ImageButton
    private lateinit var ttsToggleImageButton: ImageButton
    private lateinit var fontResizeButton: ImageButton // Added
    private lateinit var removeBookmarkButton: ImageButton // Added
    private lateinit var pageIndicatorTextView: TextView
    private lateinit var toolbarTitle: TextView


    // Simulated states
    private var isFavorite = false
    private var currentPage = 1
    private var totalPages = 1
    private var currentChapter = 1
    private var currentFontSize = 16
    private var currentTheme = "light" // "light" or "dark"
    private var isTtsOn = false
    private var tts: TextToSpeech? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_novel_reader)

        channel = AppbridgenewplusPlugin.staticChannel

        // Get data from intent
        novelId = intent.getStringExtra("NOVEL_ID")
        novelUrl = intent.getStringExtra("NOVEL_URL")
        novelTitle = intent.getStringExtra("NOVEL_TITLE")

        // Initialize UI elements
        val toolbar: Toolbar = findViewById(R.id.toolbar)
        setSupportActionBar(toolbar)
        supportActionBar?.setDisplayShowTitleEnabled(false) // Disable default title

        toolbarTitle = toolbar.findViewById(R.id.toolbar_title)
        toolbarTitle.text = novelTitle ?: "小说阅读器"

        supportActionBar?.setDisplayHomeAsUpEnabled(true) // Enable back button
        supportActionBar?.setHomeAsUpIndicator(R.drawable.ic_arrow_left) // Set custom back icon

        viewPager = findViewById(R.id.novel_view_pager)
        bottomNavBar = findViewById(R.id.bottom_nav_bar)
        prevPageButton = findViewById(R.id.button_prev_page)
        nextPageButton = findViewById(R.id.button_next_page)
        favoriteButton = findViewById(R.id.button_favorite)
        themeToggleButton = findViewById(R.id.button_theme_toggle)
        addBookmarkButton = findViewById(R.id.button_add_bookmark)
        ttsToggleImageButton = findViewById(R.id.button_tts_toggle_icon)
        fontResizeButton = findViewById(R.id.button_font_size) // Added
        removeBookmarkButton = findViewById(R.id.button_remove_bookmark) // Added
        pageIndicatorTextView = findViewById(R.id.page_indicator)

        // Load novel content from assets
        val pages = loadNovelContent(novelUrl)
        if (pages.isNotEmpty()) {
            totalPages = pages.size
            val adapter = NovelPagerAdapter(this, pages, currentFontSize, currentTheme)
            viewPager.adapter = adapter
            viewPager.registerOnPageChangeCallback(object : ViewPager2.OnPageChangeCallback() {
                override fun onPageSelected(position: Int) {
                    super.onPageSelected(position)
                    currentPage = position + 1
                    updatePageIndicator()
                    sendEventToFlutter("onBookPageChange", mapOf("id" to novelId, "chapter" to currentChapter, "page" to currentPage))
                    sendEventToFlutter("onBookProgressUpdate", mapOf("id" to novelId, "progress" to ((currentPage * 100) / totalPages)))

                    if (isTtsOn && tts != null && tts!!.isLanguageAvailable(Locale.CHINESE) == TextToSpeech.LANG_AVAILABLE) {
                        tts?.stop()
                        val newPageText = adapter.pages[position]
                        if (newPageText.isNotEmpty()) {
                            tts?.speak(newPageText, TextToSpeech.QUEUE_FLUSH, null, null)
                        }
                    }
                }
            })
            updatePageIndicator() // Initial update
        } else {
            Toast.makeText(this, "小说内容加载失败或为空", Toast.LENGTH_LONG).show()
            sendEventToFlutter("onBookError", mapOf("id" to novelId, "code" to "1", "message" to "内容加载失败或为空"))
        }

        initializeTts()
        setupClickListeners()
        applyTheme() // Apply initial theme to bottom bar

        sendEventToFlutter("onBookReady", mapOf("id" to novelId, "status" to "success"))
    }

    private fun initializeTts() {
        tts = TextToSpeech(this) { status ->
            if (status == TextToSpeech.SUCCESS) {
                var langSet = false
                // Try setting Chinese (Simplified) first
                if (tts?.isLanguageAvailable(Locale.CHINA) == TextToSpeech.LANG_AVAILABLE) {
                    val result = tts?.setLanguage(Locale.CHINA)
                    if (result != TextToSpeech.LANG_MISSING_DATA && result != TextToSpeech.LANG_NOT_SUPPORTED) {
                        Log.d("NovelReaderActivity", "TTS: Initialization successful, language set to Locale.CHINA.")
                        langSet = true
                    }
                }

                // If not set, try setting Chinese (Generic)
                if (!langSet && tts?.isLanguageAvailable(Locale.CHINESE) == TextToSpeech.LANG_AVAILABLE) {
                    val result = tts?.setLanguage(Locale.CHINESE)
                    if (result != TextToSpeech.LANG_MISSING_DATA && result != TextToSpeech.LANG_NOT_SUPPORTED) {
                        Log.d("NovelReaderActivity", "TTS: Initialization successful, language set to Locale.CHINESE.")
                        langSet = true
                    }
                }

                if (!langSet) {
                    Log.e("NovelReaderActivity", "TTS: Neither Locale.CHINA nor Locale.CHINESE supported or data missing.")
                    Toast.makeText(this, "TTS: 朗读语言（中文）不支持，请检查系统语音设置。", Toast.LENGTH_LONG).show()
                    ttsToggleImageButton.isEnabled = false // Disable TTS button if not supported
                } else {
                    ttsToggleImageButton.isEnabled = true
                }
            } else {
                Log.e("NovelReaderActivity", "TTS: Initialization failed! Status: $status")
                Toast.makeText(this, "TTS: 初始化失败 (错误码: $status)，请检查系统 TTS 设置。", Toast.LENGTH_LONG).show()
                ttsToggleImageButton.isEnabled = false
            }
        }
    }

    override fun onCreateOptionsMenu(menu: Menu?): Boolean {
        // No items in ActionBar menu, all controls moved to bottom bar
        return true
    }

    override fun onOptionsItemSelected(item: MenuItem): Boolean {
        if (item.itemId == android.R.id.home) {
            AppbridgenewplusPlugin.staticChannel?.invokeMethod("novelReaderDismissed", null)
            finish()
            return true
        }
        return super.onOptionsItemSelected(item)
    }

    private fun updatePageIndicator() {
        pageIndicatorTextView.text = "$currentPage / $totalPages"
    }

    private fun applyTheme() {
        val appBarColor: Int
        val textColor: Int
        val iconTint: Int
        val bottomBarBackgroundColor: Int

        if (currentTheme == "dark") {
            appBarColor = ContextCompat.getColor(this, R.color.dark_app_bar_background) // Assuming R.color.dark_app_bar_background is defined
            textColor = ContextCompat.getColor(this, android.R.color.white)
            iconTint = ContextCompat.getColor(this, android.R.color.white)
            bottomBarBackgroundColor = ContextCompat.getColor(this, R.color.dark_bottom_bar_background) // Assuming R.color.dark_bottom_bar_background is defined
        } else {
            appBarColor = ContextCompat.getColor(this, R.color.light_app_bar_background) // Assuming R.color.light_app_bar_background is defined
            textColor = ContextCompat.getColor(this, android.R.color.white)
            iconTint = ContextCompat.getColor(this, android.R.color.white) // Icons are white for contrast on colored bar
            bottomBarBackgroundColor = ContextCompat.getColor(this, R.color.light_bottom_bar_background) // Assuming R.color.light_bottom_bar_background is defined
        }

        // Apply theme to toolbar
        supportActionBar?.setBackgroundDrawable(ColorDrawable(appBarColor))
        toolbarTitle.setTextColor(textColor)
        supportActionBar?.setHomeAsUpIndicator(createTintedDrawable(R.drawable.ic_arrow_left, iconTint))

        // Explicitly set status bar color and icons
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            window.statusBarColor = appBarColor
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            // Use WindowInsetsController for Android 11 (API 30) and above
            window.insetsController?.setSystemBarsAppearance(
                if (currentTheme == "dark") 0 else WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS,
                WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            // For Android 6 (API 23) to Android 10 (API 29)
            @Suppress("DEPRECATION")
            if (currentTheme == "light") {
                window.decorView.systemUiVisibility = window.decorView.systemUiVisibility or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
            } else {
                window.decorView.systemUiVisibility = window.decorView.systemUiVisibility and View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR.inv()
            }
        }

        // Apply theme to bottom navigation bar
        bottomNavBar.setBackgroundColor(bottomBarBackgroundColor)
        pageIndicatorTextView.setTextColor(iconTint) // Page indicator also white for contrast

        // Apply theme to ImageButtons
        favoriteButton.setColorFilter(iconTint, PorterDuff.Mode.SRC_IN)
        themeToggleButton.setColorFilter(iconTint, PorterDuff.Mode.SRC_IN)
        addBookmarkButton.setColorFilter(iconTint, PorterDuff.Mode.SRC_IN)
        ttsToggleImageButton.setColorFilter(iconTint, PorterDuff.Mode.SRC_IN)
        prevPageButton.setColorFilter(iconTint, PorterDuff.Mode.SRC_IN)
        nextPageButton.setColorFilter(iconTint, PorterDuff.Mode.SRC_IN)

        // Update favorite icon based on state
        updateFavoriteIcon()
        updateThemeToggleIcon()
        updateTtsToggleIcon()

        // --- START: New logic to update fragments without recreating them ---
        // 1. Update the adapter's internal state for future fragments that will be created on scroll
        (viewPager.adapter as? NovelPagerAdapter)?.updateStyle(currentFontSize, currentTheme)

        // 2. Update all currently existing (resumed or paused) fragments managed by the FragmentManager
        supportFragmentManager.fragments.forEach { fragment ->
            if (fragment is NovelPageFragment) {
                // Directly call the update method on the fragment instance
                fragment.updateStyle(currentFontSize, currentTheme)
            }
        }
        // --- END: New logic ---
    }

    private fun createTintedDrawable(drawableResId: Int, color: Int): Drawable? {
        val drawable = ContextCompat.getDrawable(this, drawableResId)
        drawable?.colorFilter = PorterDuffColorFilter(color, PorterDuff.Mode.SRC_IN)
        return drawable
    }

    private fun updateFavoriteIcon() {
        favoriteButton.setImageResource(if (isFavorite) R.drawable.ic_favorite_filled else R.drawable.ic_favorite_border)
        favoriteButton.setColorFilter(ContextCompat.getColor(this, android.R.color.white), PorterDuff.Mode.SRC_IN) // Ensure icon tint is white
    }

    private fun updateThemeToggleIcon() {
        themeToggleButton.setImageResource(if (currentTheme == "light") R.drawable.ic_light_mode else R.drawable.ic_dark_mode)
        themeToggleButton.setColorFilter(ContextCompat.getColor(this, android.R.color.white), PorterDuff.Mode.SRC_IN) // Ensure icon tint is white
    }

    private fun updateTtsToggleIcon() {
        ttsToggleImageButton.setImageResource(if (isTtsOn) R.drawable.ic_volume_up else R.drawable.ic_volume_off)
        ttsToggleImageButton.setColorFilter(ContextCompat.getColor(this, android.R.color.white), PorterDuff.Mode.SRC_IN) // Ensure icon tint is white
    }

    @TargetApi(Build.VERSION_CODES.DONUT)
    private fun setupClickListeners() {
        prevPageButton.setOnClickListener {
            if (viewPager.currentItem > 0) {
                viewPager.currentItem = viewPager.currentItem - 1
            } else {
                Toast.makeText(this, "已是第一页", Toast.LENGTH_SHORT).show()
            }
        }

        nextPageButton.setOnClickListener {
            if (viewPager.currentItem < (viewPager.adapter?.itemCount ?: 0) - 1) {
                viewPager.currentItem = viewPager.currentItem + 1
            } else {
                Toast.makeText(this, "已是最后一页", Toast.LENGTH_SHORT).show()
            }
        }

        favoriteButton.setOnClickListener {
            isFavorite = !isFavorite
            updateFavoriteIcon()
            val eventName = if (isFavorite) "onBookFavAdd" else "onBookFavRemove"
            Toast.makeText(this, if (isFavorite) "已收藏" else "已取消收藏", Toast.LENGTH_SHORT).show()
            sendEventToFlutter(eventName, mapOf("id" to novelId, "isFavorite" to isFavorite))
        }

        themeToggleButton.setOnClickListener {
            currentTheme = if (currentTheme == "light") "dark" else "light"
            applyTheme() // Re-apply theme to update UI
            Toast.makeText(this, "主题已更改为 $currentTheme", Toast.LENGTH_SHORT).show()
            sendEventToFlutter("onBookThemeChange", mapOf("id" to novelId, "theme" to currentTheme))
        }

        addBookmarkButton.setOnClickListener {
            val bookmarkId = "bookmark_${System.currentTimeMillis()}"
            Toast.makeText(this, "书签已添加至页面 $currentPage", Toast.LENGTH_SHORT).show()
            sendEventToFlutter("onBookBookmarkAdd", mapOf("id" to novelId, "bookmarkId" to bookmarkId, "page" to currentPage))
        }

        ttsToggleImageButton.setOnClickListener {
            isTtsOn = !isTtsOn
            updateTtsToggleIcon()
            val eventName = if (isTtsOn) "onBookTtsStart" else "onBookTtsStop"
            val adapter = viewPager.adapter as? NovelPagerAdapter

            if (isTtsOn) {
                if (tts?.isSpeaking == true) tts?.stop()
                val currentText = adapter?.pages?.get(viewPager.currentItem)
                if (currentText != null && currentText.isNotEmpty() && tts != null && tts!!.isLanguageAvailable(Locale.CHINESE) == TextToSpeech.LANG_AVAILABLE) {
                    val speakResult = tts?.speak(currentText, TextToSpeech.QUEUE_FLUSH, null, null)
                    if (speakResult == TextToSpeech.SUCCESS) {
                        Toast.makeText(this, "朗读已开始", Toast.LENGTH_SHORT).show()
                    } else {
                        Toast.makeText(this, "朗读失败：TTS引擎出错", Toast.LENGTH_LONG).show()
                        isTtsOn = false // Reset state if TTS failed
                        updateTtsToggleIcon()
                    }
                } else {
                    val errorMessage = StringBuilder("朗读失败：")
                    if (currentText == null || currentText.isEmpty()) errorMessage.append("无法获取内容；")
                    if (tts == null) errorMessage.append("TTS引擎未初始化；")
                    else if (tts!!.isLanguageAvailable(Locale.CHINESE) != TextToSpeech.LANG_AVAILABLE) errorMessage.append("语言（中文）不支持；")
                    Toast.makeText(this, errorMessage.toString(), Toast.LENGTH_LONG).show()
                    isTtsOn = false // Reset state if TTS failed
                    updateTtsToggleIcon()
                }
            } else {
                tts?.stop()
                Toast.makeText(this, "朗读已停止", Toast.LENGTH_SHORT).show()
            }
            sendEventToFlutter(eventName, mapOf("id" to novelId, "isTtsOn" to isTtsOn))
        }
        
        // New: Font size adjustment button
        fontResizeButton.setOnClickListener {
            currentFontSize = when (currentFontSize) {
                16 -> 18
                18 -> 20
                20 -> 22
                else -> 16
            }
            applyTheme() // Re-apply theme to update UI (which includes recreating adapter with new font size)
            Toast.makeText(this, "字体大小已更改为 $currentFontSize sp", Toast.LENGTH_SHORT).show()
            sendEventToFlutter("onBookFontChange", mapOf("id" to novelId, "fontSize" to currentFontSize))
        }

        // New: Remove bookmark button
        removeBookmarkButton.setOnClickListener {
            // In a real app, you'd manage actual bookmarks. For this demo, we'll just send the event.
            // Assuming a bookmark is uniquely identified by novelId and page
            val bookmarkId = "bookmark_${novelId}_$currentPage" // Example ID for the current page's bookmark
            Toast.makeText(this, "尝试移除页面 $currentPage 的书签", Toast.LENGTH_SHORT).show()
            sendEventToFlutter("onBookBookmarkRemove", mapOf("id" to novelId, "bookmarkId" to bookmarkId, "page" to currentPage))
        }

        // Add a mock button for error simulation (could be a hidden debug button)
        findViewById<View>(R.id.novel_info_textview).setOnClickListener { // Reusing info_textview for error simulation for now
            Toast.makeText(this, "正在模拟资源错误", Toast.LENGTH_SHORT).show()
            sendEventToFlutter("onBookError", mapOf("id" to novelId, "code" to "404", "message" to "章节内容未找到"))
        }
    }

    private fun loadNovelContent(novelUrl: String?): List<String> {
        // ... (existing implementation remains the same)
        if (novelUrl == null || !novelUrl.startsWith("file:///android_asset/")) {
            val assetFileName = "sample_novel.txt"
            return readAssetFile(assetFileName)
        }
        val assetFileName = novelUrl.replace("file:///android_asset/", "")
        return readAssetFile(assetFileName)
    }

    private fun readAssetFile(fileName: String): List<String> {
        try {
            val inputStream = assets.open(fileName)
            val reader = BufferedReader(InputStreamReader(inputStream))
            val stringBuilder = StringBuilder()
            var line: String?
            while (reader.readLine().also { line = it } != null) {
                stringBuilder.append(line).append("\n")
            }
            reader.close()
            return paginateText(stringBuilder.toString(), 2000)
        } catch (e: Exception) {
            Log.e("NovelReaderActivity", "Error reading asset file $fileName: ${e.message}", e)
            return listOf("无法加载小说内容: ${e.message}")
        }
    }

    private fun paginateText(text: String, charsPerPage: Int): List<String> {
        val pages = mutableListOf<String>()
        var currentIndex = 0
        while (currentIndex < text.length) {
            var endIndex = (currentIndex + charsPerPage).coerceAtMost(text.length)
            if (endIndex < text.length) {
                val nextNewline = text.indexOf('\n', endIndex)
                if (nextNewline != -1 && nextNewline < text.length) {
                    endIndex = nextNewline + 1
                }
            }
            pages.add(text.substring(currentIndex, endIndex).trim())
            currentIndex = endIndex
        }
        return pages
    }

    private fun sendEventToFlutter(flutterMethodName: String, arguments: Map<String, Any?>) {
        Log.d("NovelReaderActivity", "Sending event to Flutter -> Flutter Method: $flutterMethodName, Payload: $arguments")
        runOnUiThread {
            AppbridgenewplusPlugin.staticChannel?.invokeMethod(
                flutterMethodName,
                arguments
            )
        }
    }

    override fun onBackPressed() {
        super.onBackPressed()
        AppbridgenewplusPlugin.staticChannel?.invokeMethod("novelReaderDismissed", null)
    }

    override fun onDestroy() {
        super.onDestroy()
        tts?.stop()
        tts?.shutdown()
    }
}

class NovelPageFragment : Fragment() {
    private lateinit var textView: TextView
    private lateinit var fragmentView: View

    companion object {
        private const val ARG_PAGE_CONTENT = "page_content"
        private const val ARG_FONT_SIZE = "font_size"
        private const val ARG_THEME = "theme"

        fun newInstance(pageContent: String, fontSize: Int, theme: String): NovelPageFragment {
            val fragment = NovelPageFragment()
            val args = Bundle()
            args.putString(ARG_PAGE_CONTENT, pageContent)
            args.putInt(ARG_FONT_SIZE, fontSize)
            args.putString(ARG_THEME, theme)
            fragment.arguments = args
            return fragment
        }
    }

    override fun onCreateView(
        inflater: LayoutInflater, container: ViewGroup?,
        savedInstanceState: Bundle?
    ): View? {
        fragmentView = inflater.inflate(R.layout.fragment_novel_page, container, false)
        textView = fragmentView.findViewById(R.id.page_content_textview)
        
        textView.text = arguments?.getString(ARG_PAGE_CONTENT)
        val fontSize = arguments?.getInt(ARG_FONT_SIZE) ?: 16
        val theme = arguments?.getString(ARG_THEME) ?: "light"
        
        updateStyle(fontSize, theme)

        return fragmentView
    }

    fun updateStyle(fontSize: Int, theme: String) {
        if (!::textView.isInitialized) return // Guard against calls before onCreateView

        textView.textSize = fontSize.toFloat()
        if (theme == "dark") {
            textView.setTextColor(ContextCompat.getColor(requireContext(), android.R.color.white))
            fragmentView.setBackgroundColor(ContextCompat.getColor(requireContext(), android.R.color.black))
        } else {
            textView.setTextColor(ContextCompat.getColor(requireContext(), android.R.color.black))
            fragmentView.setBackgroundColor(ContextCompat.getColor(requireContext(), android.R.color.white))
        }
    }
}

class NovelPagerAdapter(
    fragmentActivity: AppCompatActivity, 
    internal val pages: List<String>, 
    private var fontSize: Int, // Changed to var
    private var theme: String      // Changed to var
) : FragmentStateAdapter(fragmentActivity) {
    
    override fun getItemCount(): Int = pages.size

    override fun createFragment(position: Int): Fragment {
        return NovelPageFragment.newInstance(pages[position], fontSize, theme)
    }

    // New method to update style properties
    fun updateStyle(newFontSize: Int, newTheme: String) {
        fontSize = newFontSize
        theme = newTheme
    }

    // Override getItemId to ensure fragments are re-created when notifyDataSetChanged is called if necessary.
    // However, with the new approach of updating fragments directly, this might not be strictly needed,
    // but it's good practice for adapter state changes. We return a unique ID based on content hash.
    override fun getItemId(position: Int): Long {
        return pages[position].hashCode().toLong()
    }

    override fun containsItem(itemId: Long): Boolean {
        // Check if any page content's hash code matches the itemId
        return pages.any { it.hashCode().toLong() == itemId }
    }
}
