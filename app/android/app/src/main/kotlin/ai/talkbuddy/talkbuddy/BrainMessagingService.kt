package ai.talkbuddy.talkbuddy

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

class BrainMessagingService : FirebaseMessagingService() {
    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        val type = data["type"].orEmpty()
        val appName = data["appName"].orEmpty().ifBlank { "TalkBuddy" }
        val reason = data["reason"].orEmpty()
        if (type == "incoming_call") {
            val callId = data["callId"].orEmpty()
            if (callId.isEmpty()) return
            val event = data["event"].orEmpty().ifBlank { "update" }
            val expiresAt = data["expiresAt"]?.toLongOrNull() ?: (System.currentTimeMillis() + 60_000L)
            BrainCallNotifications.showIncomingCall(applicationContext, callId, appName, reason, event, expiresAt)
            return
        }
        if (type == "build_ready") {
            BrainCallNotifications.showBuildReady(applicationContext, appName, reason)
        }
    }

    override fun onNewToken(token: String) {
        MainActivity.notifyNewTokenIfRunning(token)
    }
}
