import 'package:flutter/services.dart';

import '../auth/brain_session.dart';

class IncomingBrainCall {
  const IncomingBrainCall({
    required this.callId,
    required this.reason,
    required this.triggerEvent,
    this.autoAnswer = false,
  });

  final String callId;
  final String reason;
  final String triggerEvent;
  final bool autoAnswer;

  static IncomingBrainCall? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final callId = raw['callId']?.toString() ?? '';
    if (callId.isEmpty) return null;
    return IncomingBrainCall(
      callId: callId,
      reason: raw['reason']?.toString() ?? '',
      triggerEvent: raw['event']?.toString() ?? 'update',
      autoAnswer: raw['autoAnswer'] == true,
    );
  }
}

class BrainPushBridge {
  BrainPushBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('talkbuddy/brain_push');

  final MethodChannel _channel;
  BrainSession? _session;
  void Function(IncomingBrainCall call)? _onIncomingCall;
  void Function(String callId)? _onCallDeclined;
  bool _registered = false;

  void attach({
    required BrainSession session,
    required void Function(IncomingBrainCall call) onIncomingCall,
    void Function(String callId)? onCallDeclined,
  }) {
    _session = session;
    _onIncomingCall = onIncomingCall;
    _onCallDeclined = onCallDeclined;
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  void detach() {
    _channel.setMethodCallHandler(null);
    _session = null;
    _onIncomingCall = null;
    _onCallDeclined = null;
  }

  Future<void> syncRegistration() async {
    final session = _session;
    if (session == null || session.status != SessionStatus.signedIn || _registered) return;
    try {
      await _invokeSafe<void>('requestNotificationPermission');
      final cfg = await session.withToken(session.client.pushConfig);
      final fcm = cfg.fcm;
      if (fcm == null) return;
      final fcmToken = await _invokeSafe<String>('initAndGetToken', fcm.toMap());
      if (fcmToken != null && fcmToken.isNotEmpty) {
        await session.withToken((token) => session.client.registerPushToken(token, fcmToken));
        _registered = true;
      }
    } catch (_) {
      return;
    }
  }

  Future<void> checkPendingIncomingCall() async {
    final raw = await _invokeSafe<Object?>('consumePendingCall');
    final incoming = IncomingBrainCall.fromMap(raw);
    if (incoming != null) {
      _onIncomingCall?.call(incoming);
    }
    final declinedId = await _invokeSafe<String>('consumeDeclinedCall');
    if (declinedId != null && declinedId.isNotEmpty) {
      await _notifyDecline(declinedId);
    }
  }

  Future<void> stopRinger() async {
    await _invokeSafe<void>('stopRinger');
  }

  Future<void> declineCall(String callId) async {
    await stopRinger();
    await _notifyDecline(callId);
  }

  Future<int?> getInstalledVersionCode() async {
    return _invokeSafe<int>('getAppVersionCode');
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onIncomingCall') {
      final incoming = IncomingBrainCall.fromMap(call.arguments);
      if (incoming != null) {
        _onIncomingCall?.call(incoming);
      }
      return;
    }
    if (call.method == 'onDeclineCall') {
      final callId = call.arguments?.toString() ?? '';
      if (callId.isNotEmpty) {
        _onCallDeclined?.call(callId);
        await _notifyDecline(callId);
      }
      return;
    }
    if (call.method == 'onNewFcmToken') {
      final fcmToken = call.arguments?.toString() ?? '';
      final session = _session;
      if (session != null && session.status == SessionStatus.signedIn && fcmToken.isNotEmpty) {
        try {
          await session.withToken((token) => session.client.registerPushToken(token, fcmToken));
          _registered = true;
        } catch (_) {}
      }
    }
  }

  Future<void> _notifyDecline(String callId) async {
    final session = _session;
    if (session == null || session.status != SessionStatus.signedIn) return;
    try {
      await session.withToken((token) => session.client.declineCall(token, callId));
    } catch (_) {}
  }

  Future<T?> _invokeSafe<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
