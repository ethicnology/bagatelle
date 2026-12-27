package org.ethicnology.bagatelle

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingLink: String? = null
    private var linkRevision = 0
    private var linkChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        val launch = intent
        if (savedInstanceState == null &&
            ((launch?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0
        ) {
            pendingLink = acceptedLink(launch)
        }
        scrubIntent(launch)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        linkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.ethicnology.bagatelle/deeplink",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "consumeInitialLink") {
                    val link = pendingLink
                    pendingLink = null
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
        pendingLink = link
        val revision = ++linkRevision
        linkChannel?.invokeMethod("onLink", link, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (result == true && revision == linkRevision) pendingLink = null
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}

            override fun notImplemented() {}
        })
    }

    private fun acceptedLink(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_VIEW) return null
        val uri = intent.data ?: return null
        if (uri.scheme != "bagatelle" && uri.scheme != "https") return null
        val fragment = uri.fragment ?: return null
        return if (fragment.startsWith("bagatelle=")) "#$fragment" else null
    }

    private fun scrubIntent(delivered: Intent?) {
        delivered?.data = null
        intent?.data = null
        setIntent(Intent(Intent.ACTION_MAIN))
    }
}
