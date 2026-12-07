package com.texthyper.app.api

sealed class ApiError(message: String) : Exception(message) {
    data object NotSignedIn : ApiError("Not signed in")
    data object InvalidServerUrl : ApiError("The server address isn't valid")
    data object Offline : ApiError("You're offline")
    /** The device is online but the server didn't answer. */
    data class Unreachable(val host: String) : ApiError("Couldn't reach $host")
    data object Unauthorized : ApiError("Your session has ended. Sign in again.")
    data object NotFound : ApiError("Not found")
    class Http(val status: Int, val detail: String?) : ApiError(detail ?: "The server answered $status")
    class Decoding(detail: String) : ApiError("Unexpected response: $detail")

    /** Worth retrying later; anything else will fail the same way again. */
    val isTransient: Boolean
        get() = this is Offline || this is Unreachable || (this is Http && (status == 0 || status == 429 || status >= 500))
}
