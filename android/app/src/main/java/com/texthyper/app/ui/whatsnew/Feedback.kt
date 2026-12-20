package com.texthyper.app.ui.whatsnew

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import com.texthyper.app.BuildConfig

/** An email to us with the version and device filled in, as the iOS app sends. */
object Feedback {
    const val ADDRESS = "hello@texthyper.com"

    fun emailUri(
        subject: String = "Texthyper feedback",
        version: String = "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})",
        device: String = "${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE}",
    ): Uri = Uri.parse(
        "mailto:$ADDRESS?subject=${Uri.encode(subject)}&body=${Uri.encode("\n\n\nTexthyper $version\n$device")}",
    )

    /** False when there's no mail app to take it. */
    fun send(context: Context): Boolean = try {
        context.startActivity(Intent(Intent.ACTION_SENDTO, emailUri()))
        true
    } catch (_: android.content.ActivityNotFoundException) {
        false
    }
}
