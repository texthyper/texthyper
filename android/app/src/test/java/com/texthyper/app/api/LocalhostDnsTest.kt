package com.texthyper.app.api

import org.junit.Assert.assertEquals
import org.junit.Test

class LocalhostDnsTest {
    @Test
    fun subdomainsOfLocalhostAreLoopback() {
        assertEquals(listOf("127.0.0.1"), LocalhostDns.lookup("app.localhost").map { it.hostAddress })
        assertEquals(listOf("127.0.0.1"), LocalhostDns.lookup("APP.LOCALHOST").map { it.hostAddress })
    }
}
