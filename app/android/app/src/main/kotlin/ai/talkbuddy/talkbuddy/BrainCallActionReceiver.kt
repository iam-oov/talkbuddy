package ai.talkbuddy.talkbuddy

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BrainCallActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != BrainCallNotifications.ACTION_DECLINE_CALL) return
        val callId = intent.getStringExtra(BrainCallNotifications.EXTRA_CALL_ID).orEmpty()
        BrainCallNotifications.cancelIncomingNotification(context)
        if (callId.isNotEmpty()) {
            BrainCallNotifications.saveDeclinedCall(context, callId)
            MainActivity.notifyDeclinedIfRunning(callId)
        }
    }
}
