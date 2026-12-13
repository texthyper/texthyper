package com.texthyper.app.ui.reader

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.content.FileProvider
import com.texthyper.app.data.Article
import com.texthyper.app.data.Highlight
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * A highlight as a square share image, drawn on the device so it works
 * offline and for highlights that haven't uploaded yet. Follows the web's
 * card (app/models/highlight/card.rb) and the iOS app's: the passage in
 * Literata on a paper tint of the highlight's colour, the note under it,
 * the article below.
 */
object HighlightCard {
    private const val SIDE = 1080
    private const val PAD = 90

    private class Tint(val background: Int, val bar: Int)

    private val tints = mapOf(
        "yellow" to Tint(0xFFF6ECC9.toInt(), 0xFFD9A92F.toInt()),
        "green" to Tint(0xFFE3EFDC.toInt(), 0xFF5F9F5A.toInt()),
        "blue" to Tint(0xFFE0EAF7.toInt(), 0xFF5A86C9.toInt()),
        "pink" to Tint(0xFFF7E2EA.toInt(), 0xFFCF5F8E.toInt()),
        "purple" to Tint(0xFFEBE3F7.toInt(), 0xFF8A63C9.toInt()),
    )
    private const val TEXT = 0xFF1F1D1A.toInt()
    private const val SOFT = 0xFF4B4640.toInt()
    private const val MUTED = 0xFF7A736A.toInt()

    /** Opens the share sheet with the card, plus the passage, the title and the link as text. */
    suspend fun share(context: Context, highlight: Highlight, article: Article) {
        val file = withContext(Dispatchers.Default) {
            File(context.cacheDir, "cards").apply { mkdirs() }.resolve("highlight-${highlight.id}.png").also { file ->
                file.outputStream().use { render(context, highlight, article).compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
        }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val send = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .putExtra(Intent.EXTRA_TEXT, message(highlight, article))
            .putExtra(Intent.EXTRA_SUBJECT, article.title)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(null, uri)
        context.startActivity(Intent.createChooser(send, null))
    }

    fun message(highlight: Highlight, article: Article) =
        "“${highlight.quoteExact}”\n\n${article.title}\n${article.url}"

    fun render(context: Context, highlight: Highlight, article: Article): Bitmap {
        val tint = tints[highlight.color] ?: tints.getValue("yellow")
        val serif = Typeface.createFromAsset(context.assets, "fonts/Literata.ttf")
        val sans = Typeface.createFromAsset(context.assets, "fonts/Geist.ttf")
        val sansMedium = Typeface.create(sans, 500, false)
        val inner = SIDE - PAD * 2

        val bitmap = Bitmap.createBitmap(SIDE, SIDE, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(tint.background)

        // Footer first, so the quote knows how much room it has.
        val byline = listOfNotNull(article.author?.takeIf(String::isNotBlank), article.domain.takeIf(String::isNotBlank)).joinToString("  ·  ")
        val title = layout(article.title, paint(sansMedium, 30f, TEXT), inner, maxLines = 2)
        val meta = layout(byline, paint(sans, 26f, MUTED), inner - 180, maxLines = 1)
        val wordmark = paint(sansMedium, 24f, MUTED)
        val footerHeight = title.height + 10 + meta.height
        val barHeight = 8
        val gap = 48
        val available = SIDE - PAD * 2 - barHeight - gap - footerHeight - gap

        canvas.drawRoundRect(RectF(PAD.toFloat(), PAD.toFloat(), PAD + 72f, PAD + barHeight.toFloat()), 3f, 3f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = tint.bar })

        // The quote (and note) at the largest size that fits.
        val note = highlight.comment?.takeIf(String::isNotBlank)
        var quote: StaticLayout
        var noteLayout: StaticLayout?
        var points = 60f
        while (true) {
            quote = layout("“${highlight.quoteExact}”", paint(serif, points, TEXT), inner, spacing = points * 0.28f)
            noteLayout = note?.let { layout(it, paint(sans, maxOf(points * 0.5f, 24f), SOFT), inner, spacing = 8f) }
            val total = quote.height + (noteLayout?.let { it.height + 38 } ?: 0)
            if (total <= available || points <= 26f) break
            points -= 2f
        }

        var y = (PAD + barHeight + gap).toFloat()
        canvas.drawLayout(quote, PAD.toFloat(), y, maxHeight = available)
        noteLayout?.let {
            y += quote.height + 38
            canvas.drawLayout(it, PAD.toFloat(), y, maxHeight = (PAD + barHeight + gap + available - y).toInt())
        }

        y = (SIDE - PAD - footerHeight).toFloat()
        canvas.drawLayout(title, PAD.toFloat(), y)
        y += title.height + 10
        canvas.drawLayout(meta, PAD.toFloat(), y)
        val mark = "Texthyper"
        canvas.drawText(mark, SIDE - PAD - wordmark.measureText(mark), SIDE - PAD - wordmark.descent(), wordmark)
        return bitmap
    }

    private fun paint(typeface: Typeface, size: Float, color: Int) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        this.typeface = typeface
        textSize = size
        this.color = color
    }

    private fun layout(text: String, paint: TextPaint, width: Int, maxLines: Int = Int.MAX_VALUE, spacing: Float = 0f) =
        StaticLayout.Builder.obtain(text, 0, text.length, paint, width)
            .setAlignment(Layout.Alignment.ALIGN_NORMAL)
            .setLineSpacing(spacing, 1f)
            .setIncludePad(false)
            .setMaxLines(maxLines)
            .setEllipsize(TextUtils.TruncateAt.END)
            .build()

    private fun Canvas.drawLayout(layout: StaticLayout, x: Float, y: Float, maxHeight: Int = layout.height) {
        save()
        translate(x, y)
        clipRect(0, 0, layout.width, maxHeight)
        layout.draw(this)
        restore()
    }
}
