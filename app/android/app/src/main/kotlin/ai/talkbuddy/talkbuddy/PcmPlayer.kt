package ai.talkbuddy.talkbuddy

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

class PcmPlayer(context: Context, private val channel: MethodChannel) {
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val activeGen = AtomicInteger(0)
    private val lock = Any()

    private var track: AudioTrack? = null
    private var sampleRate: Int = 24000
    private var trackBufferSize: Int = 0
    private var writtenFrames: Long = 0
    private var maxPlayedFrames: Long = 0

    fun setCallAudio(active: Boolean) {
        if (active) {
            enableSpeakerRoute()
        } else {
            clearSpeakerRoute()
        }
    }

    fun start(rate: Int, generation: Int) {
        activeGen.set(generation)
        executor.execute {
            if (activeGen.get() != generation) return@execute
            enableSpeakerRoute()
            synchronized(lock) {
                releaseLocked()
                sampleRate = rate
                writtenFrames = 0
                maxPlayedFrames = 0
                val minBuf = AudioTrack.getMinBufferSize(
                    rate,
                    AudioFormat.CHANNEL_OUT_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                )
                val bufferSize = maxOf(minBuf * 2, rate * 2 / 5)
                trackBufferSize = bufferSize
                val audioTrack = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build(),
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setSampleRate(rate)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build(),
                    )
                    .setBufferSizeInBytes(bufferSize)
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .build()
                audioTrack.play()
                track = audioTrack
            }
        }
    }

    fun write(bytes: ByteArray, generation: Int) {
        executor.execute {
            if (activeGen.get() != generation) return@execute
            val audioTrack = synchronized(lock) { track } ?: return@execute
            var offset = 0
            while (offset < bytes.size && activeGen.get() == generation) {
                val written = try {
                    audioTrack.write(bytes, offset, bytes.size - offset, AudioTrack.WRITE_BLOCKING)
                } catch (_: IllegalStateException) {
                    return@execute
                }
                if (written <= 0) return@execute
                offset += written
                val head = readHead(audioTrack)
                synchronized(lock) {
                    if (activeGen.get() == generation) {
                        writtenFrames += written / 2
                        if (head > maxPlayedFrames) maxPlayedFrames = head
                    }
                }
            }
        }
    }

    fun finish(generation: Int) {
        executor.execute {
            if (activeGen.get() != generation) return@execute
            val audioTrack = synchronized(lock) { track }
            val totalFrames = synchronized(lock) { writtenFrames }
            val rate = synchronized(lock) { sampleRate }
            val bufBytes = synchronized(lock) { trackBufferSize }
            if (audioTrack != null && totalFrames > 0) {
                val totalBytes = totalFrames * 2L
                if (totalBytes < bufBytes) {
                    val pad = ByteArray((bufBytes - totalBytes).toInt())
                    try {
                        audioTrack.write(pad, 0, pad.size, AudioTrack.WRITE_BLOCKING)
                    } catch (_: IllegalStateException) {
                    }
                }
                val startWait = System.currentTimeMillis()
                val initialPlayed = maxOf(synchronized(lock) { maxPlayedFrames }, readHead(audioTrack))
                val remainingMs = ((totalFrames - initialPlayed).coerceAtLeast(0L) * 1000L) / rate
                val maxWaitMs = remainingMs + 1500L
                var lastHead = initialPlayed
                var stalledSince = startWait
                while (activeGen.get() == generation) {
                    val head = readHead(audioTrack)
                    val now = System.currentTimeMillis()
                    synchronized(lock) {
                        if (activeGen.get() == generation && head > maxPlayedFrames) {
                            maxPlayedFrames = head
                        }
                    }
                    if (head >= totalFrames) break
                    if (head > lastHead) {
                        lastHead = head
                        stalledSince = now
                    } else if (now - stalledSince >= 300L && now - startWait >= remainingMs + 200L) {
                        break
                    }
                    if (now - startWait > maxWaitMs) break
                    try {
                        Thread.sleep(25)
                    } catch (_: InterruptedException) {
                        break
                    }
                }
            }
            if (activeGen.get() == generation) {
                synchronized(lock) {
                    if (activeGen.get() == generation) {
                        maxPlayedFrames = maxOf(maxPlayedFrames, totalFrames)
                        releaseLocked()
                    }
                }
                mainHandler.post {
                    channel.invokeMethod("onComplete", generation)
                }
            }
        }
    }

    fun stop(): Long {
        activeGen.incrementAndGet()
        val oldTrack: AudioTrack?
        val playedBytes: Long
        synchronized(lock) {
            oldTrack = track
            track = null
            val currentHead = if (oldTrack != null) readHead(oldTrack) else 0L
            val playedFrames = maxOf(maxPlayedFrames, currentHead)
            playedBytes = playedFrames * 2L
            if (oldTrack != null) {
                try {
                    oldTrack.pause()
                    oldTrack.flush()
                    oldTrack.stop()
                } catch (_: IllegalStateException) {
                }
            }
        }
        if (oldTrack != null && !executor.isShutdown) {
            executor.execute {
                try {
                    oldTrack.release()
                } catch (_: IllegalStateException) {
                }
            }
        }
        return playedBytes
    }

    private fun readHead(audioTrack: AudioTrack): Long {
        return try {
            audioTrack.playbackHeadPosition.toLong() and 0xFFFFFFFFL
        } catch (_: IllegalStateException) {
            0L
        }
    }

    fun dispose() {
        stop()
        clearSpeakerRoute()
        executor.shutdown()
    }

    private fun enableSpeakerRoute() {
        if (audioManager.mode != AudioManager.MODE_IN_COMMUNICATION) {
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val devices = audioManager.availableCommunicationDevices
            val hasExternalHeadset = devices.any {
                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                    it.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                    it.type == AudioDeviceInfo.TYPE_HEARING_AID
            }
            if (!hasExternalHeadset) {
                val speaker = devices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                if (speaker != null && audioManager.communicationDevice?.id != speaker.id) {
                    audioManager.setCommunicationDevice(speaker)
                }
            }
        } else {
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = true
        }
    }

    private fun clearSpeakerRoute() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audioManager.clearCommunicationDevice()
        } else {
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = false
        }
        if (audioManager.mode == AudioManager.MODE_IN_COMMUNICATION) {
            audioManager.mode = AudioManager.MODE_NORMAL
        }
    }

    private fun releaseLocked() {
        val current = track ?: return
        track = null
        try {
            current.pause()
            current.flush()
            current.stop()
        } catch (_: IllegalStateException) {
        }
        try {
            current.release()
        } catch (_: IllegalStateException) {
        }
    }
}
