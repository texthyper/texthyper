package com.texthyper.app

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.provider.Settings
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.texthyper.app.api.ApiClient
import com.texthyper.app.api.ApiError
import com.texthyper.app.api.HttpApiClient
import com.texthyper.app.auth.Session
import com.texthyper.app.data.ArticleStorage
import com.texthyper.app.data.LibraryCounts
import com.texthyper.app.data.LocalChanges
import com.texthyper.app.data.SyncEngine
import com.texthyper.app.data.SyncOutcome
import com.texthyper.app.data.TexthyperDatabase
import com.texthyper.app.data.libraryCounts
import com.texthyper.app.ui.reader.ReaderSettingsStore
import com.texthyper.app.ui.whatsnew.WhatsNewStore
import java.io.File
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/** The app's long-lived objects, created once in [TexthyperApplication]. */
class AppContainer(private val context: Context) {
    val session = Session(context)
    val db = TexthyperDatabase.open(context)
    val storage = ArticleStorage(File(context.filesDir, "articles"))
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    val api: ApiClient = HttpApiClient(
        serverUrl = { session.serverUrl },
        token = { session.token },
        isOnline = {
            connectivity.getNetworkCapabilities(connectivity.activeNetwork)
                ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
        },
    )
    val syncEngine = SyncEngine(db, storage) { api }
    val changes = LocalChanges(db, storage)
    val readerSettings = ReaderSettingsStore(context)
    val preferences = AppPreferences(context)
    val whatsNew = WhatsNewStore(context)
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    /** Kept warm for a moment after the drawer closes, so reopening it doesn't count again. */
    val counts: StateFlow<LibraryCounts> =
        db.library().libraryCounts().stateIn(scope, SharingStarted.WhileSubscribed(5_000), LibraryCounts())

    private var pendingSync: Job? = null

    /**
     * Syncs soon, folding bursts of edits into one round trip. If the network
     * is down, WorkManager retries once it is back, even with the app closed.
     */
    fun requestSync(delayMillis: Long = 1_500) {
        if (session.token == null) return
        pendingSync?.cancel()
        pendingSync = scope.launch {
            delay(delayMillis)
            syncNow()
        }
    }

    suspend fun syncNow(): SyncOutcome {
        if (session.token == null) return SyncOutcome()
        val outcome = syncEngine.sync()
        when {
            outcome.error == ApiError.Unauthorized -> session.signedOut()
            outcome.error?.isTransient == true -> scheduleRetryWhenOnline()
        }
        // Just-saved articles take a few seconds to extract; fetch them once they're ready.
        if (outcome.error == null && db.library().extractingCount() > 0 && extractionPolls < 15) {
            extractionPolls++
            requestSync(delayMillis = 4_000)
        } else {
            extractionPolls = 0
        }
        return outcome
    }

    private var extractionPolls = 0

    suspend fun requestLoginCode(serverUrl: String, email: String) {
        session.serverUrl = serverUrl
        api.requestLoginCode(email.trim())
    }

    /** Keeps the offline library when the same account signs back in after its token was revoked. */
    suspend fun signIn(email: String, code: String) {
        val address = email.trim()
        val previous = session.previousAccount
        val token = api.signIn(address, code.trim(), deviceName)
        if (previous != null && !(previous.serverUrl == session.serverUrl && previous.email.equals(address, ignoreCase = true))) {
            syncEngine.resetLocalData()
        }
        session.signedIn(session.serverUrl, address, token)
        schedulePeriodicSync()
        requestSync(delayMillis = 0)
    }

    fun schedulePeriodicSync() {
        val request = PeriodicWorkRequestBuilder<SyncWorker>(1, TimeUnit.HOURS)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork("sync", ExistingPeriodicWorkPolicy.KEEP, request)
    }

    private fun scheduleRetryWhenOnline() {
        val request = OneTimeWorkRequestBuilder<SyncWorker>()
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInitialDelay(5, TimeUnit.SECONDS)
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork("sync-when-online", ExistingWorkPolicy.KEEP, request)
    }

    suspend fun signOut() {
        runCatching { api.signOut() }
        forgetAccount()
    }

    /** Throws, leaving the device signed in, when the server refuses or can't be reached. */
    suspend fun deleteAccount(code: String) {
        api.deleteAccount(code)
        forgetAccount()
    }

    private suspend fun forgetAccount() {
        session.signedOut()
        WorkManager.getInstance(context).cancelAllWork()
        syncEngine.resetLocalData()
    }

    val deviceName: String
        get() = Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)
            ?: "${Build.MANUFACTURER.replaceFirstChar { it.uppercase() }} ${Build.MODEL}"
}

class SyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val container = (applicationContext as TexthyperApplication).container
        val outcome = container.syncEngine.sync()
        return if (outcome.error?.isTransient == true) Result.retry() else Result.success()
    }
}

class AppPreferences(context: Context) {
    private val prefs = context.getSharedPreferences("app", Context.MODE_PRIVATE)

    /** How long the share sheet's Saved card stays up, in seconds; 0 keeps it until dismissed. */
    var shareDismissSeconds: Int
        get() = prefs.getInt("share_dismiss_seconds", 3)
        set(value) = prefs.edit().putInt("share_dismiss_seconds", value).apply()

    /** Whether the card on how to save, above the starter articles, was dismissed. */
    var hidesSaveIntro: Boolean
        get() = prefs.getBoolean("hides_save_intro", false)
        set(value) = prefs.edit().putBoolean("hides_save_intro", value).apply()

    var sort: String
        get() = prefs.getString("sort", "newest") ?: "newest"
        set(value) = prefs.edit().putString("sort", value).apply()
}
