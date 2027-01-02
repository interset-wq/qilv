package io.github.intersetwq.qilv

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.tan

/// Measures integrated loudness and sample peak for local files and remote
/// streams using Android's MediaExtractor/MediaCodec decoders.
object LoudnessAnalyzer {
    private const val ANALYSIS_DEADLINE_MS = 15_000L
    private const val MICROSECONDS_PER_SECOND = 1_000_000L
    private const val MAX_REMOTE_SNIPPET_BYTES = 1_200_000
    private const val REMOTE_DOWNLOAD_DEADLINE_MS = 3_000L

    fun analyze(
        context: Context,
        source: String,
        headers: Map<String, String>,
        maxSeconds: Int,
    ): Map<String, Any> {
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var downloaded: File? = null
        try {
            when {
                source.startsWith("http://", ignoreCase = true) ||
                    source.startsWith("https://", ignoreCase = true) -> {
                    downloaded = downloadRemoteSnippet(context, source, headers)
                    extractor.setDataSource(downloaded.absolutePath)
                }

                source.startsWith("content://") ->
                    extractor.setDataSource(context, Uri.parse(source), headers)

                else -> extractor.setDataSource(source)
            }

            var audioTrack = -1
            var inputFormat: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME).orEmpty()
                if (mime.startsWith("audio/")) {
                    audioTrack = index
                    inputFormat = format
                    break
                }
            }
            if (audioTrack < 0 || inputFormat == null) {
                throw IOException("No audio track found")
            }
            extractor.selectTrack(audioTrack)
            val mime = inputFormat.getString(MediaFormat.KEY_MIME).orEmpty()
            val codec = MediaCodec.createDecoderByType(mime)
            decoder = codec
            codec.configure(inputFormat, null, null, 0)
            codec.start()

