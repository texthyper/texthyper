package com.texthyper.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.texthyper.app.ui.AppRoot
import com.texthyper.app.ui.theme.TexthyperTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val container = (application as TexthyperApplication).container
        // Decided once per launch, not on rotation. `--ez whats_new true` shows it in debug builds.
        val showWhatsNew = savedInstanceState == null && (
            container.whatsNew.takeIfDue(signedIn = container.session.account.value != null) ||
                (BuildConfig.DEBUG && intent.getBooleanExtra("whats_new", false))
            )
        setContent {
            TexthyperTheme { AppRoot(container, showWhatsNew) }
        }
    }
}
