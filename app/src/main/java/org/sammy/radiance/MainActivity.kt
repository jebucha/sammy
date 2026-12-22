package org.sammy.radiance

import android.app.Activity
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.net.ConnectivityManager
import android.net.Network
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.TextView

/** Default radiance URL for fresh installs (design decision 1). */
const val DEFAULT_URL = "http://192.168.1.79:8000/"

/** SharedPreferences store for the owner-configurable URL (design decision 1). */
internal const val PREFS_NAME = "radiance_prefs"
internal const val KEY_URL = "radiance_url"

/**
 * First-run hint flag (improve-settings-gesture design decision 1): the hint shows
 * when this key is absent and never again once it is set.
 */
internal const val KEY_HINT_SHOWN = "settings_hint_shown"

/** Hold duration for the settings entry gesture (design decision 4). */
private const val HOLD_TIMEOUT_MS = 3_000L

/** First-run hint auto-dismiss delay (improve-settings-gesture design decision 1). */
private const val HINT_TIMEOUT_MS = 8_000L

/** Log tag; the markers double as acceptance evidence (design decision 6). */
private const val TAG = "RadianceDisplay"

/**
 * Single-activity dedicated display: fullscreen immersive WebView, keep-screen-on,
 * consumed back, self-healing load (design decisions 4, 6, 7).
 */
class MainActivity : Activity() {

    private lateinit var webView: WebView
    private lateinit var connectivityManager: ConnectivityManager
    private val handler = Handler(Looper.getMainLooper())

    private var retryAttempts = 0
    private var pendingRetry: Runnable? = null
    private var lastLoadFailed = false
    private var pageLoadedEver = false
    private var networkAvailable = true
    private lateinit var prefs: SharedPreferences

    /** The URL last passed through [loadRadiance] (design decision 2). */
    private var currentUrl = DEFAULT_URL

    /** Hold-gesture state (design decision 4). */
    private var settingsOpening = false
    private var holdX = 0f
    private var holdY = 0f
    // The tolerance is attached-context dependent — the base context is null
    // during construction, so this must not run in a field initializer (that
    // crashed first launch as archived as-built D2); lazy defers it to first touch.
    private val holdTolerancePx by lazy { HoldTolerance.tolerancePx(resources.displayMetrics.density) }

    /** Content root: the WebView at the bottom, hint + hold-progress indicator above (design decision 3). */
    private lateinit var contentRoot: FrameLayout

    /** First-run hint state (improve-settings-gesture design decision 1). */
    private var hintView: TextView? = null
    private val dismissHint = Runnable { removeHintView() }

    /** The hold-progress indicator while a hold is in progress (design decision 2). */
    private var progressView: HoldProgressView? = null

    /** Opens Settings when the ~3 s hold completes; the flag keeps it from stacking
     *  two settings instances (design decision 4). */
    private val openSettingsOnHold = Runnable {
        if (!settingsOpening) {
            settingsOpening = true
            Log.i(TAG, "hold gesture - opening settings")
            cancelHoldProgress()
            startActivity(Intent(this, SettingsActivity::class.java))
        }
    }

    /** Immediate retry when connectivity returns (design decision 6). */
    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onLost(network: Network) {
            networkAvailable = false
            Log.i(TAG, "network lost")
        }

