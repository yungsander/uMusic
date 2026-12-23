package com.example.umusic

import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

class MainActivity : AudioServiceActivity() {
    private val channelName = "com.example.umusic/media"
    private val deleteRequestCode = 4242
    private var pendingDelete: MethodChannel.Result? = null
    private val pickM3uRequestCode = 4243
    private var pendingPickM3u: MethodChannel.Result? = null
    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deleteAudio" -> {
                        val id = call.argument<Number>("id")?.toLong()
                        if (id == null) {
                            result.error("BAD_ARGS", "Falta el id", null)
                        } else {
                            deleteAudio(id, result)
                        }
                    }
                    "deleteAudios" -> {
                        val ids = call.argument<List<*>>("ids")
                            ?.mapNotNull { (it as? Number)?.toLong() }
                            ?.distinct()
                        if (ids.isNullOrEmpty()) {
                            result.error("BAD_ARGS", "Faltan los ids", null)
                        } else {
                            deleteAudios(ids, result)
                        }
                    }
                    "pickM3uFile" -> {
                        pickM3uFile(result)
                    }
                    "scanFile" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("BAD_ARGS", "Falta la ruta", null)
                        } else {
                            MediaScannerConnection.scanFile(
                                applicationContext,
                                arrayOf(path),
                                null
                            ) { _, _ ->
                                runOnUiThread { result.success(true) }
                            }
                        }
                    }
                    "extractWaveform" -> {
                        val path = call.argument<String>("path")
                        val songId = call.argument<Number>("songId")?.toLong()
                        val samples = (call.argument<Number>("samples")?.toInt() ?: 96)
                            .coerceIn(24, 240)
                        worker.execute {
                            try {
                                val peaks = extractWaveformPeaks(path, songId, samples)
                                runOnUiThread { result.success(peaks) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("WAVEFORM_FAILED", e.message, null)
                                }
                            }
                        }
                    }
                    "trimAudio" -> {
                        val path = call.argument<String>("path")
                        val songId = call.argument<Number>("songId")?.toLong()
                        val startMs = call.argument<Number>("startMs")?.toLong() ?: 0L
                        val endMs = call.argument<Number>("endMs")?.toLong() ?: 0L
                        val fadeInMs = call.argument<Number>("fadeInMs")?.toLong() ?: 0L
                        val fadeOutMs = call.argument<Number>("fadeOutMs")?.toLong() ?: 0L
                        val title = call.argument<String>("title") ?: "Recorte uMusic"
                        val artist = call.argument<String>("artist") ?: "uMusic"
                        val kind = call.argument<String>("kind") ?: "ringtone"

                        worker.execute {
                            try {
                                val created = trimAndExportAudio(
                                    path = path,
                                    songId = songId,
                                    startMs = startMs,
                                    endMs = endMs,
                                    fadeInMs = fadeInMs,
                                    fadeOutMs = fadeOutMs,
                                    title = title,
                                    artist = artist,
                                    kind = kind
                                )
                                runOnUiThread { result.success(created) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("TRIM_FAILED", e.message, null)
                                }
                            }
                        }
                    }
                    "canWriteSettings" -> {
                        result.success(Settings.System.canWrite(this))
                    }
                    "openWriteSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_WRITE_SETTINGS,
                            Uri.parse("package:$packageName")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "setRingtone" -> {
                        val uriStr = call.argument<String>("uri")
                        val kind = call.argument<String>("kind") ?: "ringtone"
                        if (uriStr.isNullOrBlank()) {
                            result.error("BAD_ARGS", "Falta la URI del tono", null)
                        } else if (!Settings.System.canWrite(this)) {
                            result.success(false)
                        } else {
                            try {
                                val type = when (kind) {
                                    "notification" -> RingtoneManager.TYPE_NOTIFICATION
                                    "alarm" -> RingtoneManager.TYPE_ALARM
                                    else -> RingtoneManager.TYPE_RINGTONE
                                }
                                RingtoneManager.setActualDefaultRingtoneUri(
                                    this,
                                    type,
                                    Uri.parse(uriStr)
                                )
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("RINGTONE_FAILED", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun openExtractor(path: String?, songId: Long?): MediaExtractor {
        val extractor = MediaExtractor()
        if (!path.isNullOrBlank() && File(path).canRead()) {
            extractor.setDataSource(path)
            return extractor
        }
        if (songId != null) {
            val uri = ContentUris.withAppendedId(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                songId
            )
            extractor.setDataSource(applicationContext, uri, null)
            return extractor
        }
        throw IllegalArgumentException("No se pudo abrir el archivo de audio")
    }

    private fun findAudioTrack(extractor: MediaExtractor): Pair<Int, MediaFormat> {
        for (i in 0 until extractor.trackCount) {
            val format = extractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
            if (mime.startsWith("audio/")) {
                return i to format
            }
        }
        throw IllegalStateException("El archivo no contiene pista de audio")
    }

    private fun extractWaveformPeaks(
        path: String?,
        songId: Long?,
        samples: Int
    ): List<Double> {
        val extractor = openExtractor(path, songId)
        var codec: MediaCodec? = null
        try {
            val (trackIndex, format) = findAudioTrack(extractor)
            extractor.selectTrack(trackIndex)

            val mime = format.getString(MediaFormat.KEY_MIME)
                ?: return List(samples) { 0.45 }
            val durationUs = if (format.containsKey(MediaFormat.KEY_DURATION)) {
                format.getLong(MediaFormat.KEY_DURATION)
            } else {
                0L
            }
            if (durationUs <= 0L) return List(samples) { 0.45 }

            codec = MediaCodec.createDecoderByType(mime).apply {
                configure(format, null, null, 0)
                start()
            }

            val rawPeaks = DoubleArray(samples)
            val bufferInfo = MediaCodec.BufferInfo()

            for (i in 0 until samples) {
                val targetUs = (durationUs * i) / samples
                extractor.seekTo(targetUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                codec.flush()

                var localPeak = 0.0
                var framesFed = 0
                var framesRead = 0

                while (framesRead < 3 && framesFed < 5) {
                    val inIdx = codec.dequeueInputBuffer(4000)
                    if (inIdx >= 0) {
                        val inBuf = codec.getInputBuffer(inIdx)
                        if (inBuf != null) {
                            val size = extractor.readSampleData(inBuf, 0)
                            if (size < 0) {
                                codec.queueInputBuffer(
                                    inIdx,
                                    0,
                                    0,
                                    0L,
                                    MediaCodec.BUFFER_FLAG_END_OF_STREAM
                                )
                                framesFed = 5
                            } else {
                                codec.queueInputBuffer(
                                    inIdx,
                                    0,
                                    size,
                                    extractor.sampleTime,
                                    0
                                )
                                extractor.advance()
                                framesFed++
                            }
                        }
                    }

                    val outIdx = codec.dequeueOutputBuffer(bufferInfo, 4000)
                    if (outIdx >= 0) {
                        val outBuf = codec.getOutputBuffer(outIdx)
                        if (outBuf != null && bufferInfo.size > 0) {
                            outBuf.position(bufferInfo.offset)
                            outBuf.limit(bufferInfo.offset + bufferInfo.size)
                            val shorts = outBuf.order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
                            var sumSq = 0.0
                            val count = shorts.remaining()
                            var step = 1
                            if (count > 512) step = count / 512
                            var sampled = 0
                            var idx = 0
                            while (idx < count) {
                                val v = abs(shorts.get(idx).toInt()) / 32768.0
                                sumSq += v * v
                                sampled++
                                idx += step
                            }
                            if (sampled > 0) {
                                val rms = sqrt(sumSq / sampled)
                                if (rms > localPeak) localPeak = rms
                            }
                        }
                        codec.releaseOutputBuffer(outIdx, false)
                        framesRead++
                    } else if (outIdx == MediaCodec.INFO_TRY_AGAIN_LATER && framesFed >= 3) {
                        break
                    }
                }
                rawPeaks[i] = localPeak
            }

            val maxPeak = rawPeaks.maxOrNull() ?: 0.0
            if (maxPeak <= 0.0001) {
                return List(samples) { 0.45 }
            }

            return rawPeaks.map { value ->
                val normalized = (value / maxPeak).coerceIn(0.0, 1.0)
                (0.14 + 0.86 * sqrt(normalized)).coerceIn(0.14, 1.0)
            }
        } finally {
            try {
                codec?.stop()
                codec?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun trimAndExportAudio(
        path: String?,
        songId: Long?,
        startMs: Long,
        endMs: Long,
        fadeInMs: Long,
        fadeOutMs: Long,
        title: String,
        artist: String,
        kind: String
    ): Map<String, String> {
        val safeStartUs = max(0L, startMs) * 1000L
        val safeEndUs = max(safeStartUs + 500_000L, endMs * 1000L)
        val hasFade = fadeInMs > 0L || fadeOutMs > 0L

        val tempOut = File(cacheDir, "trim_${System.currentTimeMillis()}.m4a")
        var outputMime = "audio/mp4"
        var extension = "m4a"

        val probe = openExtractor(path, songId)
        val (_, format) = try {
            findAudioTrack(probe)
        } finally {
            probe.release()
        }
        val sourceMime = format.getString(MediaFormat.KEY_MIME) ?: ""

        val useDirectCopy = !hasFade && (
            sourceMime == MediaFormat.MIMETYPE_AUDIO_AAC ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                    (sourceMime == MediaFormat.MIMETYPE_AUDIO_OPUS ||
                        sourceMime == MediaFormat.MIMETYPE_AUDIO_VORBIS))
            )

        val workingFile = if (useDirectCopy) {
            val isOgg = sourceMime != MediaFormat.MIMETYPE_AUDIO_AAC
            extension = if (isOgg) "ogg" else "m4a"
            outputMime = if (isOgg) "audio/ogg" else "audio/mp4"
            val target = File(cacheDir, "trim_${System.currentTimeMillis()}.$extension")
            directMuxTrim(
                path = path,
                songId = songId,
                startUs = safeStartUs,
                endUs = safeEndUs,
                outFile = target,
                muxFormat = if (isOgg && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    MediaMuxer.OutputFormat.MUXER_OUTPUT_OGG
                } else {
                    MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4
                }
            )
            target
        } else {
            transcodeToAacTrim(
                path = path,
                songId = songId,
                startUs = safeStartUs,
                endUs = safeEndUs,
                fadeInUs = max(0L, fadeInMs) * 1000L,
                fadeOutUs = max(0L, fadeOutMs) * 1000L,
                outFile = tempOut
            )
            tempOut
        }

        try {
            return publishToMediaStore(
                sourceFile = workingFile,
                title = title,
                artist = artist,
                kind = kind,
                mimeType = outputMime,
                extension = extension
            )
        } finally {
            if (workingFile.exists()) workingFile.delete()
        }
    }

    private fun directMuxTrim(
        path: String?,
        songId: Long?,
        startUs: Long,
        endUs: Long,
        outFile: File,
        muxFormat: Int
    ) {
        val extractor = openExtractor(path, songId)
        var muxer: MediaMuxer? = null
        var started = false
        try {
            val (trackIndex, format) = findAudioTrack(extractor)
            extractor.selectTrack(trackIndex)
            extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            muxer = MediaMuxer(outFile.absolutePath, muxFormat)
            val dstTrack = muxer.addTrack(format)
            muxer.start()
            started = true

            val maxInput = if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                max(65536, format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE))
            } else {
                262144
            }
            val buffer = ByteBuffer.allocate(maxInput)
            val info = MediaCodec.BufferInfo()
            var basePts = -1L

            while (true) {
                val sampleSize = extractor.readSampleData(buffer, 0)
                if (sampleSize < 0) break
                val pts = extractor.sampleTime
                if (pts > endUs) break
                if (pts >= startUs) {
                    if (basePts < 0L) basePts = pts
                    info.offset = 0
                    info.size = sampleSize
                    info.presentationTimeUs = max(0L, pts - basePts)
                    @Suppress("WrongConstant")
                    info.flags = extractor.sampleFlags
                    muxer.writeSampleData(dstTrack, buffer, info)
                }
                extractor.advance()
            }
        } finally {
            if (started) {
                try {
                    muxer?.stop()
                } catch (_: Exception) {
                }
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun transcodeToAacTrim(
        path: String?,
        songId: Long?,
        startUs: Long,
        endUs: Long,
        fadeInUs: Long,
        fadeOutUs: Long,
        outFile: File
    ) {
        val extractor = openExtractor(path, songId)
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        var muxTrack = -1

        try {
            val (trackIndex, inFormat) = findAudioTrack(extractor)
            extractor.selectTrack(trackIndex)
            extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            val inMime = inFormat.getString(MediaFormat.KEY_MIME)
                ?: throw IllegalStateException("Formato de audio desconocido")
            var sampleRate = if (inFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                inFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            } else {
                44100
            }
            var channels = if (inFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                inFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else {
                2
            }

            decoder = MediaCodec.createDecoderByType(inMime).apply {
                configure(inFormat, null, null, 0)
                start()
            }

            fun ensureEncoder(): MediaCodec {
                encoder?.let { return it }
                val encFormat = MediaFormat.createAudioFormat(
                    MediaFormat.MIMETYPE_AUDIO_AAC,
                    sampleRate,
                    channels
                ).apply {
                    setInteger(
                        MediaFormat.KEY_AAC_PROFILE,
                        MediaCodecInfo.CodecProfileLevel.AACObjectLC
                    )
                    setInteger(MediaFormat.KEY_BIT_RATE, 192_000)
                    setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 32768)
                }
                val created = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
                    configure(encFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                    start()
                }
                encoder = created
                return created
            }

            muxer = MediaMuxer(outFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

            val decInfo = MediaCodec.BufferInfo()
            val encInfo = MediaCodec.BufferInfo()
            var extractorDone = false
            var decoderDone = false
            var encoderInputDone = false
            var encoderDone = false
            var basePts = -1L

            fun drainEncoder(endOfStream: Boolean) {
                val enc = encoder ?: return
                if (endOfStream && !encoderInputDone) {
                    val inIdx = enc.dequeueInputBuffer(10_000)
                    if (inIdx >= 0) {
                        enc.queueInputBuffer(
                            inIdx,
                            0,
                            0,
                            0L,
                            MediaCodec.BUFFER_FLAG_END_OF_STREAM
                        )
                        encoderInputDone = true
                    }
                }
                while (true) {
                    val outIdx = enc.dequeueOutputBuffer(encInfo, 2000)
                    if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (!muxerStarted) {
                            muxTrack = muxer!!.addTrack(enc.outputFormat)
                            muxer!!.start()
                            muxerStarted = true
                        }
                    } else if (outIdx >= 0) {
                        val outBuf = enc.getOutputBuffer(outIdx)
                        val isConfig = (encInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0
                        if (outBuf != null && encInfo.size > 0 && !isConfig && muxerStarted) {
                            outBuf.position(encInfo.offset)
                            outBuf.limit(encInfo.offset + encInfo.size)
                            muxer!!.writeSampleData(muxTrack, outBuf, encInfo)
                        }
                        enc.releaseOutputBuffer(outIdx, false)
                        if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            encoderDone = true
                            break
                        }
                    } else {
                        break
                    }
                }
            }

            while (!encoderDone) {
                if (!extractorDone) {
                    val inIdx = decoder.dequeueInputBuffer(5000)
                    if (inIdx >= 0) {
                        val inBuf = decoder.getInputBuffer(inIdx)!!
                        val size = extractor.readSampleData(inBuf, 0)
                        val pts = extractor.sampleTime
                        if (size < 0 || pts > endUs + 250_000L) {
                            decoder.queueInputBuffer(
                                inIdx,
                                0,
                                0,
                                0L,
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM
                            )
                            extractorDone = true
                        } else {
                            decoder.queueInputBuffer(inIdx, 0, size, pts, 0)
                            extractor.advance()
                        }
                    }
                }

                if (!decoderDone) {
                    val outIdx = decoder.dequeueOutputBuffer(decInfo, 5000)
                    if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val outFmt = decoder.outputFormat
                        if (outFmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                            sampleRate = outFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        }
                        if (outFmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                            channels = outFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        }
                    } else if (outIdx >= 0) {
                        val outBuf = decoder.getOutputBuffer(outIdx)
                        val pts = decInfo.presentationTimeUs
                        if (outBuf != null && decInfo.size > 0 && pts >= startUs && pts <= endUs) {
                            if (basePts < 0L) basePts = pts
                            val enc = ensureEncoder()
                            outBuf.position(decInfo.offset)
                            outBuf.limit(decInfo.offset + decInfo.size)

                            val pcmBytes = ByteArray(outBuf.remaining())
                            outBuf.get(pcmBytes)

                            val relStartUs = max(0L, pts - basePts)
                            val clipTotalUs = max(1L, endUs - basePts)
                            var effFadeInUs = fadeInUs
                            var effFadeOutUs = fadeOutUs
                            val sumFades = effFadeInUs + effFadeOutUs
                            if (sumFades > clipTotalUs && sumFades > 0L) {
                                val ratio = clipTotalUs.toDouble() / sumFades.toDouble()
                                effFadeInUs = (effFadeInUs * ratio).toLong()
                                effFadeOutUs = (effFadeOutUs * ratio).toLong()
                            }

                            if (effFadeInUs > 0L || effFadeOutUs > 0L) {
                                val shortBuf = ByteBuffer.wrap(pcmBytes)
                                    .order(ByteOrder.LITTLE_ENDIAN)
                                    .asShortBuffer()
                                val ch = max(1, channels)
                                val totalFrames = shortBuf.limit() / ch
                                val safeRate = max(1, sampleRate)

                                for (frame in 0 until totalFrames) {
                                    val frameOffsetUs = (frame.toLong() * 1_000_000L) / safeRate
                                    val posUs = relStartUs + frameOffsetUs
                                    var gain = 1.0

                                    if (effFadeInUs > 0L && posUs < effFadeInUs) {
                                        val t = (posUs.toDouble() / effFadeInUs.toDouble())
                                            .coerceIn(0.0, 1.0)
                                        val s = sin(t * PI * 0.5)
                                        gain *= s * s
                                    }

                                    val remUs = clipTotalUs - posUs
                                    if (effFadeOutUs > 0L && remUs < effFadeOutUs) {
                                        val t = (remUs.toDouble() / effFadeOutUs.toDouble())
                                            .coerceIn(0.0, 1.0)
                                        val s = sin(t * PI * 0.5)
                                        gain *= s * s
                                    }

                                    if (gain < 0.9999) {
                                        val baseIdx = frame * ch
                                        for (cIdx in 0 until ch) {
                                            val orig = shortBuf.get(baseIdx + cIdx).toInt()
                                            val scaled = (orig * gain)
                                                .toInt()
                                                .coerceIn(-32768, 32767)
                                            shortBuf.put(baseIdx + cIdx, scaled.toShort())
                                        }
                                    }
                                }
                            }

                            val bytesPerFrame = max(2, channels * 2)
                            var offsetBytes = 0
                            while (offsetBytes < pcmBytes.size) {
                                val encInIdx = enc.dequeueInputBuffer(10_000)
                                if (encInIdx >= 0) {
                                    val encInBuf = enc.getInputBuffer(encInIdx)!!
                                    encInBuf.clear()
                                    val chunk = min(pcmBytes.size - offsetBytes, encInBuf.remaining())
                                    encInBuf.put(pcmBytes, offsetBytes, chunk)

                                    val chunkPts = relStartUs +
                                        ((offsetBytes / bytesPerFrame) * 1_000_000L) / max(1, sampleRate)
                                    enc.queueInputBuffer(encInIdx, 0, chunk, chunkPts, 0)
                                    offsetBytes += chunk
                                    drainEncoder(false)
                                } else {
                                    drainEncoder(false)
                                }
                            }
                        }
                        decoder.releaseOutputBuffer(outIdx, false)
                        if ((decInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0 || pts > endUs) {
                            decoderDone = true
                            ensureEncoder()
                            drainEncoder(true)
                        }
                    }
                } else {
                    drainEncoder(true)
                }
            }
        } finally {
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
            try {
                encoder?.stop()
                encoder?.release()
            } catch (_: Exception) {
            }
            try {
                decoder?.stop()
                decoder?.release()
            } catch (_: Exception) {
            }
            try {
                extractor.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun publishToMediaStore(
        sourceFile: File,
        title: String,
        artist: String,
        kind: String,
        mimeType: String,
        extension: String
    ): Map<String, String> {
        val cleanTitle = title.trim().ifEmpty { "Recorte uMusic" }
        val safeFileName = cleanTitle
            .replace(Regex("[\\\\/:*?\"<>|]"), "_")
            .take(64) + ".$extension"

        val relativeDir = when (kind) {
            "notification" -> Environment.DIRECTORY_NOTIFICATIONS
            "alarm" -> Environment.DIRECTORY_ALARMS
            "music" -> "${Environment.DIRECTORY_MUSIC}/uMusic"
            else -> Environment.DIRECTORY_RINGTONES
        }

        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, safeFileName)
            put(MediaStore.Audio.Media.TITLE, cleanTitle)
            put(MediaStore.Audio.Media.ARTIST, artist)
            put(MediaStore.Audio.Media.MIME_TYPE, mimeType)
            put(MediaStore.Audio.Media.IS_RINGTONE, kind == "ringtone")
            put(MediaStore.Audio.Media.IS_NOTIFICATION, kind == "notification")
            put(MediaStore.Audio.Media.IS_ALARM, kind == "alarm")
            put(MediaStore.Audio.Media.IS_MUSIC, kind == "music")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Audio.Media.RELATIVE_PATH, relativeDir)
                put(MediaStore.Audio.Media.IS_PENDING, 1)
            } else {
                @Suppress("DEPRECATION")
                val baseDir = Environment.getExternalStoragePublicDirectory(
                    when (kind) {
                        "notification" -> Environment.DIRECTORY_NOTIFICATIONS
                        "alarm" -> Environment.DIRECTORY_ALARMS
                        "music" -> Environment.DIRECTORY_MUSIC
                        else -> Environment.DIRECTORY_RINGTONES
                    }
                )
                val targetDir = if (kind == "music") File(baseDir, "uMusic") else baseDir
                targetDir.mkdirs()
                val destFile = File(targetDir, safeFileName)
                put(MediaStore.Audio.Media.DATA, destFile.absolutePath)
            }
        }

        val collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val insertedUri = contentResolver.insert(collection, values)
            ?: throw IllegalStateException("No se pudo registrar el archivo en MediaStore")

        var pfd: ParcelFileDescriptor? = null
        try {
            pfd = contentResolver.openFileDescriptor(insertedUri, "w")
                ?: throw IllegalStateException("No se pudo abrir destino de escritura")
            FileOutputStream(pfd.fileDescriptor).use { out ->
                sourceFile.inputStream().use { input ->
                    input.copyTo(out)
                }
            }
        } finally {
            try {
                pfd?.close()
            } catch (_: Exception) {
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val done = ContentValues().apply {
                put(MediaStore.Audio.Media.IS_PENDING, 0)
            }
            contentResolver.update(insertedUri, done, null, null)
        } else {
            @Suppress("DEPRECATION")
            val legacyPath = values.getAsString(MediaStore.Audio.Media.DATA)
            if (!legacyPath.isNullOrBlank()) {
                MediaScannerConnection.scanFile(
                    applicationContext,
                    arrayOf(legacyPath),
                    arrayOf(mimeType),
                    null
                )
            }
        }

        return mapOf(
            "uri" to insertedUri.toString(),
            "fileName" to safeFileName,
            "folder" to relativeDir
        )
    }

    private fun deleteAudio(id: Long, result: MethodChannel.Result) {
        deleteAudios(listOf(id), result)
    }

    private fun deleteAudios(ids: List<Long>, result: MethodChannel.Result) {
        val uniqueIds = ids.distinct()
        if (uniqueIds.isEmpty()) {
            result.success(false)
            return
        }
        val uris = uniqueIds.map { id ->
            ContentUris.withAppendedId(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                id
            )
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val request = try {
                MediaStore.createDeleteRequest(contentResolver, uris)
            } catch (e: Exception) {
                result.error("DELETE_FAILED", e.message, null)
                return
            }
            pendingDelete?.success(false)
            pendingDelete = result
            try {
                startIntentSenderForResult(
                    request.intentSender,
                    deleteRequestCode,
                    null,
                    0,
                    0,
                    0
                )
            } catch (e: Exception) {
                pendingDelete = null
                result.error("DELETE_FAILED", e.message, null)
            }
        } else {
            worker.execute {
                try {
                    var deletedAny = false
                    for (uri in uris) {
                        if (contentResolver.delete(uri, null, null) > 0) {
                            deletedAny = true
                        }
                    }
                    runOnUiThread { result.success(deletedAny) }
                } catch (e: Exception) {
                    runOnUiThread {
                        result.error("DELETE_FAILED", e.message, null)
                    }
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == deleteRequestCode) {
            pendingDelete?.success(resultCode == Activity.RESULT_OK)
            pendingDelete = null
            return
        }
        if (requestCode == pickM3uRequestCode) {
            handlePickM3uResult(resultCode, data)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun pickM3uFile(result: MethodChannel.Result) {
        try {
            pendingPickM3u?.success(null)
            pendingPickM3u = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                // Algunos gestores de archivos no asignan audio/x-mpegurl a .m3u/.m3u8.
                type = "*/*"
            }
            startActivityForResult(intent, pickM3uRequestCode)
        } catch (e: Exception) {
            pendingPickM3u = null
            result.error("PICK_M3U_FAILED", e.message, null)
        }
    }

    private fun handlePickM3uResult(resultCode: Int, data: Intent?) {
        val callback = pendingPickM3u
        pendingPickM3u = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || callback == null) {
            callback?.success(null)
            return
        }

        worker.execute {
            try {
                val displayName = resolveDisplayName(uri) ?: "playlist.m3u"
                val maxBytes = 5 * 1024 * 1024 // 5 MB
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val out = ByteArrayOutputStream()
                    val buf = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val read = input.read(buf)
                        if (read < 0) break
                        total += read
                        if (total > maxBytes) {
                            throw IllegalStateException(
                                "El archivo es demasiado grande para ser una playlist M3U"
                            )
                        }
                        out.write(buf, 0, read)
                    }
                    out.toByteArray()
                } ?: throw IllegalStateException("No se pudo leer el archivo seleccionado")

                runOnUiThread {
                    callback.success(
                        mapOf(
                            "name" to displayName,
                            "bytes" to bytes
                        )
                    )
                }
            } catch (e: Exception) {
                runOnUiThread {
                    callback.error("READ_M3U_FAILED", e.message, null)
                }
            }
        }
    }

    private fun resolveDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx) else null
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
    }
}