package com.akszy.jwgl.ui.components

import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.webkit.CookieManager
import android.webkit.WebChromeClient
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.OpenInBrowser
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.akszy.jwgl.core.SessionStorage
import com.akszy.jwgl.network.CASClient
import com.akszy.jwgl.network.OANet
import com.akszy.jwgl.network.XGNet

private fun isAllowedAkszyUrl(rawUrl: String): Boolean {
    val uri = runCatching { Uri.parse(rawUrl) }.getOrNull() ?: return false
    val scheme = uri.scheme?.lowercase() ?: return false
    if (scheme != "http" && scheme != "https") return false
    val host = uri.host?.lowercase() ?: return false
    return host == "akszy.com" || host.endsWith(".akszy.com")
}

fun clearWebViewCookies() {
    val cm = CookieManager.getInstance()
    cm.removeAllCookies(null)
    cm.flush()
}

fun syncDomainCookiesToWebView() {
    val cm = CookieManager.getInstance()
    cm.setAcceptCookie(true)
    SessionStorage.loadJwglCookies().forEach { (k, v) ->
        when (k) {
            "TGC", "SESSION" -> cm.setCookie(CASClient.CAS_BASE, "$k=$v; Path=/cas; Secure; HttpOnly")
            "JSESSIONID" -> cm.setCookie(CASClient.JWGL_BASE, "$k=$v; Path=/jsxsd; Secure; HttpOnly")
        }
    }
    OANet.jar.snapshot().forEach { rec ->
        val host = rec.domain.trim('.').lowercase().ifEmpty { return@forEach }
        if (host != "akszy.com" && !host.endsWith(".akszy.com")) return@forEach
        val scheme = if (host == "portal.akszy.com" || host == "sso.akszy.com") "https" else "http"
        cm.setCookie("$scheme://$host", "${rec.name}=${rec.value}; Path=${rec.path.ifEmpty { "/" }}")
    }
    XGNet.jar.snapshot().forEach { rec ->
        val host = rec.domain.trim('.').lowercase().ifEmpty { return@forEach }
        if (host != "akszy.com" && !host.endsWith(".akszy.com")) return@forEach
        cm.setCookie("https://$host", "${rec.name}=${rec.value}; Path=${rec.path.ifEmpty { "/" }}; Secure")
    }
    cm.flush()
}

@SuppressLint("SetJavaScriptEnabled")
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WebFallbackScreen(
    title: String,
    url: String,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    var progress by remember { mutableIntStateOf(0) }
    var currentUrl by remember { mutableStateOf(url) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(title, maxLines = 1) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    IconButton(onClick = {
                        runCatching {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(currentUrl)))
                        }
                    }) {
                        Icon(Icons.Rounded.OpenInBrowser, contentDescription = "浏览器打开")
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            if (progress in 1..99) {
                LinearProgressIndicator(progress = { progress / 100f }, modifier = Modifier.fillMaxWidth())
            }
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { ctx ->
                    syncDomainCookiesToWebView()
                    WebView(ctx).apply {
                        settings.javaScriptEnabled = true
                        settings.domStorageEnabled = true
                        settings.allowFileAccess = false
                        settings.allowContentAccess = false
                        settings.loadWithOverviewMode = true
                        settings.useWideViewPort = true
                        webChromeClient = object : WebChromeClient() {
                            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                                progress = newProgress
                            }
                        }
                        webViewClient = object : WebViewClient() {
                            override fun shouldOverrideUrlLoading(
                                view: WebView?,
                                request: android.webkit.WebResourceRequest?
                            ): Boolean {
                                val next = request?.url?.toString() ?: return true
                                if (next == "about:blank" || isAllowedAkszyUrl(next)) return false
                                if (next.startsWith("https://", ignoreCase = true)) {
                                    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(next))) }
                                }
                                return true
                            }

                            override fun onPageFinished(view: WebView?, url: String?) {
                                if (!url.isNullOrEmpty() && isAllowedAkszyUrl(url)) currentUrl = url
                            }
                        }
                        if (isAllowedAkszyUrl(url)) loadUrl(url)
                    }
                }
            )
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WebCASLoginDialog(
    onSuccess: (Map<String, String>) -> Unit,
    onDismiss: () -> Unit
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Scaffold(
            modifier = Modifier.fillMaxSize(),
            topBar = {
                TopAppBar(
                    title = { Text("内置网页统一认证登录") },
                    navigationIcon = {
                        IconButton(onClick = onDismiss) {
                            Icon(Icons.Rounded.Close, contentDescription = "关闭")
                        }
                    }
                )
            }
        ) { padding ->
            AndroidView(
                modifier = Modifier.fillMaxSize().padding(padding),
                factory = { ctx ->
                    val cm = CookieManager.getInstance()
                    WebView(ctx).apply {
                        settings.javaScriptEnabled = true
                        settings.domStorageEnabled = true
                        settings.allowFileAccess = false
                        settings.allowContentAccess = false
                        var delivered = false

                        fun tryHarvestCookies(loadedUrl: String?) {
                            if (delivered) return
                            val u = loadedUrl ?: return
                            val parsed = runCatching { Uri.parse(u) }.getOrNull() ?: return
                            val host = parsed.host?.lowercase().orEmpty()
                            val path = parsed.path.orEmpty()
                            if (host != "jwgl.akszy.com" || !path.startsWith("/jsxsd")) return
                            cm.flush()
                            val cookieSources = listOfNotNull(
                                cm.getCookie(u),
                                cm.getCookie("${CASClient.JWGL_BASE}/jsxsd/"),
                                cm.getCookie("${CASClient.JWGL_BASE}/jsxsd/framework/xsMain.jsp"),
                                cm.getCookie("${CASClient.CAS_BASE}/"),
                                cm.getCookie("${CASClient.CAS_BASE}/login")
                            )
                            val map = linkedMapOf<String, String>()
                            cookieSources.forEach { raw ->
                                raw.split(";").forEach { item ->
                                    val eq = item.indexOf('=')
                                    if (eq > 0) {
                                        val k = item.substring(0, eq).trim()
                                        val v = item.substring(eq + 1).trim()
                                        if (k.isNotEmpty() && v.isNotEmpty()) map[k] = v
                                    }
                                }
                            }
                            if (map.containsKey("JSESSIONID") || map.containsKey("TGC")) {
                                delivered = true
                                post { onSuccess(map) }
                            }
                        }

                        webViewClient = object : WebViewClient() {
                            override fun onPageStarted(view: WebView?, url: String?, favicon: android.graphics.Bitmap?) {
                                tryHarvestCookies(url)
                            }

                            override fun doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Boolean) {
                                tryHarvestCookies(url)
                            }

                            override fun onPageFinished(view: WebView?, loadedUrl: String?) {
                                tryHarvestCookies(loadedUrl)
                            }
                        }
                        loadUrl("${CASClient.CAS_BASE}/login?service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2F")
                    }
                }
            )
        }
    }
}
