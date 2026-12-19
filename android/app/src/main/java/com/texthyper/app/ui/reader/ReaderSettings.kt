package com.texthyper.app.ui.reader

import android.content.Context
import com.texthyper.app.api.ApiJson
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

enum class ReaderTheme(val label: String) { System("Auto"), Light("Light"), Sepia("Sepia"), Dark("Dark"), Black("Black") }

enum class ReaderFont(val label: String, val css: String) {
    Literata("Literata", "'Literata', Georgia, serif"),
    Serif("Noto Serif", "'Noto Serif', serif"),
    Geist("Geist", "'Geist', sans-serif"),
    Roboto("Roboto", "Roboto, sans-serif"),
}

@Serializable
data class ReaderSettings(
    val theme: ReaderTheme = ReaderTheme.System,
    val font: ReaderFont = ReaderFont.Literata,
    val fontSize: Int = 19,
    val lineHeight: Double = 1.6,
    /** 1 narrow, 2 medium, 3 wide; the web app's three widths. */
    val width: Int = 2,
    val justify: Boolean = false,
    /**
     * A selection becomes a highlight when it ends, with only Highlight and
     * Note in its menu: the iOS app's old way, kept there as a setting. Off:
     * the system menu, with Highlight and Note first.
     */
    val highlightOnLift: Boolean = false,
    /** The colour of the next highlight: the last one picked. */
    val highlightColor: String = "yellow",
) {
    fun resolvedTheme(systemDark: Boolean): String = when (theme) {
        ReaderTheme.System -> if (systemDark) "dark" else "light"
        else -> theme.name.lowercase()
    }

    val isDark get() = theme == ReaderTheme.Dark || theme == ReaderTheme.Black

    /** What the page's `applySettings` takes. */
    fun toJs(systemDark: Boolean): JsonObject = buildJsonObject {
        put("theme", resolvedTheme(systemDark))
        put("fontFamily", font.css)
        put("fontSize", fontSize)
        put("lineHeight", lineHeight)
        put("maxWidth", when (width) { 1 -> "30em"; 3 -> "46em"; else -> "37em" })
        put("justify", justify)
    }

    companion object {
        val fontSizes = 14..30
        val lineHeights = listOf(1.35, 1.5, 1.6, 1.75, 1.9)
    }
}

/** Reading settings, per device (the iOS app does the same). */
class ReaderSettingsStore(context: Context) {
    private val prefs = context.getSharedPreferences("reader", Context.MODE_PRIVATE)
    private val _settings = MutableStateFlow(
        prefs.getString("settings", null)?.let { runCatching { ApiJson.decodeFromString<ReaderSettings>(it) }.getOrNull() } ?: ReaderSettings(),
    )
    val settings: StateFlow<ReaderSettings> = _settings.asStateFlow()

    fun update(transform: (ReaderSettings) -> ReaderSettings) {
        val next = transform(_settings.value)
        _settings.value = next
        prefs.edit().putString("settings", ApiJson.encodeToString(next)).apply()
    }
}
