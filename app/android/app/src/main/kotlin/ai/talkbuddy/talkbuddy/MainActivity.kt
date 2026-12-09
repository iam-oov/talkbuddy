package ai.talkbuddy.talkbuddy

import android.media.AudioManager
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pcmPlayer: PcmPlayer? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Hands-free conversation: nobody touches the screen, and a sleeping phone mutes the microphone.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "talkbuddy/pcm_player")
        val player = PcmPlayer(applicationContext, channel)
        pcmPlayer = player
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setCallAudio" -> {
                    val active = call.argument<Boolean>("active") ?: false
                    player.setCallAudio(active)
                    volumeControlStream = if (active) {
                        AudioManager.STREAM_VOICE_CALL
                    } else {
                        AudioManager.USE_DEFAULT_STREAM_TYPE
                    }
                    result.success(null)
                }
                "start" -> {
                    val sampleRate = call.argument<Int>("sampleRate") ?: 24000
                    val generation = call.argument<Int>("generation") ?: 0
                    player.start(sampleRate, generation)
                    result.success(null)
                }
                "write" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val generation = call.argument<Int>("generation") ?: 0
                    if (bytes != null) player.write(bytes, generation)
                    result.success(null)
                }
                "finish" -> {
                    val generation = call.argument<Int>("generation") ?: 0
                    player.finish(generation)
                    result.success(null)
                }
                "stop" -> {
                    result.success(player.stop())
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        pcmPlayer?.dispose()
        pcmPlayer = null
        super.onDestroy()
    }
}
