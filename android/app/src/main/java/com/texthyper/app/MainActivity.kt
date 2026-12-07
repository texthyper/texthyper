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
        setContent {
            TexthyperTheme { AppRoot(container) }
        }
    }
}
