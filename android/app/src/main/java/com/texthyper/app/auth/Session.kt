package com.texthyper.app.auth

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.core.content.edit
import com.texthyper.app.BuildConfig
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class Account(val serverUrl: String, val email: String) {
    /**
     * The web page that takes an export from Pocket, Instapaper and the rest.
     * Importing lives on the web only; `from` tells the server's log that the
     * visit came from this app.
     */
    val importUrl: String get() = "$serverUrl/import?from=android"
}

/**
 * Which server this install talks to and the API token for it. The token
 * is encrypted with a key that never leaves the Android Keystore.
 */
class Session(context: Context) {
    private val prefs = context.getSharedPreferences("session", Context.MODE_PRIVATE)
    private var cachedToken: String? = prefs.getString(KEY_TOKEN, null)?.let(TokenCipher::decrypt)

    private val _account = MutableStateFlow(currentAccount())
    val account: StateFlow<Account?> = _account.asStateFlow()

    /** The server address typed on the sign-in screen, kept after sign-out. */
    var serverUrl: String
        get() = prefs.getString(KEY_SERVER, null) ?: BuildConfig.DEFAULT_SERVER_URL
        set(value) = prefs.edit { putString(KEY_SERVER, normalize(value)) }

    val token: String? get() = cachedToken

    /** Who signed in last, kept after sign-out so their offline library can be reused. */
    val previousAccount: Account?
        get() {
            val email = prefs.getString(KEY_EMAIL, null) ?: return null
            return Account(prefs.getString(KEY_ACCOUNT_SERVER, null) ?: serverUrl, email)
        }

    fun signedIn(serverUrl: String, email: String, token: String) {
        cachedToken = token
        prefs.edit {
            putString(KEY_SERVER, normalize(serverUrl))
            putString(KEY_ACCOUNT_SERVER, normalize(serverUrl))
            putString(KEY_EMAIL, email)
            putString(KEY_TOKEN, TokenCipher.encrypt(token))
        }
        _account.value = currentAccount()
    }

    fun signedOut() {
        cachedToken = null
        prefs.edit { remove(KEY_TOKEN) }
        _account.value = null
    }

    private fun currentAccount(): Account? = if (cachedToken == null) null else previousAccount

    companion object {
        private const val KEY_SERVER = "server_url"
        private const val KEY_ACCOUNT_SERVER = "account_server_url"
        private const val KEY_EMAIL = "email"
        private const val KEY_TOKEN = "token"

        fun normalize(url: String): String {
            val trimmed = url.trim().trimEnd('/')
            return if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) trimmed else "https://$trimmed"
        }
    }
}

private object TokenCipher {
    private const val ALIAS = "texthyper-api-token"
    private const val TRANSFORMATION = "AES/GCM/NoPadding"

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    fun encrypt(plain: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, key()) }
        val sealed = cipher.iv + cipher.doFinal(plain.toByteArray())
        return Base64.encodeToString(sealed, Base64.NO_WRAP)
    }

    /** Null when the key is gone (app data restored to another device): sign in again. */
    fun decrypt(stored: String): String? = runCatching {
        val sealed = Base64.decode(stored, Base64.NO_WRAP)
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, sealed, 0, 12))
        String(cipher.doFinal(sealed, 12, sealed.size - 12))
    }.getOrNull()
}