            val accumulator = LoudnessAccumulator()
            accumulator.configure(inputFormat)
            val bufferInfo = MediaCodec.BufferInfo()
            val limitUs =
                maxSeconds.coerceIn(5, 120).toLong() * MICROSECONDS_PER_SECOND
            val deadline = System.currentTimeMillis() + ANALYSIS_DEADLINE_MS
            var inputDone = false
            var outputDone = false
            while (!outputDone) {
                if (!inputDone) {
                    val inputIndex = codec.dequeueInputBuffer(10_000)
                    if (inputIndex >= 0) {
                        val inputBuffer = codec.getInputBuffer(inputIndex)
                            ?: throw IOException("Decoder input buffer unavailable")
                        inputBuffer.clear()
                        val size = extractor.readSampleData(inputBuffer, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(
                                inputIndex,
                                0,
                                0,
                                0,
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(
                                inputIndex,
                                0,
                                size,
                                extractor.sampleTime.coerceAtLeast(0),
                                0,
                            )
                            extractor.advance()
                        }
                    }
                }
                val outputIndex = codec.dequeueOutputBuffer(bufferInfo, 10_000)
                if (outputIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    accumulator.configure(codec.outputFormat)
                } else if (outputIndex >= 0) {
                    val outputBuffer = codec.getOutputBuffer(outputIndex)
                    if (outputBuffer != null && bufferInfo.size > 0) {
                        outputBuffer.position(bufferInfo.offset)
                        outputBuffer.limit(bufferInfo.offset + bufferInfo.size)
                        accumulator.process(outputBuffer)
                    }
                    val endOfStream =
                        bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                    codec.releaseOutputBuffer(outputIndex, false)
                    if (endOfStream) {
                        outputDone = true
                    } else if (bufferInfo.presentationTimeUs >= limitUs &&
                        accumulator.hasEnoughSamples()
                    ) {
                        outputDone = true
                    }
                }
                if (System.currentTimeMillis() >= deadline) {
                    if (accumulator.hasEnoughSamples()) {
                        outputDone = true
                    } else {
                        throw IOException("Loudness analysis timed out")
                    }
                }
            }
            return accumulator.result()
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
                extractor.release()
            } catch (_: Exception) {
            }
            try {
                downloaded?.delete()
            } catch (_: Exception) {
            }
        }
    }

    private fun downloadRemoteSnippet(
        context: Context,
        source: String,
        headers: Map<String, String>,
    ): File {
        val rawExtension = Uri.parse(source).lastPathSegment
            ?.substringAfterLast('.', "")
            ?.lowercase()
            ?.filter { it.isLetterOrDigit() }
            .orEmpty()
        val extension = if (rawExtension.length in 2..5) rawExtension else "audio"
        val file = File.createTempFile("qilv-loudness-", ".$extension", context.cacheDir)
        val deadline = System.currentTimeMillis() + REMOTE_DOWNLOAD_DEADLINE_MS
        val urls = if (source.startsWith("http://", ignoreCase = true)) {
            listOf(URL("https://" + source.substring(7)), URL(source))
        } else {
            listOf(URL(source))
        }
        var lastError: Exception? = null
        try {
            for (url in urls) {
                if (System.currentTimeMillis() >= deadline) break
                try {
                    downloadFrom(url, headers, file, deadline)
                    if (file.length() >= 1024) return file
                } catch (error: Exception) {
                    lastError = error
                }
            }
            throw lastError ?: IOException("Empty audio response")
        } catch (error: Exception) {
            try {
                file.delete()
            } catch (_: Exception) {
            }
            throw error
        }
    }

    private fun downloadFrom(
        source: URL,
        headers: Map<String, String>,
        target: File,
        deadline: Long,
    ) {
        var current = source
        var redirects = 0
        while (true) {
            val connection = current.openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = 3_000
                connection.readTimeout = 3_000
                connection.instanceFollowRedirects = false
                connection.setRequestProperty("Accept-Encoding", "identity")
                for ((key, value) in headers) {
                    connection.setRequestProperty(key, value)
                }
                val code = connection.responseCode
                if (code in 300..399 && redirects < 3) {
                    val location = connection.getHeaderField("Location")
                        ?: throw IOException("Redirect without Location")
                    current = URL(current, location)
                    redirects++
                    continue
                }
                if (code !in 200..299) {
                    throw IOException("HTTP $code while fetching audio")
                }
                connection.inputStream.use { input ->
                    target.outputStream().use { output ->
                        val buffer = ByteArray(16 * 1024)
                        var total = 0
                        while (
                            total < MAX_REMOTE_SNIPPET_BYTES &&
                            System.currentTimeMillis() < deadline
                        ) {
                            val remaining = MAX_REMOTE_SNIPPET_BYTES - total
                            val read = input.read(
                                buffer,
                                0,
                                minOf(buffer.size, remaining),
                            )
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            total += read
                        }
                    }
                }
                return
            } finally {
                connection.disconnect()
            }
        }
    }

    private class LoudnessAccumulator {
        private var sampleRate = 48_000
        private var channels = 2
        private var encoding = AudioFormat.ENCODING_PCM_16BIT
        private var shelf = shelfFilter(48_000.0)
        private var highPass = highPassFilter(48_000.0)
        private var shelfStates: List<FilterState> = List(2) { FilterState() }
        private var highPassStates: List<FilterState> = List(2) { FilterState() }
        private var blockFrames = (48_000 * 0.4).toInt()
        private var blockSumSq = 0.0
        private var blockFrameCount = 0
        private val blockEnergies = mutableListOf<Double>()
        private var totalFrames = 0L
        private var totalSumSq = 0.0
        private var peak = 0.0
        private var configured = false

        fun configure(format: MediaFormat) {
            val newRate = if (format.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            } else {
                sampleRate
            }
            val newChannels = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else {
                channels
            }
            val newEncoding = if (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                format.containsKey(MediaFormat.KEY_PCM_ENCODING)
            ) {
                format.getInteger(MediaFormat.KEY_PCM_ENCODING)
            } else {
                AudioFormat.ENCODING_PCM_16BIT
            }
            if (
                configured &&
                newRate == sampleRate &&
                newChannels == channels &&
                newEncoding == encoding
            ) {
                return
            }
            sampleRate = newRate.coerceIn(8_000, 192_000)
            channels = newChannels.coerceIn(1, 8)
            encoding = newEncoding
            shelf = shelfFilter(sampleRate.toDouble())
            highPass = highPassFilter(sampleRate.toDouble())
            shelfStates = List(channels) { FilterState() }
            highPassStates = List(channels) { FilterState() }
            blockFrames = max(1, (sampleRate * 0.4).toInt())
            blockSumSq = 0.0
            blockFrameCount = 0
            configured = true
        }

        fun hasEnoughSamples(): Boolean = totalFrames > sampleRate / 2

        fun process(buffer: ByteBuffer) {
            buffer.order(ByteOrder.nativeOrder())
            val frameBytes = bytesPerSample(encoding) * channels
            if (frameBytes <= 0) return
            val frames = buffer.remaining() / frameBytes
            for (index in 0 until frames) {
                for (channel in 0 until channels) {
                    val raw = readSample(buffer)
                    val magnitude = abs(raw)
                    if (magnitude > peak) peak = magnitude
                    val weighted = highPassStates[channel].process(
                        shelfStates[channel].process(raw, shelf),
                        highPass,
                    )
                    val energy = weighted * weighted
                    blockSumSq += energy
                    totalSumSq += energy
                }
                totalFrames++
                blockFrameCount++
                if (blockFrameCount >= blockFrames) {
                    blockEnergies.add(blockSumSq / blockFrameCount)
                    blockSumSq = 0.0
                    blockFrameCount = 0
                }
            }
        }

        fun result(): Map<String, Any> {
            if (blockFrameCount >= blockFrames / 4) {
                blockEnergies.add(blockSumSq / blockFrameCount)
            } else if (blockEnergies.isEmpty() && totalFrames > 0) {
                blockEnergies.add(totalSumSq / totalFrames)
            }
            val absoluteThreshold = 10.0.pow((-70.0 + 0.691) / 10.0)
            val aboveAbsolute = blockEnergies.filter { it > absoluteThreshold }
            val gateBase = if (aboveAbsolute.isEmpty()) blockEnergies else aboveAbsolute
            if (gateBase.isEmpty()) throw IOException("No audio samples decoded")
            val ungated = gateBase.sum() / gateBase.size
            val relativeThreshold = ungated * 0.1
            val gated = gateBase.filter { it > relativeThreshold }
            val measured = if (gated.isEmpty()) gateBase else gated
            val meanEnergy = measured.sum() / measured.size
            if (meanEnergy <= 0.0 || !meanEnergy.isFinite()) {
                throw IOException("Unable to measure track loudness")
            }
            val lufs = -0.691 + 10.0 * log10(meanEnergy)
            val peakDbfs =
                if (peak > 0.0) max(-120.0, 20.0 * log10(peak)) else -120.0
            if (!lufs.isFinite() || !peakDbfs.isFinite()) {
                throw IOException("Unable to measure track loudness")
            }
            return mapOf("lufs" to lufs, "peakDbfs" to peakDbfs)
        }

        private fun bytesPerSample(value: Int): Int = when (value) {
            AudioFormat.ENCODING_PCM_8BIT -> 1
            AudioFormat.ENCODING_PCM_16BIT -> 2
            AudioFormat.ENCODING_PCM_FLOAT -> 4
            AudioFormat.ENCODING_PCM_32BIT -> 4
            21 -> 3 // AudioFormat.ENCODING_PCM_24BIT_PACKED
            else -> 2
        }

        private fun readSample(buffer: ByteBuffer): Double = when (encoding) {
            AudioFormat.ENCODING_PCM_8BIT ->
                ((buffer.get().toInt() and 0xff) - 128) / 128.0

            AudioFormat.ENCODING_PCM_FLOAT -> {
                val value = buffer.float.toDouble()
                if (value.isFinite()) value.coerceIn(-1.0, 1.0) else 0.0
            }

            AudioFormat.ENCODING_PCM_32BIT ->
                buffer.int / 2147483648.0

            21 -> {
                val b0 = buffer.get().toInt() and 0xff
                val b1 = buffer.get().toInt() and 0xff
                val b2 = buffer.get().toInt()
                var value = b0 or (b1 shl 8) or (b2 shl 16)
                if (value and 0x800000 != 0) value = value or -0x1000000
                value / 8388608.0
            }

            else -> buffer.short / 32768.0
        }
    }

    private data class Biquad(
        val b0: Double,
        val b1: Double,
        val b2: Double,
        val a1: Double,
        val a2: Double,
    )

    private class FilterState {
        private var z1 = 0.0
        private var z2 = 0.0

        fun process(input: Double, coefficients: Biquad): Double {
            val output = coefficients.b0 * input + z1
            z1 = coefficients.b1 * input - coefficients.a1 * output + z2
            z2 = coefficients.b2 * input - coefficients.a2 * output
            return output
        }
    }

    private fun shelfFilter(sampleRate: Double): Biquad {
        val f0 = 1681.974450955533
        val gain = 3.999843853973347
        val q = 0.7071752369554196
        val k = tan(PI * f0 / sampleRate)
        val vh = 10.0.pow(gain / 20.0)
        val vb = vh.pow(0.4996667741545416)
        val a0 = 1.0 + k / q + k * k
        return Biquad(
            b0 = (vh + vb * k / q + k * k) / a0,
            b1 = 2.0 * (k * k - vh) / a0,
            b2 = (vh - vb * k / q + k * k) / a0,
            a1 = 2.0 * (k * k - 1.0) / a0,
            a2 = (1.0 - k / q + k * k) / a0,
        )
    }

    private fun highPassFilter(sampleRate: Double): Biquad {
        val f0 = 38.13547087602444
        val q = 0.5003270373238773
        val k = tan(PI * f0 / sampleRate)
        val a0 = 1.0 + k / q + k * k
        return Biquad(
            b0 = 1.0 / a0,
            b1 = -2.0 / a0,
            b2 = 1.0 / a0,
            a1 = 2.0 * (k * k - 1.0) / a0,
            a2 = (1.0 - k / q + k * k) / a0,
        )
    }
}
