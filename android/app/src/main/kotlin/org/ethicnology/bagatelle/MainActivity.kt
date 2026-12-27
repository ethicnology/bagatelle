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
        pendingLink = acceptedLink(intent)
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
        super.onNewIntent(intent)
        val link = acceptedLink(intent) ?: return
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
        val data = intent?.data ?: return null
        val link = intent.dataString ?: return null
        return link.takeIf {
            (data.scheme == "bagatelle" || data.scheme == "https") &&
                link.contains("bagatelle=")
        }
    }
}
