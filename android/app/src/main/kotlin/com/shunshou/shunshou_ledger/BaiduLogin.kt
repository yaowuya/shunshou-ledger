package com.shunshou.shunshou_ledger

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.verify.domain.DomainVerificationManager
import android.content.pm.verify.domain.DomainVerificationUserState
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The browser owns the login form. Only return a pending verified App Link to Dart. */
internal class BaiduLogin(private val activity: Activity, private val host: String?) {
    private class Pending(val state: String, val redirect: String, val result: MethodChannel.Result) {
        var callback: String? = null
    }
    private var pending: Pending? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "shunshou/baidu").setMethodCallHandler { call, result ->
            when (call.method) {
                "authorize" -> open(call.arguments as? String, result)
                "cancel" -> {
                    if (pending?.state == call.arguments) cancel()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun open(link: String?, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            result.error("requires_android_12", null, null)
            return
        }
        if (pending != null || !activity.hasWindowFocus() || activity.isFinishing) {
            result.error("busy", null, null)
            return
        }
        try {
            val url = Uri.parse(requireNotNull(link))
            require(url.scheme == "https" && url.encodedAuthority == "openapi.baidu.com")
            require(url.encodedPath == "/oauth/2.0/authorize" && url.fragment == null)
            require(url.getQueryParameters("response_type").single() == "token")
            val state = url.getQueryParameters("state").single()
            require(state.isNotEmpty())
            val redirect = Uri.parse(url.getQueryParameters("redirect_uri").single())
            require(host != null && redirect.toString() == "https://$host/oauth/baidu" && verified(redirect))

            val browser = requireNotNull(defaultBrowser())
            val intent = Intent(Intent.ACTION_VIEW, url).addCategory(Intent.CATEGORY_BROWSABLE)
                .setComponent(browser)
            pending = Pending(state, redirect.toString(), result)
            activity.startActivity(intent)
        } catch (_: Exception) {
            pending = null
            result.error("link_unavailable", null, null)
        }
    }

    // Resolve an unrelated site, then verify the selected component handles arbitrary HTTPS URLs.
    @Suppress("DEPRECATION")
    private fun defaultBrowser(): ComponentName? {
        val probe = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.invalid/"))
            .addCategory(Intent.CATEGORY_BROWSABLE)
        val flags = PackageManager.MATCH_DEFAULT_ONLY or PackageManager.GET_RESOLVED_FILTER
        val pm = activity.packageManager
        val selected = pm.resolveActivity(probe, flags)?.activityInfo ?: return null
        val generic = pm.queryIntentActivities(probe, flags).any { candidate ->
            val info = candidate.activityInfo ?: return@any false
            val filter = candidate.filter ?: return@any false
            info.packageName == selected.packageName && info.name == selected.name && info.exported &&
                filter.hasAction(Intent.ACTION_VIEW) && filter.hasCategory(Intent.CATEGORY_BROWSABLE) &&
                filter.hasDataScheme("https") && filter.countDataAuthorities() == 0 &&
                filter.countDataPaths() == 0 && filter.countDataSchemeSpecificParts() == 0
        }
        if (!generic) return null
        return ComponentName(selected.packageName, selected.name)
    }

    @Suppress("DEPRECATION")
    private fun verified(redirect: Uri): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
        val domain = redirect.host ?: return false
        try {
            val target = Intent(Intent.ACTION_VIEW, redirect).addCategory(Intent.CATEGORY_BROWSABLE)
            val resolved = activity.packageManager.resolveActivity(target, PackageManager.MATCH_DEFAULT_ONLY)
                ?.activityInfo ?: return false
            if (resolved.packageName != activity.packageName || resolved.name != activity.javaClass.name) {
                return false
            }
            val manager = activity.getSystemService(DomainVerificationManager::class.java) ?: return false
            val state = manager.getDomainVerificationUserState(activity.packageName) ?: return false
            return state.isLinkHandlingAllowed &&
                state.hostToStateMap[domain] == DomainVerificationUserState.DOMAIN_STATE_VERIFIED
        } catch (_: Exception) {
            return false
        }
    }

    // Strip even rejected callbacks before Flutter sees them. Other links still go to the embedding.
    fun isCallback(uri: Uri?): Boolean =
        host != null && uri != null && host.equals(uri.host, ignoreCase = true) && uri.path == "/oauth/baidu"

    fun receive(value: String?) {
        val request = pending ?: return
        if (request.callback != null || value == null || value.length > 8192) return
        val prefix = request.redirect + "#"
        if (!value.startsWith(prefix)) return
        val fragment = value.substring(prefix.length)
        if ('#' in fragment) return
        // Split before decoding. Uri.getQueryParameters compares encoded keys and misses aliases.
        val state = fragment.splitToSequence('&')
            .filter { Uri.decode(it.substringBefore('=')) == "state" }
            .singleOrNull() ?: return
        if (Uri.decode(state.substringAfter('=', "")) != request.state) return
        // Link handling can be disabled while the browser is open.
        if (!verified(Uri.parse(request.redirect))) return
        request.callback = value
        resume()
    }

    fun resume() {
        val request = pending ?: return
        val link = request.callback ?: return
        if (!activity.hasWindowFocus() || activity.isFinishing) return
        pending = null
        request.result.success(link)
    }

    fun cancel() {
        val request = pending ?: return
        pending = null
        request.result.success(null)
    }
}
