package com.texthyper.app.api

import com.texthyper.app.BuildConfig
import java.net.InetAddress
import java.util.concurrent.TimeUnit
import okhttp3.Dns
import okhttp3.OkHttpClient

/** The one OkHttp client: API calls, offline images and list thumbnails. */
object Http {
    val userAgent = "Texthyper/${BuildConfig.VERSION_NAME} (Android)"

    val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .dns(LocalhostDns)
            .addInterceptor { chain ->
                val request = chain.request()
                chain.proceed(
                    if (request.header("User-Agent") == null) request.newBuilder().header("User-Agent", userAgent).build() else request,
                )
            }
            .build()
    }
}

/**
 * `app.localhost` is the Rails app's development host. Android's resolver only
 * knows `localhost`, so every `*.localhost` name goes to loopback (RFC 6761),
 * which `adb reverse tcp:3000 tcp:3000` forwards to the Mac.
 */
object LocalhostDns : Dns {
    override fun lookup(hostname: String): List<InetAddress> =
        if (hostname.endsWith(".localhost", ignoreCase = true)) {
            listOf(InetAddress.getByAddress(hostname, byteArrayOf(127, 0, 0, 1)))
        } else {
            Dns.SYSTEM.lookup(hostname)
        }
}
