package org.sammy.radiance

import android.app.Activity
import android.graphics.Bitmap
import android.net.ConnectivityManager
import android.net.Network
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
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

/** The single URL this app displays (design decision 8). */
const val RADIANCE_URL = "http://192.168.1.79:8000/"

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
                webView.loadUrl(RADIANCE_URL)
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
        applyImmersiveMode()
        // Reload only when no page was ever loaded (design decision 6); otherwise the
        // displayed page is left untouched.
        if (!pageLoadedEver) {
            webView.loadUrl(RADIANCE_URL)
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
        webView.loadUrl(RADIANCE_URL)
    }

    private fun scheduleRetry(reason: String) {
        retryAttempts++
        val delayMs = RetryBackoff.delayMsForAttempt(retryAttempts)
        Log.w(TAG, "load failed ($reason) - retry #$retryAttempts in ${delayMs}ms")
        cancelPendingRetry()
        val retry = Runnable { webView.loadUrl(RADIANCE_URL) }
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