package ai.talkbuddy.talkbuddy

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pcmPlayer: PcmPlayer? = null
    private var pushChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        BrainCallNotifications.ensureChannels(applicationContext)
        handleCallIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleCallIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val audioChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "talkbuddy/pcm_player")
        val player = PcmPlayer(applicationContext, audioChannel)
        pcmPlayer = player
        audioChannel.setMethodCallHandler { call, result ->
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

        val brainPushChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "talkbuddy/brain_push")
        pushChannel = brainPushChannel
        activePushChannel = brainPushChannel
        brainPushChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                7101,
                            )
                        }
                    }
                    result.success(null)
                }
                "initAndGetToken" -> {
                    val projectId = call.argument<String>("projectId").orEmpty()
                    val applicationId = call.argument<String>("applicationId").orEmpty()
                    val apiKey = call.argument<String>("apiKey").orEmpty()
                    val senderId = call.argument<String>("senderId").orEmpty()
                    BrainPushRegistrar.initAndFetchToken(
                        applicationContext,
                        projectId,
                        applicationId,
                        apiKey,
                        senderId,
                    ) { token, err ->
                        runOnUiThread {
                            if (token != null) {
                                result.success(token)
                            } else {
                                result.error("FCM_ERROR", err ?: "fcm_unavailable", null)
                            }
                        }
                    }
                }
                "consumePendingCall" -> {
                    result.success(BrainCallNotifications.consumePendingCall(applicationContext))
                }
                "consumeDeclinedCall" -> {
                    result.success(BrainCallNotifications.consumeDeclinedCall(applicationContext))
                }
                "stopRinger" -> {
                    BrainCallNotifications.cancelIncomingNotification(applicationContext)
                    result.success(null)
                }
                "getAppVersionCode" -> {
                    try {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        result.success(PackageInfoCompat.getLongVersionCode(info).toInt())
                    } catch (_: Exception) {
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun handleCallIntent(intent: Intent?) {
        val action = intent?.action ?: return
        val isAnswer = action == BrainCallNotifications.ACTION_ANSWER_CALL
        val isRing = action == BrainCallNotifications.ACTION_RING_CALL
        if (!isAnswer && !isRing) return
        val callId = intent.getStringExtra(BrainCallNotifications.EXTRA_CALL_ID).orEmpty()
        if (callId.isEmpty()) return
        val reason = intent.getStringExtra(BrainCallNotifications.EXTRA_REASON).orEmpty()
        val event = intent.getStringExtra(BrainCallNotifications.EXTRA_EVENT).orEmpty().ifBlank { "update" }
        val autoAnswer = isAnswer && intent.getBooleanExtra(BrainCallNotifications.EXTRA_AUTO_ANSWER, true)
        if (autoAnswer) {
            BrainCallNotifications.cancelIncomingNotification(applicationContext)
        }
        val payload = mapOf(
            "callId" to callId,
            "reason" to reason,
            "event" to event,
            "autoAnswer" to autoAnswer,
        )
        val channel = pushChannel
        if (channel != null) {
            runOnUiThread { channel.invokeMethod("onIncomingCall", payload) }
        } else {
            BrainCallNotifications.savePendingCall(applicationContext, callId, reason, event, autoAnswer)
        }
    }

    override fun onDestroy() {
        if (activePushChannel === pushChannel) {
            activePushChannel = null
        }
        pushChannel = null
        pcmPlayer?.dispose()
        pcmPlayer = null
        super.onDestroy()
    }

    companion object {
        @Volatile
        private var activePushChannel: MethodChannel? = null
        private val mainHandler = Handler(Looper.getMainLooper())

        fun notifyNewTokenIfRunning(token: String) {
            val ch = activePushChannel ?: return
            mainHandler.post { ch.invokeMethod("onNewFcmToken", token) }
        }

        fun notifyDeclinedIfRunning(callId: String) {
            val ch = activePushChannel ?: return
            mainHandler.post { ch.invokeMethod("onDeclineCall", callId) }
        }
    }
}
