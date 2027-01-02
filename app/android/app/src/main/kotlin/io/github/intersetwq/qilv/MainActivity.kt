package io.github.intersetwq.qilv

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Log
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.intersetwq.qilv.core.qilvcore.Qilvcore
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.Executors

private class ContentConflictException(message: String) : IOException(message)

class MainActivity : AudioServiceActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val loudnessWorker = Executors.newSingleThreadExecutor()

    @Volatile
    private var coreStarted = false

    @Volatile
    private var corePort = 0

    @Volatile
    private var coreToken = ""

    @Volatile
    private var coreDataDir = ""

    @Volatile
    private var scanCancelled = false
    private var platformChannel: MethodChannel? = null
    private var pendingDirectoryResult: MethodChannel.Result? = null
    private var pendingAutoScanResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
        }
        platformChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "qilv/android",
        ).also { channel ->
            channel.setMethodCallHandler(::handlePlatformCall)
        }
    }

    private fun handlePlatformCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startCore" -> {
                val token = call.argument<String>("token")
                val dataDir = call.argument<String>("dataDir")
                when {
                    token.isNullOrBlank() -> result.error(
                        "invalid_token",
                        "A local API token is required",
                        null,
                    )
                    coreStarted -> result.success(corePort)
                    else -> runInBackground(result) {
                        val dir = if (dataDir.isNullOrBlank()) {
                            filesDir.resolve("qilv")
                        } else {
                            File(dataDir)
                        }
                        dir.mkdirs()
                        val port = Qilvcore.start(dir.absolutePath, token).toInt()
                        if (port <= 0) {
                            throw IOException("The local core did not bind a loopback port")
                        }
                        corePort = port
                        coreToken = token
                        coreDataDir = dir.absolutePath
                        coreStarted = true
                        Log.i("QILV", "Local core listening on 127.0.0.1:$port")
                        port
                    }
                }
            }
            "stopCore" -> runInBackground(result) {
                Qilvcore.stop()
                coreStarted = false
                corePort = 0
                coreToken = ""
                true
            }
            "pickAndScanMusicDirectory" -> {
                if (pendingDirectoryResult != null) {
                    result.error("picker_busy", "A directory picker is already open", null)
                } else {
                    pendingDirectoryResult = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                        addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
                        )
                    }
                    startActivityForResult(intent, REQUEST_PICK_DIRECTORY)
                }
            }
            "scanMusicRoots" -> runInBackground(result) {
                scanCancelled = false
                scanMusicRoots()
            }
            "autoScanDefaultDirectories" -> {
                when {
                    pendingAutoScanResult != null -> result.error(
                        "scan_busy",
                        "An audio permission request is already pending",
                        null,
                    )
                    hasAudioPermission() -> runInBackground(result) {
                        scanCancelled = false
                        scanMediaDirectories()
                    }
                    else -> {
                        pendingAutoScanResult = result
                        requestPermissions(
                            arrayOf(audioPermission()),
                            REQUEST_AUDIO_PERMISSION,
                        )
                    }
                }
            }
            "cancelScan" -> {
                scanCancelled = true
                result.success(true)
            }
            "cacheInfo" -> runInBackground(result) { cacheInfo() }
            "clearCache" -> runInBackground(result) { clearCache() }
            "transcodeToM4a" -> {
                val inputPath = call.argument<String>("inputPath")
                val outputPath = call.argument<String>("outputPath")
                val bitrateKbps = call.argument<Int>("bitrateKbps") ?: 192
                if (inputPath.isNullOrBlank() || outputPath.isNullOrBlank()) {
                    result.error("invalid_path", "Input and output paths are required", null)
                } else {
                    runInBackground(result) {
                        transcodeToM4a(inputPath, outputPath, bitrateKbps * 1000)
                        true
                    }
                }
            }
            "materializeTrack" -> {
                val uri = call.argument<String>("uri")
                if (uri.isNullOrBlank()) {
                    result.error("invalid_track_uri", "A content URI is required", null)
                } else {
                    val forceRefresh = call.argument<Boolean>("forceRefresh") == true
                    val fallbackExtension = call.argument<String>("extension").orEmpty()
                    runInBackground(result) {
                        materializeTrack(Uri.parse(uri), forceRefresh, fallbackExtension)
                    }
                }
            }
            "writeTrackContent" -> {
                val uri = call.argument<String>("uri")
                val inputPath = call.argument<String>("inputPath")
                if (uri.isNullOrBlank() || inputPath.isNullOrBlank()) {
                    result.error(
                        "invalid_path",
                        "A content URI and updated input path are required",
                        null,
                    )
                } else {
                    runInBackground(result) {
                        writeTrackContent(Uri.parse(uri), inputPath)
                        true
                    }
                }
            }
            "readTrackLyrics" -> {
                val uri = call.argument<String>("uri")
                if (uri.isNullOrBlank()) {
                    result.error("invalid_track_uri", "A content URI is required", null)
                } else {
                    runInBackground(result) { readTrackLyrics(Uri.parse(uri)) }
                }
            }
            "writeTrackLyrics" -> {
                val uri = call.argument<String>("uri")
                val lyrics = call.argument<String>("lyrics")
                if (uri.isNullOrBlank() || lyrics == null) {
                    result.error(
                        "invalid_track_uri",
                        "A content URI and lyrics content are required",
                        null,
                    )
                } else {
                    runInBackground(result) {
                        writeTrackLyrics(Uri.parse(uri), lyrics)
                    }
                }
            }
            "analyzeLoudness" -> {
                val source = call.argument<String>("source")
                if (source.isNullOrBlank()) {
                    result.error("invalid_source", "An audio source is required", null)
                } else {
                    val rawHeaders = call.argument<Map<*, *>>("headers") ?: emptyMap<Any, Any>()
                    val headers = rawHeaders.entries.associate { entry ->
                        entry.key.toString() to entry.value.toString()
                    }
                    val maxSeconds = call.argument<Int>("maxSeconds") ?: 30
                    runLoudnessInBackground(result) {
                        LoudnessAnalyzer.analyze(this, source, headers, maxSeconds)
                    }
                }
            }
            "publishAudioToMusic" -> {
                val inputPath = call.argument<String>("inputPath")
                val fileName = call.argument<String>("fileName")
                if (inputPath.isNullOrBlank() || fileName.isNullOrBlank()) {
                    result.error("invalid_path", "Input path and file name are required", null)
                } else {
                    runInBackground(result) {
                        MusicLibraryPublisher.publish(
                            this,
                            inputPath,
                            fileName,
                            call.argument<String>("title").orEmpty(),
                            call.argument<String>("artist").orEmpty(),
                            call.argument<String>("album").orEmpty(),
                        )
                    }
                }
            }
            "deleteMusicUri" -> {
                val uri = call.argument<String>("uri")
                if (uri.isNullOrBlank()) {
                    result.success(false)
                } else {
                    runInBackground(result) {
                        MusicLibraryPublisher.delete(this, uri)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    @Deprecated("Use the system document picker result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_PICK_DIRECTORY) return
        val result = pendingDirectoryResult
        pendingDirectoryResult = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        val readPermission = Intent.FLAG_GRANT_READ_URI_PERMISSION
        val writePermission = Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        val permissions = data.flags and (readPermission or writePermission)
        if (permissions and readPermission == 0) {
            result.error(
                "directory_permission_failed",
                "The document provider did not grant read access",
                null,
            )
            return
        }
        try {
            contentResolver.takePersistableUriPermission(uri, permissions)
        } catch (error: SecurityException) {
            result.error("directory_permission_failed", error.message, null)
            return
        }
        runInBackground(result) {
            scanCancelled = false
            scanMusicTree(uri)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_AUDIO_PERMISSION) return
        val result = pendingAutoScanResult ?: return
        pendingAutoScanResult = null
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            runInBackground(result) {
                scanCancelled = false
                scanMediaDirectories()
            }
        } else {
            result.success(0)
        }
    }

    private fun audioPermission(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun hasAudioPermission(): Boolean =
        checkSelfPermission(audioPermission()) == PackageManager.PERMISSION_GRANTED

    private fun scanMusicRoots(): Int {
        val roots = apiRequest("GET", "/api/v1/library/roots")
            .optJSONArray("roots") ?: JSONArray()
        var total = 0
        for (index in 0 until roots.length()) {
            if (scanCancelled) throw IOException("扫描已取消")
            val path = roots.optJSONObject(index)?.optString("path").orEmpty()
            val uri = Uri.parse(path)
            if (uri.scheme == "content" && uri.pathSegments.contains("tree")) {
                total += scanMusicTree(uri)
            }
        }
        if (hasAudioPermission()) {
            total += scanMediaDirectories()
        }
        return total
    }

    private fun scanMediaDirectories(): Int {
        val tracks = mutableListOf<AudioTrack>()
        val reportUri = Uri.parse(MEDIA_MUSIC_ROOT)
        reportScanProgress(0, reportUri)
        val collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val columns = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.SIZE,
        )
        val selection: String
        val selectionArgs: Array<String>
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            columns.add(MediaStore.Audio.Media.RELATIVE_PATH)
            val patterns = listOf("Music/%", "Download/%", "Downloads/%")
            selection = patterns.joinToString(" OR ") {
                "${MediaStore.Audio.Media.RELATIVE_PATH} LIKE ?"
            }
            selectionArgs = patterns.toTypedArray()
        } else {
            columns.add(MediaStore.Audio.Media.DATA)
            val patterns = listOf("%/Music/%", "%/Download/%", "%/Downloads/%")
            selection = patterns.joinToString(" OR ") {
                "${MediaStore.Audio.Media.DATA} LIKE ?"
            }
            selectionArgs = patterns.toTypedArray()
        }
        contentResolver.query(
            collection,
            columns.toTypedArray(),
            selection,
            selectionArgs,
            "${MediaStore.Audio.Media.DATE_ADDED} DESC",
        )?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durationColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val nameColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val sizeColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            while (!scanCancelled && cursor.moveToNext()) {
                val name = cursor.getString(nameColumn) ?: continue
                val format = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
                if (format !in audioFormats) continue
                val title = cursor.getString(titleColumn)?.trim().orEmpty()
                    .ifBlank { name.substringBeforeLast('.', name) }
                val artist = cleanUnknownArtist(cursor.getString(artistColumn))
                val album = cleanUnknownArtist(cursor.getString(albumColumn))
                val size = cursor.getLong(sizeColumn).coerceAtLeast(0)
                val durationMs = cursor.getLong(durationColumn).coerceAtLeast(0)
                val id = cursor.getLong(idColumn)
                val uriString = ContentUris.withAppendedId(collection, id).toString()
                tracks.add(
                    AudioTrack(
                        uri = uriString,
                        filename = name,
                        title = title,
                        artist = artist,
                        album = album,
                        format = format,
                        size = size,
                        duration = (durationMs / 1000).toInt(),
                    ),
                )
                extractCover(Uri.parse(uriString), uriString)
                if (tracks.size % 25 == 0) {
                    reportScanProgress(tracks.size, reportUri)
                }
            }
        }
        if (scanCancelled) throw IOException("扫描已取消")
        uploadTracks(
            rootUri = MEDIA_MUSIC_ROOT,
            reportUri = reportUri,
            tracks = tracks,
            addRootWhenEmpty = false,
        )
        return tracks.size
    }

    private fun cleanUnknownArtist(value: String?): String {
        val trimmed = value?.trim().orEmpty()
        return if (trimmed.equals("<unknown>", ignoreCase = true)) "" else trimmed
    }

    private fun scanMusicTree(treeUri: Uri): Int {
        val tracks = mutableListOf<AudioTrack>()
        val visitedDocuments = mutableSetOf<String>()
        reportScanProgress(0, treeUri)
        val rootDocumentId = DocumentsContract.getTreeDocumentId(treeUri)
        scanDocument(treeUri, rootDocumentId, visitedDocuments, tracks)
        if (scanCancelled) throw IOException("扫描已取消")
        uploadTracks(
            rootUri = treeUri.toString(),
            reportUri = treeUri,
            tracks = tracks,
            addRootWhenEmpty = true,
        )
        return tracks.size
    }

    private fun uploadTracks(
        rootUri: String,
        reportUri: Uri,
        tracks: List<AudioTrack>,
        addRootWhenEmpty: Boolean,
    ) {
        if (tracks.isNotEmpty() || addRootWhenEmpty) {
            val batches = if (tracks.isEmpty()) {
                listOf(emptyList())
            } else {
                tracks.chunked(50)
            }
            for (batch in batches) {
                if (scanCancelled) throw IOException("扫描已取消")
                val jsonTracks = JSONArray()
                batch.forEach { track ->
                    jsonTracks.put(
                        JSONObject()
                            .put("path", track.uri)
                            .put("filename", track.filename)
                            .put("title", track.title)
                            .put("artist", track.artist)
                            .put("album", track.album)
                            .put("format", track.format)
                            .put("size", track.size)
                            .put("duration", track.duration),
                    )
                }
                apiRequest(
                    "POST",
                    "/api/v1/library/import",
                    JSONObject().put("root", rootUri).put("tracks", jsonTracks),
                )
            }
        }
        val keep = JSONArray()
        tracks.forEach { keep.put(it.uri) }
        apiRequest(
            "POST",
            "/api/v1/library/prune",
            JSONObject().put("root", rootUri).put("keep", keep),
        )
        reportScanProgress(tracks.size, reportUri)
    }

    private fun reportScanProgress(count: Int, treeUri: Uri) {
        runOnUiThread {
            platformChannel?.invokeMethod(
                "scanProgress",
                mapOf("count" to count, "root" to treeUri.toString()),
            )
        }
    }

    private fun scanDocument(
        treeUri: Uri,
        documentId: String,
        visited: MutableSet<String>,
        tracks: MutableList<AudioTrack>,
    ) {
        if (scanCancelled || !visited.add(documentId)) return
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(
            treeUri,
            documentId,
        )
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
        )
        contentResolver.query(childrenUri, columns, null, null, null)?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            )
            val nameColumn = cursor.getColumnIndexOrThrow(
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            )
            val mimeColumn = cursor.getColumnIndexOrThrow(
                DocumentsContract.Document.COLUMN_MIME_TYPE,
            )
            val sizeColumn = cursor.getColumnIndex(
                DocumentsContract.Document.COLUMN_SIZE,
            )
            while (!scanCancelled && cursor.moveToNext()) {
                val childId = cursor.getString(idColumn) ?: continue
                val name = cursor.getString(nameColumn).orEmpty()
                val mime = cursor.getString(mimeColumn).orEmpty()
                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    scanDocument(treeUri, childId, visited, tracks)
                } else {
                    val format = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
                    if (format !in audioFormats) continue
                    val uri = DocumentsContract.buildDocumentUriUsingTree(treeUri, childId)
                    val size = if (sizeColumn >= 0 && !cursor.isNull(sizeColumn)) {
                        cursor.getLong(sizeColumn).coerceAtLeast(0)
                    } else {
                        0L
                    }
                    tracks.add(readMetadata(uri, name, format, size))
                    if (tracks.size % 25 == 0) {
                        reportScanProgress(tracks.size, treeUri)
                    }
                }
            }
        }
    }

    private fun readMetadata(uri: Uri, name: String, format: String, size: Long): AudioTrack {
        val retriever = MediaMetadataRetriever()
        var title: String? = null
        var artist: String? = null
        var album: String? = null
        var duration = 0
        var cover: ByteArray? = null
        val trackPath = uri.toString()
        try {
            retriever.setDataSource(this, uri)
            title = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
            artist = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
            album = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)
            duration = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION,
            )?.toLongOrNull()?.div(1000)?.toInt() ?: 0
            if (!hasLocalCover(trackPath)) {
                cover = retriever.embeddedPicture
            }
        } catch (error: Exception) {
            Log.w("QILV", "Unable to read media metadata for $uri", error)
        } finally {
            saveLocalCover(trackPath, cover)
            retriever.release()
        }
        return AudioTrack(
            uri = trackPath,
            filename = name,
            title = title?.takeIf(String::isNotBlank)
                ?: name.substringBeforeLast('.', name),
            artist = artist.orEmpty(),
            album = album.orEmpty(),
            format = format,
            size = size,
            duration = duration,
        )
    }

    private fun coverFile(trackPath: String): File? {
        val dataDir = coreDataDir
        if (dataDir.isBlank()) return null
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(trackPath.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it.toInt() and 0xFF) }
        return File(File(dataDir, "covers/local"), digest)
    }

    private fun hasLocalCover(trackPath: String): Boolean {
        val file = coverFile(trackPath) ?: return false
        return file.isFile && file.length() > 0
    }

    private fun saveLocalCover(trackPath: String, bytes: ByteArray?) {
        if (bytes == null || bytes.isEmpty() || bytes.size > MAX_COVER_BYTES) return
        val target = coverFile(trackPath) ?: return
        if (target.isFile && target.length() > 0) return
        try {
            val dir = target.parentFile ?: return
            if (!dir.exists() && !dir.mkdirs()) return
            val temp = File(dir, "${target.name}.${System.nanoTime()}.tmp")
            temp.writeBytes(bytes)
            if (!temp.renameTo(target)) {
                temp.delete()
                target.writeBytes(bytes)
            }
        } catch (error: Exception) {
            Log.w("QILV", "Unable to store cover for $trackPath", error)
        }
    }

    private fun extractCover(uri: Uri, trackPath: String) {
        if (coreDataDir.isBlank() || hasLocalCover(trackPath)) return
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(this, uri)
            saveLocalCover(trackPath, retriever.embeddedPicture)
        } catch (error: Exception) {
            Log.w("QILV", "Unable to extract cover for $trackPath", error)
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // Retriever may have failed before a native source was attached.
            }
        }
    }

    private fun transcodeToM4a(inputPath: String, outputPath: String, bitrate: Int) {
        val outputFile = File(outputPath)
        if (outputFile.exists()) outputFile.delete()
        outputFile.parentFile?.mkdirs()
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        try {
            extractor.setDataSource(inputPath)
            var inputTrack = -1
            var sourceFormat: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME).orEmpty()
                if (mime.startsWith("audio/")) {
                    inputTrack = index
                    sourceFormat = format
                    break
                }
            }
            val format = sourceFormat ?: throw IOException("No audio track found")
            if (inputTrack < 0) throw IOException("No audio track found")
            extractor.selectTrack(inputTrack)
            val sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            val inputMime = format.getString(MediaFormat.KEY_MIME).orEmpty()
            val dec = MediaCodec.createDecoderByType(inputMime)
            decoder = dec
            dec.configure(format, null, null, 0)
            dec.start()
            val targetFormat = MediaFormat.createAudioFormat(
                MediaFormat.MIMETYPE_AUDIO_AAC,
                sampleRate,
                channels,
            ).apply {
                setInteger(
                    MediaFormat.KEY_AAC_PROFILE,
                    MediaCodecInfo.CodecProfileLevel.AACObjectLC,
                )
                setInteger(MediaFormat.KEY_BIT_RATE, bitrate)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 64 * 1024)
            }
            val enc = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
            encoder = enc
            enc.configure(targetFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            enc.start()
            val mux = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = mux
            var outputTrack = -1
            val bufferInfo = MediaCodec.BufferInfo()
            val timeout = 10_000L
            var inputDone = false
            var decoderDone = false
            var encoderDone = false
            val bytesPerSecond = (sampleRate * channels * 2).coerceAtLeast(1)
            fun drainEncoder(endOfStream: Boolean) {
                while (true) {
                    val outIndex = enc.dequeueOutputBuffer(
                        bufferInfo,
                        if (endOfStream) timeout else 0,
                    )
                    if (outIndex == MediaCodec.INFO_TRY_AGAIN_LATER) return
                    if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (muxerStarted) throw IOException("Encoder format changed twice")
                        outputTrack = mux.addTrack(enc.outputFormat)
                        mux.start()
                        muxerStarted = true
                        continue
                    }
                    if (outIndex < 0) continue
                    val outBuffer = enc.getOutputBuffer(outIndex)
                        ?: throw IOException("Encoder output buffer unavailable")
                    if (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) {
                        bufferInfo.size = 0
                    }
                    if (bufferInfo.size > 0 && muxerStarted) {
                        outBuffer.position(bufferInfo.offset)
                        outBuffer.limit(bufferInfo.offset + bufferInfo.size)
                        mux.writeSampleData(outputTrack, outBuffer, bufferInfo)
                    }
                    enc.releaseOutputBuffer(outIndex, false)
                    if (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                        encoderDone = true
                        return
                    }
                }
            }
            while (!encoderDone) {
                if (!inputDone) {
                    val inIndex = dec.dequeueInputBuffer(timeout)
                    if (inIndex >= 0) {
                        val inBuffer = dec.getInputBuffer(inIndex)
                            ?: throw IOException("Decoder input buffer unavailable")
                        inBuffer.clear()
                        val size = extractor.readSampleData(inBuffer, 0)
                        if (size < 0) {
                            dec.queueInputBuffer(
                                inIndex,
                                0,
                                0,
                                0,
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            inputDone = true
                        } else {
                            dec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                if (!decoderDone) {
                    val outIndex = dec.dequeueOutputBuffer(bufferInfo, timeout)
                    if (outIndex >= 0) {
                        val outBuffer = dec.getOutputBuffer(outIndex)
                            ?: throw IOException("Decoder output buffer unavailable")
                        val isEnd = bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                        if (bufferInfo.size > 0) {
                            outBuffer.position(bufferInfo.offset)
                            outBuffer.limit(bufferInfo.offset + bufferInfo.size)
                            while (outBuffer.hasRemaining()) {
                                val encInIndex = enc.dequeueInputBuffer(100_000L)
                                if (encInIndex < 0) throw IOException("Encoder input timeout")
                                val encIn = enc.getInputBuffer(encInIndex)
                                    ?: throw IOException("Encoder input buffer unavailable")
                                encIn.clear()
                                val remaining = outBuffer.remaining()
                                val chunk = minOf(remaining, encIn.remaining())
                                val bytes = ByteArray(chunk)
                                outBuffer.get(bytes)
                                encIn.put(bytes)
                                val pts = bufferInfo.presentationTimeUs +
                                    ((bufferInfo.size - remaining) * 1_000_000L / bytesPerSecond)
                                enc.queueInputBuffer(encInIndex, 0, chunk, pts, 0)
                                drainEncoder(false)
                            }
                        }
                        dec.releaseOutputBuffer(outIndex, false)
                        if (isEnd) {
                            decoderDone = true
                            val encInIndex = enc.dequeueInputBuffer(timeout)
                            if (encInIndex < 0) throw IOException("Encoder EOS timeout")
                            enc.queueInputBuffer(
                                encInIndex,
                                0,
                                0,
                                0,
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            drainEncoder(true)
                        }
                    }
                }
                if (!encoderDone) drainEncoder(false)
            }
            if (!muxerStarted) throw IOException("Encoder produced no audio")
        } catch (error: Exception) {
            try {
                outputFile.delete()
            } catch (_: Exception) {
            }
            throw error
        } finally {
            try {
                decoder?.stop()
            } catch (_: Exception) {
            }
            try {
                decoder?.release()
            } catch (_: Exception) {
            }
            try {
                encoder?.stop()
            } catch (_: Exception) {
            }
            try {
                encoder?.release()
            } catch (_: Exception) {
            }
            if (muxerStarted) {
                try {
                    muxer?.stop()
                } catch (_: Exception) {
                }
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            extractor.release()
        }
        if (!outputFile.isFile || outputFile.length() <= 0) {
            throw IOException("Converted audio file is empty")
        }
    }

    private fun materializeTrack(
        uri: Uri,
        forceRefresh: Boolean = false,
        fallbackExtension: String = "",
    ): String {
        if (uri.scheme != "content") {
            throw IllegalArgumentException("Only Android content URIs can be opened here")
        }
        val name = displayName(uri)
        val fromDisplayName = name.substringAfterLast('.', "")
            .lowercase(Locale.ROOT)
            .filter { it.isLetterOrDigit() }
        val extension = fromDisplayName.ifBlank {
            fallbackExtension.lowercase(Locale.ROOT)
                .filter { it.isLetterOrDigit() }
                .ifBlank { "audio" }
        }
        val directory = File(cacheDir, "qilv-audio")
        if (!directory.exists() && !directory.mkdirs()) {
            throw IOException("Unable to create the audio cache directory")
        }
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(uri.toString().toByteArray())
            .joinToString("") { "%02x".format(it) }
        val target = File(directory, "$digest.$extension")
        if (!forceRefresh && target.isFile && target.length() > 0) {
            target.setLastModified(System.currentTimeMillis())
            pruneAudioCache(directory, target)
            return target.absolutePath
        }

        val input = contentResolver.openInputStream(uri)
            ?: throw IOException("The selected audio file is no longer available")
        try {
            input.use { source ->
                FileOutputStream(target).use { destination ->
                    source.copyTo(destination)
                }
            }
        } catch (error: Exception) {
            target.delete()
            throw error
        }
        pruneAudioCache(directory, target)
        return target.absolutePath
    }

    private fun writeTrackContent(uri: Uri, inputPath: String) {
        if (uri.scheme != "content") {
            throw IllegalArgumentException("Only Android content URIs can be written here")
        }
        val source = File(inputPath)
        if (!source.isFile || source.length() <= 0) {
            throw IOException("Updated audio file is missing or empty")
        }
        try {
            val descriptor = contentResolver.openFileDescriptor(uri, "rwt")
            if (descriptor != null) {
                descriptor.use { fileDescriptor ->
                    FileInputStream(source).use { input ->
                        FileOutputStream(fileDescriptor.fileDescriptor).use { output ->
                            input.copyTo(output)
                            output.flush()
                        }
                    }
                }
                return
            }
        } catch (error: SecurityException) {
            throw SecurityException(
                "The selected track is not writable; re-select its folder to grant write access",
                error,
            )
        } catch (_: Exception) {
            // Some document providers reject "rwt"; fall back to streaming mode.
        }
        try {
            val output = contentResolver.openOutputStream(uri, "wt")
                ?: throw IOException("Unable to open the selected track for writing")
            output.use { stream ->
                source.inputStream().use { input -> input.copyTo(stream) }
            }
        } catch (error: SecurityException) {
            throw SecurityException(
                "The selected track is not writable; re-select its folder to grant write access",
                error,
            )
        }
    }

    private data class TreeDocumentInfo(
        val treeUri: Uri,
        val parentDocumentId: String,
        val parentDocumentUri: Uri,
    )

    private fun treeDocumentInfo(uri: Uri): TreeDocumentInfo? {
        val segments = uri.pathSegments
        if (
            segments.size < 4 ||
            segments[0] != "tree" ||
            segments[2] != "document"
        ) {
            return null
        }
        val authority = uri.authority ?: return null
        val treeDocumentId = segments[1]
        val documentId = segments[3]
        val parentDocumentId = if (documentId.contains('/')) {
            documentId.substringBeforeLast('/')
        } else {
            treeDocumentId
        }
        val treeUri = DocumentsContract.buildTreeDocumentUri(authority, treeDocumentId)
        val parentDocumentUri = DocumentsContract.buildDocumentUriUsingTree(
            treeUri,
            parentDocumentId,
        )
        return TreeDocumentInfo(treeUri, parentDocumentId, parentDocumentUri)
    }

    private fun findChildDocument(info: TreeDocumentInfo, displayName: String): Uri? {
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(
            info.treeUri,
            info.parentDocumentId,
        )
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        )
        contentResolver.query(childrenUri, columns, null, null, null)?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            )
            val nameColumn = cursor.getColumnIndexOrThrow(
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            )
            while (cursor.moveToNext()) {
                val name = cursor.getString(nameColumn).orEmpty()
                if (name.equals(displayName, ignoreCase = true)) {
                    val id = cursor.getString(idColumn) ?: continue
                    return DocumentsContract.buildDocumentUriUsingTree(info.treeUri, id)
                }
            }
        }
        return null
    }

    private fun readTrackLyrics(uri: Uri): String? {
        if (uri.scheme != "content") return null
        val info = treeDocumentInfo(uri) ?: return null
        val name = displayName(uri)
        if (name.isBlank()) return null
        val lyricsName = name.substringBeforeLast('.', name) + ".lrc"
        val lyricsUri = findChildDocument(info, lyricsName) ?: return null
        contentResolver.openInputStream(lyricsUri)?.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                if (output.size() + read > MAX_LYRICS_BYTES) return null
                output.write(buffer, 0, read)
            }
            return output.toByteArray().toString(Charsets.UTF_8)
        }
        return null
    }

    private fun writeTrackLyrics(uri: Uri, lyrics: String): Map<String, Any> {
        if (uri.scheme != "content") {
            throw UnsupportedOperationException(
                "Lyrics sidecar files are only supported for SAF folder documents",
            )
        }
        val info = treeDocumentInfo(uri) ?: throw UnsupportedOperationException(
            "Lyrics sidecar files are only supported for SAF folder documents",
        )
        val name = displayName(uri)
        if (name.isBlank()) throw IOException("Unable to resolve the track file name")
        val lyricsName = name.substringBeforeLast('.', name) + ".lrc"
        if (findChildDocument(info, lyricsName) != null) {
            throw ContentConflictException("A lyrics file already exists for this track")
        }
        val created = try {
            DocumentsContract.createDocument(
                contentResolver,
                info.parentDocumentUri,
                "text/plain",
                lyricsName,
            )
        } catch (error: SecurityException) {
            throw error
        } catch (error: UnsupportedOperationException) {
            throw UnsupportedOperationException(
                "The selected folder does not support creating lyrics files",
                error,
            )
        } catch (error: Exception) {
            throw IOException("Unable to create the lyrics file", error)
        } ?: throw IOException("Unable to create the lyrics file")
        try {
            val output = contentResolver.openOutputStream(created, "wt")
                ?: throw IOException("Unable to open the lyrics file for writing")
            output.use { stream ->
                stream.write(lyrics.toByteArray(Charsets.UTF_8))
            }
        } catch (error: Exception) {
            try {
                DocumentsContract.deleteDocument(contentResolver, created)
            } catch (_: Exception) {
            }
            throw error
        }
        return mapOf("uri" to created.toString(), "name" to lyricsName)
    }

    private fun pruneAudioCache(directory: File, keep: File) {
        val files = directory.listFiles()?.filter(File::isFile) ?: return
        var totalBytes = files.sumOf(File::length)
        if (totalBytes <= MAX_AUDIO_CACHE_BYTES) return
        for (file in files.filter { it != keep }.sortedBy(File::lastModified)) {
            val size = file.length()
            if (file.delete()) totalBytes -= size
            if (totalBytes <= MAX_AUDIO_CACHE_BYTES) return
        }
    }

    private fun cacheInfo(): Map<String, Any> {
        val directory = File(cacheDir, "qilv-audio")
        val files = directory.listFiles()?.filter(File::isFile) ?: emptyList()
        return mapOf(
            "bytes" to files.sumOf(File::length),
            "count" to files.size,
            "limit" to MAX_AUDIO_CACHE_BYTES,
        )
    }

    private fun clearCache(): Map<String, Any> {
        val directory = File(cacheDir, "qilv-audio")
        directory.listFiles()?.forEach { it.delete() }
        return cacheInfo()
    }

    private fun displayName(uri: Uri): String {
        contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                return cursor.getString(0).orEmpty()
            }
        }
        return uri.lastPathSegment.orEmpty()
    }

    private fun apiRequest(
        method: String,
        path: String,
        payload: JSONObject? = null,
    ): JSONObject {
        val connection = URL("http://127.0.0.1:$corePort$path")
            .openConnection() as HttpURLConnection
        connection.requestMethod = method
        connection.connectTimeout = 10_000
        connection.readTimeout = 60_000
        connection.setRequestProperty("Accept", "application/json")
        connection.setRequestProperty("X-Qilv-Token", coreToken)
        if (payload != null) {
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.outputStream.use {
                it.write(payload.toString().toByteArray(Charsets.UTF_8))
            }
        }
        try {
            val status = connection.responseCode
            val stream = if (status in 200..299) {
                connection.inputStream
            } else {
                connection.errorStream
            }
            val responseText = stream?.bufferedReader()?.use { it.readText() }.orEmpty()
            if (status !in 200..299) {
                val message = try {
                    JSONObject(responseText).optJSONObject("error")
                        ?.optString("message")
                        ?.takeIf(String::isNotBlank)
                } catch (_: Exception) {
                    null
                }
                throw IOException(message ?: "Local core returned HTTP $status")
            }
            return JSONObject(responseText)
        } finally {
            connection.disconnect()
        }
    }

    private fun runInBackground(result: MethodChannel.Result, block: () -> Any?) {
        worker.execute {
            try {
                val value = block()
                runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                runOnUiThread {
                    val code = when (error) {
                        is SecurityException -> "permission_denied"
                        is ContentConflictException -> "already_exists"
                        is UnsupportedOperationException -> "unsupported_operation"
                        else -> "android_library_error"
                    }
                    result.error(code, error.message ?: error.javaClass.simpleName, null)
                }
            }
        }
    }

    private fun runLoudnessInBackground(
        result: MethodChannel.Result,
        block: () -> Any?,
    ) {
        loudnessWorker.execute {
            try {
                val value = block()
                if (value is Map<*, *>) {
                    Log.i("QILV", "Loudness analysis result: $value")
                }
                runOnUiThread { result.success(value) }
            } catch (error: Exception) {
                Log.w("QILV", "Loudness analysis failed", error)
                runOnUiThread { result.success(null) }
            }
        }
    }

    override fun onDestroy() {
        // The Go core lives for the whole app process. Activity recreation must
        // not tear it down while Dart's ApiClient still points at its port.
        worker.shutdown()
        loudnessWorker.shutdown()
        super.onDestroy()
    }

    private data class AudioTrack(
        val uri: String,
        val filename: String,
        val title: String,
        val artist: String,
        val album: String,
        val format: String,
        val size: Long,
        val duration: Int,
    )

    companion object {
        private const val REQUEST_PICK_DIRECTORY = 43822
        private const val REQUEST_NOTIFICATIONS = 43823
        private const val REQUEST_AUDIO_PERMISSION = 43824
        private const val MEDIA_MUSIC_ROOT = "content://media/external/audio/media"
        private const val MAX_AUDIO_CACHE_BYTES = 512L * 1024 * 1024
        private const val MAX_LYRICS_BYTES = 512 * 1024
        private const val MAX_COVER_BYTES = 8 * 1024 * 1024
        private val audioFormats = setOf(
            "aac", "aiff", "flac", "m4a", "mp3", "ogg", "opus", "wav", "wma",
        )
    }
}
