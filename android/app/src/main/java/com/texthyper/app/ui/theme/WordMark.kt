package com.texthyper.app.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle

/** The word over the icon's highlighter stroke (shared/_logo_word on the web). */
@Composable
fun WordMark(modifier: Modifier = Modifier, style: TextStyle = MaterialTheme.typography.headlineSmall) {
    val stroke = remember { PathParser().parsePathString(STROKE).toPath() }
    val color = BrandColors.logoHighlight()
    Text(
        "Texthyper",
        style = style,
        modifier = modifier
            .semantics { heading() }
            .drawBehind {
                val em = style.fontSize.toPx()
                val (width, height) = size.width + 0.6f * em to 1.1f * em
                // The path is in the icon's coordinates: y up from 1024, in the box 12 278 1000 312.
                withTransform({
                    translate(-0.3f * em, (size.height - height) / 2)
                    scale(width / 1000, height / 312, pivot = Offset.Zero)
                    translate(-12f, -278f + 1024f)
                    scale(1f, -1f, pivot = Offset.Zero)
                }) { drawPath(stroke, color) }
            },
    )
}

private const val STROKE = "M829 745 c-22 -1 -703 -58 -708 -59 -32 -5 -61 -23 -75 -44 -2 -3 -5 -6 -6 -7 -4 -2 -19 -12 -23 -16 l-5 -4 0 -55 0 -56 10 -7 c5 -4 12 -8 15 -10 4 -2 6 -5 8 -7 3 -6 16 -19 26 -26 23 -16 46 -22 74 -18 38 6 44 7 64 8 14 0 25 0 42 -1 25 -3 58 -2 83 0 10 1 33 2 64 3 47 1 171 7 191 9 5 1 19 2 30 4 11 2 29 4 42 6 12 1 29 3 39 4 25 4 32 5 58 7 30 3 42 4 65 9 35 8 40 8 72 8 27 1 29 1 36 3 19 6 38 21 48 37 2 3 4 5 4 5 1 0 19 12 24 16 l5 4 0 55 0 56 -3 2 c-4 4 -17 13 -23 17 -3 1 -6 4 -7 7 -5 7 -19 20 -28 26 -30 20 -68 28 -122 24z"
