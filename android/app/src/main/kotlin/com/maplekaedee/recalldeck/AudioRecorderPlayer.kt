package com.maplekaedee.recalldeck

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import androidx.core.content.ContextCompat
import java.io.File
import java.util.UUID

class AudioRecorderPlayer(private val context: Context) {
    private var mediaRecorder: MediaRecorder? = null
    private var activeRecordingFile: File? = null
    private var mediaPlayer: MediaPlayer? = null

    private val cardAudioDir: File
        get() = File(context.filesDir, CARD_AUDIO_DIR_NAME).apply { mkdirs() }

    private val voiceCheckDir: File
        get() = File(context.cacheDir, VOICE_CHECK_DIR_NAME).apply { mkdirs() }

    fun hasMicrophonePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun startRecording(temporary: Boolean): Pair<String, String?> {
        if (!hasMicrophonePermission()) {
            return "permission_denied" to null
        }
        stopPlayback()
        if (mediaRecorder != null) {
            stopRecording()
        }
        val targetDir = if (temporary) voiceCheckDir else cardAudioDir
        val outputFile = File(targetDir, "rec_${System.currentTimeMillis()}_${UUID.randomUUID().toString().take(8)}.m4a")
        val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(context)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }
        return try {
            recorder.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioSamplingRate(SAMPLE_RATE_HZ)
                setAudioEncodingBitRate(BIT_RATE_BPS)
                setOutputFile(outputFile.absolutePath)
                prepare()
                start()
            }
            mediaRecorder = recorder
            activeRecordingFile = outputFile
            "recording" to outputFile.absolutePath
        } catch (e: Exception) {
            try {
                recorder.release()
            } catch (_: Exception) {
            }
            outputFile.delete()
            mediaRecorder = null
            activeRecordingFile = null
            "error:${e.message ?: "Unable to start recording."}" to null
        }
    }

    fun stopRecording(): String? {
        val recorder = mediaRecorder ?: return null
        val outputFile = activeRecordingFile
        mediaRecorder = null
        activeRecordingFile = null
        return try {
            recorder.stop()
            recorder.release()
            if (outputFile != null && outputFile.exists() && outputFile.length() > 0L) {
                outputFile.absolutePath
            } else {
                outputFile?.delete()
                null
            }
        } catch (_: RuntimeException) {
            try {
                recorder.release()
            } catch (_: Exception) {
            }
            outputFile?.delete()
            null
        }
    }

    fun startPlayback(path: String, onCompleted: (String) -> Unit): Boolean {
        stopPlayback()
        if (mediaRecorder != null) {
            stopRecording()
        }
        val file = File(path)
        if (!file.exists() || file.length() <= 0L) {
            return false
        }
        val player = MediaPlayer()
        return try {
            player.apply {
                setDataSource(file.absolutePath)
                setOnCompletionListener {
                    stopPlayback()
                    onCompleted(path)
                }
                setOnErrorListener { _, _, _ ->
                    stopPlayback()
                    onCompleted(path)
                    true
                }
                prepare()
                start()
            }
            mediaPlayer = player
            true
        } catch (_: Exception) {
            try {
                player.release()
            } catch (_: Exception) {
            }
            mediaPlayer = null
            false
        }
    }

    fun stopPlayback() {
        val player = mediaPlayer ?: return
        mediaPlayer = null
        try {
            if (player.isPlaying) {
                player.stop()
            }
        } catch (_: Exception) {
        }
        try {
            player.release()
        } catch (_: Exception) {
        }
    }

    fun deleteAudioFile(path: String): Boolean {
        if (path.isBlank()) {
            return false
        }
        return try {
            val target = File(path).canonicalFile
            val cardRoot = cardAudioDir.canonicalPath
            val tempRoot = voiceCheckDir.canonicalPath
            val allowed = target.path.startsWith("$cardRoot${File.separator}") ||
                target.path.startsWith("$tempRoot${File.separator}")
            if (!allowed) {
                return false
            }
            if (target.exists()) target.delete() else false
        } catch (_: Exception) {
            false
        }
    }

    fun release() {
        stopRecording()
        stopPlayback()
    }

    companion object {
        private const val CARD_AUDIO_DIR_NAME = "card_audio"
        private const val VOICE_CHECK_DIR_NAME = "voice_check"
        private const val SAMPLE_RATE_HZ = 44100
        private const val BIT_RATE_BPS = 96000
    }
}
