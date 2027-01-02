package io.github.intersetwq.qilv

import android.Manifest
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.IOException
import java.util.Locale

/// Copies finished QILV downloads into the public Music/qilv collection so
/// other music apps and the system library can discover them.
object MusicLibraryPublisher {
    fun publish(
        context: Context,
        inputPath: String,
        fileName: String,
        title: String,
        artist: String,
        album: String,
    ): Map<String, Any> {
        val source = File(inputPath)
        if (!source.isFile || source.length() <= 0) {
            throw IOException("Downloaded audio file does not exist")
        }
        val safeName = fileName
            .replace('/', '_')
            .replace('\\', '_')
            .trim()
            .ifBlank { source.name }
        val mimeType = audioMimeType(safeName)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return publishLegacy(context, source, safeName, mimeType)
        }
        val resolver = context.contentResolver
        val relativePath = "${Environment.DIRECTORY_MUSIC}/qilv/"
        val uniqueName = uniqueMediaDisplayName(relativePath, safeName, resolver)
        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, uniqueName)
            put(MediaStore.Audio.Media.MIME_TYPE, mimeType)
            put(MediaStore.Audio.Media.RELATIVE_PATH, relativePath)
            put(MediaStore.Audio.Media.IS_PENDING, 1)
            if (title.isNotBlank()) put(MediaStore.Audio.Media.TITLE, title)
            if (artist.isNotBlank()) put(MediaStore.Audio.Media.ARTIST, artist)
            if (album.isNotBlank()) put(MediaStore.Audio.Media.ALBUM, album)
        }
        val uri = resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Unable to create media store entry")
        try {
            resolver.openOutputStream(uri)?.use { output ->
                source.inputStream().use { input -> input.copyTo(output) }
            } ?: throw IOException("Unable to open media store output stream")
            val completed = ContentValues().apply {
                put(MediaStore.Audio.Media.IS_PENDING, 0)
            }
            resolver.update(uri, completed, null, null)
        } catch (error: Exception) {
            try {
                resolver.delete(uri, null, null)
            } catch (_: Exception) {
            }
            throw error
        }
        val publicDir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
            "qilv",
        )
        return mapOf(
            "uri" to uri.toString(),
            "path" to File(publicDir, uniqueName).absolutePath,
        )
    }

    fun delete(context: Context, rawUri: String): Boolean {
        val uri = Uri.parse(rawUri)
        return when (uri.scheme) {
            "content" -> context.contentResolver.delete(uri, null, null) > 0
            "file" -> {
                val file = File(uri.path ?: return false)
                if (file.isFile) file.delete() else false
            }
            else -> {
                val file = File(rawUri)
                if (file.isFile) file.delete() else false
            }
        }
    }

    private fun publishLegacy(
        context: Context,
        source: File,
        fileName: String,
        mimeType: String,
    ): Map<String, Any> {
        if (
            context.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            throw SecurityException("Storage write permission is required")
        }
        val directory = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC),
            "qilv",
        )
        if (!directory.exists() && !directory.mkdirs()) {
            throw IOException("Unable to create public Music/qilv directory")
        }
        val target = uniquePublicFile(directory, fileName)
        source.copyTo(target)
        MediaScannerConnection.scanFile(
            context,
            arrayOf(target.absolutePath),
            arrayOf(mimeType),
            null,
        )
        return mapOf(
            "uri" to target.absolutePath,
            "path" to target.absolutePath,
        )
    }

    private fun uniqueMediaDisplayName(
        relativePath: String,
        fileName: String,
        resolver: ContentResolver,
    ): String {
        val dot = fileName.lastIndexOf('.')
        val base = if (dot > 0) fileName.substring(0, dot) else fileName
        val extension = if (dot > 0) fileName.substring(dot) else ""
        var candidate = fileName
        var suffix = 1
        while (mediaNameExists(relativePath, candidate, resolver)) {
            candidate = "$base (${suffix++})$extension"
        }
        return candidate
    }

    private fun mediaNameExists(
        relativePath: String,
        displayName: String,
        resolver: ContentResolver,
    ): Boolean {
        val projection = arrayOf(MediaStore.Audio.Media._ID)
        val selection =
            "${MediaStore.Audio.Media.RELATIVE_PATH} = ? AND " +
                "${MediaStore.Audio.Media.DISPLAY_NAME} = ?"
        return try {
            resolver.query(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                arrayOf(relativePath, displayName),
                null,
            )?.use { it.moveToFirst() } ?: false
        } catch (_: Exception) {
            false
        }
    }

    private fun uniquePublicFile(directory: File, fileName: String): File {
        val dot = fileName.lastIndexOf('.')
        val base = if (dot > 0) fileName.substring(0, dot) else fileName
        val extension = if (dot > 0) fileName.substring(dot) else ""
        var candidate = File(directory, fileName)
        var suffix = 1
        while (candidate.exists()) {
            candidate = File(directory, "$base (${suffix++})$extension")
        }
        return candidate
    }

    private fun audioMimeType(fileName: String): String = when (
        fileName.substringAfterLast('.', "").lowercase(Locale.ROOT)
    ) {
        "mp3" -> "audio/mpeg"
        "flac" -> "audio/flac"
        "m4a", "mp4", "m4b" -> "audio/mp4"
        "ogg", "opus" -> "audio/ogg"
        "aac" -> "audio/aac"
        "wav" -> "audio/wav"
        "wma" -> "audio/x-ms-wma"
        "ape" -> "audio/ape"
        else -> "audio/*"
    }
}