        override fun onAvailable(network: Network) {
            val recovered = !networkAvailable
            networkAvailable = true
            if (recovered) {
                Log.i(TAG, "network available - immediate retry")
                retryAttempts = 0
                cancelPendingRetry()
                lastLoadFailed = false
                loadRadiance(storedUrl())
            }
        }
    }

    private val webViewClient = object : WebViewClient() {
        override fun onReceivedError(
            view: WebView,
            request: WebResourceRequest,
            error: WebResourceError
        ) {
            if (request.isForMainFrame) {
                lastLoadFailed = true
                scheduleRetry("${error.errorCode}: ${error.description}")
            }
        }

        override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
            lastLoadFailed = false
        }

        override fun onPageFinished(view: WebView, url: String?) {
            if (!lastLoadFailed) {
                retryAttempts = 0
                cancelPendingRetry()
                pageLoadedEver = true
                Log.i(TAG, "load success")
            }
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            // Defense-in-depth beyond the spec's tested scope (design decision 6):
            // a renderer cannot be killed over adb without root, so no spec test covers this.
            Log.e(TAG, "renderer gone (didCrash=${detail.didCrash()}) - rebuilding WebView")
            rebuildWebView()
            return true
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        prefs = getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
        // Instance method (verified against android.jar: no static variant exists).
        CookieManager.getInstance().setAcceptCookie(true)
        webView = createWebView()
        // The content root outlives the WebView (design decision 3): rebuilds swap
        // the child, and the hint/hold-progress indicator stay siblings on top.
        contentRoot = FrameLayout(this)
        contentRoot.addView(webView)
        setContentView(contentRoot)
        applyImmersiveMode()
        connectivityManager = getSystemService(ConnectivityManager::class.java)
        networkAvailable = connectivityManager.activeNetwork != null
        connectivityManager.registerDefaultNetworkCallback(networkCallback, handler)
        maybeShowFirstRunHint()
    }

    override fun onResume() {
        super.onResume()
        settingsOpening = false
        // No indicator may survive into a resumed display (design decision 2).
        cancelHoldProgress()
        applyImmersiveMode()
        val stored = storedUrl()
        if (stored != currentUrl) {
            // URL-change path (design decision 2): stale-URL backoff state must not
            // leak into the new URL — cancel the pending retry and reset first.
            // Checked before pageLoadedEver so a URL change made before the first
            // successful load also clears the old URL's backoff state.
            cancelPendingRetry()
            retryAttempts = 0
            lastLoadFailed = false
            loadRadiance(stored)
        } else if (!pageLoadedEver) {
            // 0.1.0 semantics preserved (design decision 2): a plain reload of the
            // stored URL with the retry state untouched.
            loadRadiance(stored)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            applyImmersiveMode()
        }
    }

    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        // Consumed on purpose: a dedicated display must not be accidentally exited
        // (spec requirement "No accidental exit"). targetSdk 32 also routes the back
        // gesture through this method (predictive back applies to targetSdk 33+).
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        // The hold detector sees touches before the WebView consumes them, so the
        // gesture works over page content (design decision 4). The standard
        // GestureDetector long-press (~500 ms) is deliberately NOT used: it would
        // collide with WebView text selection.
        when (ev.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                // The first touch also dismisses the first-run hint (design decision 1).
                removeHintView()
                holdX = ev.rawX
                holdY = ev.rawY
                showHoldProgress(ev.rawX, ev.rawY)
                handler.postDelayed(openSettingsOnHold, HOLD_TIMEOUT_MS)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                handler.removeCallbacks(openSettingsOnHold)
                cancelHoldProgress()
            }
            else -> {
                // Movement beyond the per-axis tolerance is not a hold (design decision 4).
                if (!HoldTolerance.withinTolerance(ev.rawX - holdX, ev.rawY - holdY, holdTolerancePx)) {
                    handler.removeCallbacks(openSettingsOnHold)
                    cancelHoldProgress()
                }
            }
        }
        return super.dispatchTouchEvent(ev)
    }

    override fun onPause() {
        super.onPause()
        // Public-API cookie persistence path (design decision 7): flush pending cookie
        // writes to disk before the process can be killed.
        CookieManager.getInstance().flush()
    }

    override fun onStop() {
        super.onStop()
        CookieManager.getInstance().flush()
    }

    override fun onDestroy() {
        cancelPendingRetry()
        handler.removeCallbacks(dismissHint)
        cancelHoldProgress()
        connectivityManager.unregisterNetworkCallback(networkCallback)
        webView.destroy()
        super.onDestroy()
    }

    private fun createWebView(): WebView =
        WebView(this).apply {
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            webViewClient = this@MainActivity.webViewClient
        }

    private fun rebuildWebView() {
        val old = webView
        webView = createWebView()
        // Swap only the WebView child (design decision 3): the content root keeps
        // the hint and hold-progress indicator above the page.
        contentRoot.addView(webView, 0)
        contentRoot.removeView(old)
        old.destroy()
        retryAttempts = 0
        lastLoadFailed = false
        applyImmersiveMode()
        loadRadiance(storedUrl())
    }

    /** The URL currently stored in the app's settings (design decision 1). */
    private fun storedUrl(): String = prefs.getString(KEY_URL, DEFAULT_URL) ?: DEFAULT_URL

    /**
     * Single load path (design decision 2): records the URL and logs it before
     * loading. The `load: <url>` marker is the scriptable evidence for T-012.
     */
    private fun loadRadiance(url: String) {
        currentUrl = url
        Log.i(TAG, "load: $url")
        webView.loadUrl(url)
    }

    private fun scheduleRetry(reason: String) {
        retryAttempts++
        val delayMs = RetryBackoff.delayMsForAttempt(retryAttempts)
        Log.w(TAG, "load failed ($reason) - retry #$retryAttempts in ${delayMs}ms")
        cancelPendingRetry()
        val retry = Runnable { loadRadiance(storedUrl()) }
        pendingRetry = retry
        handler.postDelayed(retry, delayMs)
    }

    private fun cancelPendingRetry() {
        pendingRetry?.let { handler.removeCallbacks(it) }
        pendingRetry = null
    }

    /** Immersive-sticky bars, re-applied on window-focus regain (design decision 4). */
    private fun applyImmersiveMode() {
        window.insetsController?.apply {
            hide(WindowInsets.Type.systemBars())
            systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
    }

    /**
     * Shows the one-time first-run hint when the flag is absent, then never again
     * (improve-settings-gesture design decision 1): the flag is set the moment the
     * hint is shown, so "once" is literal even if the process dies before dismissal.
     * Dismissed by the first touch (dispatchTouchEvent) or after HINT_TIMEOUT_MS.
     */
    private fun maybeShowFirstRunHint() {
        if (prefs.getBoolean(KEY_HINT_SHOWN, false)) return
        prefs.edit().putBoolean(KEY_HINT_SHOWN, true).apply()
        val density = resources.displayMetrics.density
        val hint = TextView(this).apply {
            text = getString(R.string.settings_hint)
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setPadding(
                (16 * density).toInt(), (8 * density).toInt(),
                (16 * density).toInt(), (8 * density).toInt()
            )
            background = GradientDrawable().apply {
                setColor(getColor(R.color.hint_background))
                cornerRadius = 12f * density
            }
            isClickable = false
            isFocusable = false
        }
        hintView = hint
        contentRoot.addView(
            hint,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            ).apply { bottomMargin = (48 * density).toInt() }
        )
        handler.postDelayed(dismissHint, HINT_TIMEOUT_MS)
        Log.i(TAG, "first-run hint - shown")
    }

    /** Removes the first-run hint and its auto-dismiss callback (design decision 1). */
    private fun removeHintView() {
        handler.removeCallbacks(dismissHint)
        hintView?.let { contentRoot.removeView(it) }
        hintView = null
    }

    /**
     * Shows the hold-progress indicator at the touch point, above the fingertip,
     * clamped to the window (improve-settings-gesture design decision 2).
     */
    private fun showHoldProgress(rawX: Float, rawY: Float) {
        val view = progressView ?: HoldProgressView(this).also {
            progressView = it
            contentRoot.addView(
                it,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    FrameLayout.LayoutParams.WRAP_CONTENT
                )
            )
        }
        val metrics = resources.displayMetrics
        val size = (HoldProgressView.INDICATOR_SIZE_DP * metrics.density).toInt()
        val x = (rawX - size / 2f).toInt()
            .coerceIn(0, (metrics.widthPixels - size).coerceAtLeast(0))
        val y = (rawY - HoldProgressView.FINGER_OFFSET_DP * metrics.density - size).toInt()
            .coerceIn(0, (metrics.heightPixels - size).coerceAtLeast(0))
        view.translationX = x.toFloat()
        view.translationY = y.toFloat()
        view.animateHold(HOLD_TIMEOUT_MS)
    }

    /** Stops and removes the hold-progress indicator — every removal path (design decision 2). */
    private fun cancelHoldProgress() {
        progressView?.let {
            it.cancelHold()
            contentRoot.removeView(it)
        }
        progressView = null
    }
}