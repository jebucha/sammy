package org.sammy.radiance

import android.app.Activity
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.net.ConnectivityManager
import android.net.Network
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.MotionEvent
import android.view.ViewConfiguration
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
import kotlin.math.abs

/** Default radiance URL for fresh installs (design decision 1). */
const val DEFAULT_URL = "http://192.168.1.79:8000/"

/** SharedPreferences store for the owner-configurable URL (design decision 1). */
internal const val PREFS_NAME = "radiance_prefs"
internal const val KEY_URL = "radiance_url"

/** Hold duration for the settings entry gesture (design decision 4). */
private const val HOLD_TIMEOUT_MS = 3_000L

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
    // ViewConfiguration.get(this) needs an attached context — the base context
    // is null during construction, so this must not run in a field initializer;
    // lazy defers it to the first touch.
    private val touchSlopPx by lazy { ViewConfiguration.get(this).scaledTouchSlop }

    /** Opens Settings when the ~3 s hold completes; the flag keeps it from stacking
     *  two settings instances (design decision 4). */
    private val openSettingsOnHold = Runnable {
        if (!settingsOpening) {
            settingsOpening = true
            Log.i(TAG, "hold gesture - opening settings")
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
        setContentView(webView)
        applyImmersiveMode()
        connectivityManager = getSystemService(ConnectivityManager::class.java)
        networkAvailable = connectivityManager.activeNetwork != null
        connectivityManager.registerDefaultNetworkCallback(networkCallback, handler)
    }

    override fun onResume() {
        super.onResume()
        settingsOpening = false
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
                holdX = ev.rawX
                holdY = ev.rawY
                handler.postDelayed(openSettingsOnHold, HOLD_TIMEOUT_MS)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                handler.removeCallbacks(openSettingsOnHold)
            }
            else -> {
                // Movement beyond touch-slop is not a hold.
                if (abs(ev.rawX - holdX) > touchSlopPx ||
                    abs(ev.rawY - holdY) > touchSlopPx
                ) {
                    handler.removeCallbacks(openSettingsOnHold)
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
        setContentView(webView)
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
}