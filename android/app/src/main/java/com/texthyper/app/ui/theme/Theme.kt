package com.texthyper.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

// The web app's palette (app/assets/tailwind/application.css).
private val Ink = Color(0xFF111111)
private val Paper = Color(0xFFF0F0F0)

private val Light = lightColorScheme(
    primary = Ink,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFF1F1F1),
    onPrimaryContainer = Ink,
    secondary = Ink,
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFE5E5E5),
    onSecondaryContainer = Ink,
    tertiary = Ink,
    onTertiary = Color.White,
    tertiaryContainer = Color(0xFFFFF3B0),
    onTertiaryContainer = Color(0xFF6B5300),
    background = Color.White,
    onBackground = Ink,
    surface = Color.White,
    onSurface = Ink,
    surfaceVariant = Color(0xFFF5F5F5),
    onSurfaceVariant = Color(0xFF666666),
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color.White,
    surfaceContainer = Color.White,
    surfaceContainerHigh = Color.White,
    surfaceContainerHighest = Color(0xFFE5E5E5),
    outline = Color(0xFFC8C8C8),
    outlineVariant = Color(0xFFE5E5E5),
    error = Color(0xFFDC2626),
    inverseSurface = Ink,
    inverseOnSurface = Color.White,
    inversePrimary = Color(0xFFFFDE4A),
)

private val Dark = darkColorScheme(
    primary = Paper,
    onPrimary = Color(0xFF161616),
    primaryContainer = Color(0xFF2B2B2B),
    onPrimaryContainer = Paper,
    secondary = Paper,
    onSecondary = Color(0xFF161616),
    secondaryContainer = Color(0xFF3A3A3A),
    onSecondaryContainer = Paper,
    tertiary = Paper,
    onTertiary = Color(0xFF161616),
    tertiaryContainer = Color(0xFF4A3F12),
    onTertiaryContainer = Color(0xFFF1DC8A),
    background = Color(0xFF161616),
    onBackground = Paper,
    surface = Color(0xFF161616),
    onSurface = Paper,
    surfaceVariant = Color(0xFF262626),
    onSurfaceVariant = Color(0xFF9C9C9C),
    surfaceContainerLowest = Color(0xFF161616),
    surfaceContainerLow = Color(0xFF202020),
    surfaceContainer = Color(0xFF262626),
    surfaceContainerHigh = Color(0xFF262626),
    surfaceContainerHighest = Color(0xFF303030),
    outline = Color(0xFF4A4A4A),
    outlineVariant = Color(0xFF303030),
    inverseSurface = Paper,
    inverseOnSurface = Color(0xFF161616),
    inversePrimary = Color(0xFF161616),
)

/** The colours that are the same in every theme, as on the web. */
object BrandColors {
    val yellow = Color(0xFFFFDE4A)
    val onYellow = Color(0xFF111111)
    val like = Color(0xFFEF4444)

    /** Behind white: the swipe to archive. The primary colour is nearly white in dark mode. */
    @Composable
    fun inkFill() = if (isDark()) Color(0xFF5A5A5A) else Ink

    /** The highlighter's stroke behind the word mark. */
    @Composable
    fun logoHighlight() = if (isDark()) Color(0x29FAE179) else Color(0xFFFAE179)

    /** The marker over a quoted passage. */
    @Composable
    fun marker(color: String) = when {
        color == "yellow" -> if (isDark()) Color(0x38FFDE4A) else yellow
        else -> HighlightColors.swatch(color).copy(alpha = if (isDark()) 0.26f else 0.4f)
    }

    /** Not the system's setting: the reader has themes of its own. */
    @Composable
    private fun isDark() = MaterialTheme.colorScheme.background.luminance() < 0.5f
}

object Fonts {
    lateinit var serif: FontFamily
        private set
    lateinit var sans: FontFamily
        private set

    /** The homepage's and the login page's titles. It has one weight. */
    lateinit var display: FontFamily
        private set

    fun load(assets: android.content.res.AssetManager) {
        if (::serif.isInitialized) return
        fun variable(path: String, weight: FontWeight, italic: Boolean = false) = Font(
            path = path,
            assetManager = assets,
            weight = weight,
            style = if (italic) androidx.compose.ui.text.font.FontStyle.Italic else androidx.compose.ui.text.font.FontStyle.Normal,
            variationSettings = FontVariation.Settings(FontVariation.weight(weight.weight)),
        )
        serif = FontFamily(
            variable("fonts/Literata.ttf", FontWeight.Normal),
            variable("fonts/Literata.ttf", FontWeight.Medium),
            variable("fonts/Literata.ttf", FontWeight.SemiBold),
            variable("fonts/Literata.ttf", FontWeight.Bold),
            variable("fonts/Literata-Italic.ttf", FontWeight.Normal, italic = true),
        )
        sans = FontFamily(
            variable("fonts/Geist.ttf", FontWeight.Normal),
            variable("fonts/Geist.ttf", FontWeight.Medium),
            variable("fonts/Geist.ttf", FontWeight.SemiBold),
            variable("fonts/Geist.ttf", FontWeight.Bold),
        )
        display = FontFamily(Font(path = "fonts/InstrumentSerif-Regular.ttf", assetManager = assets))
    }
}

@Composable
fun TexthyperTheme(dark: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    val context = LocalContext.current
    val typography = remember {
        Fonts.load(context.assets)
        val base = Typography()
        fun TextStyle.sans() = copy(fontFamily = Fonts.sans, letterSpacing = (-0.005).em)
        fun TextStyle.display() = copy(fontFamily = Fonts.display, fontWeight = FontWeight.Normal, letterSpacing = (-0.025).em)
        fun TextStyle.title() = copy(fontFamily = Fonts.sans, fontWeight = FontWeight.SemiBold, letterSpacing = (-0.02).em)
        Typography(
            displayLarge = base.displayLarge.display(),
            displayMedium = base.displayMedium.display(),
            displaySmall = base.displaySmall.display(),
            headlineLarge = base.headlineLarge.title(),
            headlineMedium = base.headlineMedium.title(),
            headlineSmall = base.headlineSmall.title(),
            titleLarge = base.titleLarge.title(),
            titleMedium = base.titleMedium.sans().copy(fontWeight = FontWeight.SemiBold),
            titleSmall = base.titleSmall.sans(),
            bodyLarge = base.bodyLarge.sans(),
            bodyMedium = base.bodyMedium.sans(),
            bodySmall = base.bodySmall.sans(),
            labelLarge = base.labelLarge.sans().copy(fontWeight = FontWeight.Medium),
            labelMedium = base.labelMedium.sans(),
            labelSmall = base.labelSmall.sans(),
        )
    }
    MaterialTheme(colorScheme = if (dark) Dark else Light, typography = typography, content = content)
}

/** Article titles in lists: the reading face, like the web list. */
val ArticleTitleStyle: TextStyle
    @Composable get() = MaterialTheme.typography.titleMedium.copy(
        fontFamily = Fonts.serif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 19.sp,
        lineHeight = 24.sp,
        letterSpacing = (-0.015).em,
    )

object HighlightColors {
    val all = listOf("yellow", "green", "blue", "pink", "purple")

    fun swatch(name: String): Color = when (name) {
        "green" -> Color(0xFF8BD18B)
        "blue" -> Color(0xFF8AB4FF)
        "pink" -> Color(0xFFFF9EC7)
        "purple" -> Color(0xFFC6A6FF)
        else -> Color(0xFFFAE179)
    }
}
