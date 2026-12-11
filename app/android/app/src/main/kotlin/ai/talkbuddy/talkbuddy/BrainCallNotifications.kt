package ai.talkbuddy.talkbuddy

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import androidx.core.app.Person

object BrainCallNotifications {
    const val CHANNEL_CALLS = "brain_incoming_calls"
    const val CHANNEL_UPDATES = "brain_updates"
    const val NOTIFICATION_CALL_ID = 4101
    const val NOTIFICATION_UPDATE_ID = 4102

    const val ACTION_ANSWER_CALL = "ai.talkbuddy.talkbuddy.ACTION_ANSWER_BRAIN_CALL"
    const val ACTION_RING_CALL = "ai.talkbuddy.talkbuddy.ACTION_RING_BRAIN_CALL"
    const val ACTION_DECLINE_CALL = "ai.talkbuddy.talkbuddy.ACTION_DECLINE_BRAIN_CALL"
    const val EXTRA_CALL_ID = "brain_call_id"
    const val EXTRA_REASON = "brain_reason"
    const val EXTRA_EVENT = "brain_event"
    const val EXTRA_AUTO_ANSWER = "brain_auto_answer"

    private const val PREFS = "brain_call_state"
    private const val KEY_PENDING_CALL_ID = "pending_call_id"
    private const val KEY_PENDING_REASON = "pending_reason"
    private const val KEY_PENDING_EVENT = "pending_event"
    private const val KEY_PENDING_AUTO_ANSWER = "pending_auto_answer"
    private const val KEY_DECLINED_CALL_ID = "declined_call_id"

    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeRingtone: Ringtone? = null
    private var autoStopRunnable: Runnable? = null

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        val calls = NotificationChannel(CHANNEL_CALLS, "Cerebro Calls", NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }
        val updates = NotificationChannel(CHANNEL_UPDATES, "Cerebro Build Updates", NotificationManager.IMPORTANCE_DEFAULT)
        nm.createNotificationChannel(calls)
        nm.createNotificationChannel(updates)
    }

    fun showIncomingCall(
        context: Context,
        callId: String,
        appName: String,
        reason: String,
        event: String,
        expiresAtMs: Long,
    ) {
        ensureChannels(context)
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        val caller = Person.Builder()
            .setName("Cerebro · $appName")
            .setImportant(true)
            .build()

        val answerIntent = Intent(context, MainActivity::class.java).apply {
            action = ACTION_ANSWER_CALL
            putExtra(EXTRA_CALL_ID, callId)
            putExtra(EXTRA_REASON, reason)
            putExtra(EXTRA_EVENT, event)
            putExtra(EXTRA_AUTO_ANSWER, true)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val answerPending = PendingIntent.getActivity(
            context,
            101,
            answerIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val ringIntent = Intent(context, MainActivity::class.java).apply {
            action = ACTION_RING_CALL
            putExtra(EXTRA_CALL_ID, callId)
            putExtra(EXTRA_REASON, reason)
            putExtra(EXTRA_EVENT, event)
            putExtra(EXTRA_AUTO_ANSWER, false)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val ringPending = PendingIntent.getActivity(
            context,
            104,
            ringIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val declineIntent = Intent(context, BrainCallActionReceiver::class.java).apply {
            action = ACTION_DECLINE_CALL
            putExtra(EXTRA_CALL_ID, callId)
        }
        val declinePending = PendingIntent.getBroadcast(
            context,
            102,
            declineIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val timeoutMs = (expiresAtMs - System.currentTimeMillis()).coerceIn(15_000L, 65_000L)
        val notification = NotificationCompat.Builder(context, CHANNEL_CALLS)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Cerebro · $appName")
            .setContentText(reason.ifBlank { "Incoming voice update" })
            .setStyle(NotificationCompat.CallStyle.forIncomingCall(caller, declinePending, answerPending))
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(true)
            .setFullScreenIntent(ringPending, true)
            .setContentIntent(ringPending)
            .setTimeoutAfter(timeoutMs)
            .build()

        nm.notify(NOTIFICATION_CALL_ID, notification)
        startRinger(context, timeoutMs)
    }

    fun showBuildReady(context: Context, appName: String, reason: String) {
        ensureChannels(context)
        val nm = context.getSystemService(NotificationManager::class.java) ?: return
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val contentPending = PendingIntent.getActivity(
            context,
            103,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_UPDATES)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("$appName update ready")
            .setContentText(reason.ifBlank { "New APK build is ready to download." })
            .setAutoCancel(true)
            .setContentIntent(contentPending)
            .build()
        nm.notify(NOTIFICATION_UPDATE_ID, notification)
    }

    fun cancelIncomingNotification(context: Context) {
        stopRinger(context)
        context.getSystemService(NotificationManager::class.java)?.cancel(NOTIFICATION_CALL_ID)
    }

    fun startRinger(context: Context, durationMs: Long) {
        mainHandler.post {
            stopRingerInternal(context)
            val audioManager = context.getSystemService(AudioManager::class.java)
            val ringerMode = audioManager?.ringerMode ?: AudioManager.RINGER_MODE_NORMAL
            if (ringerMode == AudioManager.RINGER_MODE_NORMAL) {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                val ringtone = RingtoneManager.getRingtone(context.applicationContext, uri)
                if (ringtone != null) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        ringtone.isLooping = true
                    }
                    ringtone.audioAttributes = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    ringtone.play()
                    activeRingtone = ringtone
                }
            }
            if (ringerMode != AudioManager.RINGER_MODE_SILENT) {
                startVibration(context)
            }
            val stop = Runnable { stopRingerInternal(context) }
            autoStopRunnable = stop
            mainHandler.postDelayed(stop, durationMs)
        }
    }

    fun stopRinger(context: Context) {
        mainHandler.post { stopRingerInternal(context) }
    }

    private fun stopRingerInternal(context: Context) {
        autoStopRunnable?.let { mainHandler.removeCallbacks(it) }
        autoStopRunnable = null
        try {
            activeRingtone?.stop()
        } catch (_: Exception) {
        }
        activeRingtone = null
        stopVibration(context)
    }

    private fun startVibration(context: Context) {
        val vibrator = getVibrator(context) ?: return
        val pattern = longArrayOf(0, 700, 900)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(pattern, 0)
        }
    }

    private fun stopVibration(context: Context) {
        try {
            getVibrator(context)?.cancel()
        } catch (_: Exception) {
        }
    }

    private fun getVibrator(context: Context): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    fun savePendingCall(context: Context, callId: String, reason: String, event: String, autoAnswer: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_PENDING_CALL_ID, callId)
            .putString(KEY_PENDING_REASON, reason)
            .putString(KEY_PENDING_EVENT, event)
            .putBoolean(KEY_PENDING_AUTO_ANSWER, autoAnswer)
            .apply()
    }

    fun consumePendingCall(context: Context): Map<String, Any>? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val callId = prefs.getString(KEY_PENDING_CALL_ID, null) ?: return null
        val reason = prefs.getString(KEY_PENDING_REASON, "") ?: ""
        val event = prefs.getString(KEY_PENDING_EVENT, "update") ?: "update"
        val autoAnswer = prefs.getBoolean(KEY_PENDING_AUTO_ANSWER, false)
        prefs.edit()
            .remove(KEY_PENDING_CALL_ID)
            .remove(KEY_PENDING_REASON)
            .remove(KEY_PENDING_EVENT)
            .remove(KEY_PENDING_AUTO_ANSWER)
            .apply()
        return mapOf("callId" to callId, "reason" to reason, "event" to event, "autoAnswer" to autoAnswer)
    }

    fun saveDeclinedCall(context: Context, callId: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_DECLINED_CALL_ID, callId)
            .apply()
    }

    fun consumeDeclinedCall(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val callId = prefs.getString(KEY_DECLINED_CALL_ID, null) ?: return null
        prefs.edit().remove(KEY_DECLINED_CALL_ID).apply()
        return callId
    }
}
