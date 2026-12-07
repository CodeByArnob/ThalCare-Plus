package com.arnobrazz.thalcare_flutter

import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val feedbackChannel = "com.arnobrazz.thalcare/feedback_email"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, feedbackChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "openFeedbackEmail") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val recipient = call.argument<String>("recipient")
                val subject = call.argument<String>("subject")
                val body = call.argument<String>("body")
                if (recipient.isNullOrBlank() || subject.isNullOrBlank() || body == null) {
                    result.success(false)
                    return@setMethodCallHandler
                }

                val device = "${Build.MANUFACTURER} ${Build.MODEL} (Android ${Build.VERSION.RELEASE})"
                val completedBody = body.replace(
                    "[Automatically insert device model and Android version if available]",
                    device,
                )
                val emailIntent = Intent(Intent.ACTION_SENDTO).apply {
                    data = Uri.parse("mailto:$recipient")
                    putExtra(Intent.EXTRA_EMAIL, arrayOf(recipient))
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                    putExtra(Intent.EXTRA_TEXT, completedBody)
                }

                try {
                    if (packageManager.resolveActivity(emailIntent, 0) == null) {
                        result.success(false)
                    } else {
                        startActivity(Intent.createChooser(emailIntent, "Send feedback with"))
                        result.success(true)
                    }
                } catch (_: Exception) {
                    result.success(false)
                }
            }
    }
}
