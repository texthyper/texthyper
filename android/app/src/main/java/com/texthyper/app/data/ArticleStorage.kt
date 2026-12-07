package com.texthyper.app.data

import com.texthyper.app.api.ApiJson
import java.io.File
import java.net.URI
import java.security.MessageDigest
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer

/**
 * Offline copies of article bodies and their images, one directory per article:
 *
 *     articles/<id>/content.html
 *     articles/<id>/images.json      remote URL → file name
 *     articles/<id>/images/<sha>.<ext>
 */
class ArticleStorage(val root: File) {
    private val manifestSerializer = MapSerializer(String.serializer(), String.serializer())

    fun directory(articleId: String) = File(root, articleId)

    fun writeContent(html: String, articleId: String) {
        val dir = directory(articleId).apply { mkdirs() }
        writeAtomically(File(dir, "content.html"), html.toByteArray())
    }

    fun content(articleId: String): String? = File(directory(articleId), "content.html").takeIf { it.exists() }?.readText()

    @Synchronized
    fun imageManifest(articleId: String): Map<String, String> {
        val file = File(directory(articleId), "images.json")
        if (!file.exists()) return emptyMap()
        return runCatching { ApiJson.decodeFromString(manifestSerializer, file.readText()) }.getOrDefault(emptyMap())
    }

    @Synchronized
    fun writeImage(data: ByteArray, remoteUrl: String, articleId: String) {
        val dir = File(directory(articleId), "images").apply { mkdirs() }
        val name = fileName(remoteUrl)
        writeAtomically(File(dir, name), data)
        val manifest = imageManifest(articleId) + (remoteUrl to name)
        writeAtomically(File(directory(articleId), "images.json"), ApiJson.encodeToString(manifestSerializer, manifest).toByteArray())
    }

    /** Only files inside the article's images folder. */
    fun imageFile(articleId: String, fileName: String): File? {
        if (fileName.contains('/') || fileName.contains("..") || articleId.contains('/') || articleId.contains("..")) return null
        return File(File(directory(articleId), "images"), fileName).takeIf { it.isFile }
    }

    fun delete(articleId: String) {
        directory(articleId).deleteRecursively()
    }

    fun deleteAll() {
        root.deleteRecursively()
    }

    fun totalSize(): Long = root.walkTopDown().filter { it.isFile }.sumOf { it.length() }

    private fun writeAtomically(file: File, bytes: ByteArray) {
        val tmp = File(file.parentFile, "${file.name}.tmp")
        tmp.writeBytes(bytes)
        tmp.renameTo(file)
    }

    companion object {
        private val allowedExtensions = setOf("jpg", "jpeg", "png", "gif", "webp", "avif", "svg", "heic")
        private val imagePattern = Regex("""<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']""", RegexOption.IGNORE_CASE)

        fun fileName(url: String): String {
            val digest = MessageDigest.getInstance("SHA-256").digest(url.toByteArray())
            val hex = digest.take(12).joinToString("") { "%02x".format(it) }
            val ext = runCatching { URI(url).path }.getOrNull().orEmpty().substringAfterLast('.', "").lowercase()
            return if (ext in allowedExtensions) "$hex.$ext" else hex
        }

        /** Absolute `http(s)` image sources in the HTML, in document order, deduplicated. */
        fun imageUrls(html: String): List<String> =
            imagePattern.findAll(html)
                .map { it.groupValues[1].replace("&amp;", "&") }
                .filter { it.startsWith("http://", ignoreCase = true) || it.startsWith("https://", ignoreCase = true) }
                .distinct()
                .toList()
    }
}
