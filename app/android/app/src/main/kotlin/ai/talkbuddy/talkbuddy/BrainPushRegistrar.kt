package ai.talkbuddy.talkbuddy

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging

object BrainPushRegistrar {
    fun initAndFetchToken(
        context: Context,
        projectId: String,
        applicationId: String,
        apiKey: String,
        senderId: String,
        onComplete: (String?, String?) -> Unit,
    ) {
        try {
            val existing = FirebaseApp.getApps(context).firstOrNull { it.name == FirebaseApp.DEFAULT_APP_NAME }
            if (existing == null) {
                val options = FirebaseOptions.Builder()
                    .setProjectId(projectId)
                    .setApplicationId(applicationId)
                    .setApiKey(apiKey)
                    .setGcmSenderId(senderId)
                    .build()
                FirebaseApp.initializeApp(context, options)
            }
            FirebaseMessaging.getInstance().token
                .addOnSuccessListener { token -> onComplete(token, null) }
                .addOnFailureListener { err -> onComplete(null, err.message ?: "fcm_token_error") }
        } catch (err: Exception) {
            onComplete(null, err.message ?: "firebase_init_error")
        }
    }
}
