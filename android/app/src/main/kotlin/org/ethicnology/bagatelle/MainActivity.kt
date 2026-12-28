package org.ethicnology.bagatelle

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingLink: String? = null
    private var linkRevision = 0
    private var linkChannel: MethodChannel? = null
    private val handler = Handler(Looper.getMainLooper())
    private val expireLink = Runnable { pendingLink = null }

    private fun keepLink(link: String?) {
        handler.removeCallbacks(expireLink)
        pendingLink = link
        if (link != null) handler.postDelayed(expireLink, 30_000L)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val launch = intent
        if (savedInstanceState == null &&
            ((launch?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0
        ) {
            keepLink(acceptedLink(launch))
        }
        scrubIntent(launch)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.ethicnology.bagatelle/invite_privacy",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setProtected" -> {
                    val protect = call.arguments as? Boolean
                    if (protect == null) {
                        result.error("bad_arguments", null, null)
                    } else {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            setRecentsScreenshotEnabled(!protect)
                        }
                        result.success(null)
                    }
                }
                "copySensitive" -> {
                    val text = call.arguments as? String
                    if (text == null) {
                        result.error("bad_arguments", null, null)
                    } else {
                        val clip = ClipData.newPlainText("", text)
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            clip.description.extras = PersistableBundle().apply {
                                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
                            }
                        }
                        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        clipboard.setPrimaryClip(clip)
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        linkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.ethicnology.bagatelle/deeplink",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "consumeInitialLink") {
                    val link = pendingLink
                    keepLink(null)
                    result.success(link)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        val link = acceptedLink(intent)
        scrubIntent(intent)
        super.onNewIntent(intent)
        if (link == null) return
        keepLink(link)
        val revision = ++linkRevision
        linkChannel?.invokeMethod("onLink", link, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (result == true && revision == linkRevision) keepLink(null)
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}

            override fun notImplemented() {}
        })
    }

    override fun onDestroy() {
        keepLink(null)
        super.onDestroy()
    }

    private fun acceptedLink(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_VIEW) return null
        val uri = intent.data ?: return null
        if (uri.scheme != "https" && !(uri.scheme == "bagatelle" && uri.host == "invite")) return null
        val fragment = uri.fragment ?: return null
        return if (fragment.startsWith("bagatelle=")) "#$fragment" else null
    }

    private fun scrubIntent(delivered: Intent?) {
        delivered?.data = null
        intent?.data = null
        setIntent(Intent(Intent.ACTION_MAIN))
    }
}
