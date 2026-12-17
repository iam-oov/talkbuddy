import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../audio/mic_stream.dart';
import '../../audio/pcm_speaker.dart';
import '../auth/brain_session.dart';

enum BrainCallStatus { idle, connecting, active, ended, error }

class BrainTranscriptEntry {
  const BrainTranscriptEntry({required this.role, required this.text});

  final String role;
  final String text;
}

typedef BrainWsConnector = WebSocketChannel Function(Uri uri, Map<String, String> headers);

class BrainCallController extends ChangeNotifier {
  BrainCallController({
    required this.session,
    this.incomingCallId,
    this.initialReason,
    BrainWsConnector? wsConnector,
    MicStream? mic,
    PcmSpeaker? speaker,
  })  : _wsConnector = wsConnector ?? ((uri, headers) => IOWebSocketChannel.connect(uri, headers: headers)),
        _mic = mic ?? MicStream(),
        _speaker = speaker ?? PcmSpeaker();

  final BrainSession session;
  final String? incomingCallId;
  final String? initialReason;
  final BrainWsConnector _wsConnector;
  final MicStream _mic;
  final PcmSpeaker _speaker;

  BrainCallStatus status = BrainCallStatus.idle;
  bool muted = false;
  bool agentSpeaking = false;
  bool voiceUnconfigured = false;
  String? error;
  String? callId;
  String reason = '';
  Duration elapsed = Duration.zero;
  final List<BrainTranscriptEntry> transcript = [];

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _wsSub;
  StreamSubscription<Uint8List>? _micSub;
  Timer? _clock;
  DateTime? _startedAt;
  bool _replyAudioOpen = false;
  bool _disposed = false;

  Future<void> start() async {
    if (status == BrainCallStatus.connecting || status == BrainCallStatus.active) return;
    status = BrainCallStatus.connecting;
    error = null;
    voiceUnconfigured = false;
    reason = initialReason ?? '';
    elapsed = Duration.zero;
    transcript.clear();
    _emit();

    if (!await _mic.hasPermission()) {
      status = BrainCallStatus.error;
      error = 'Microphone permission is required for voice calls. You can use text mode below.';
      _emit();
      return;
    }

    try {
      final token = await session.withToken((t) async => t);
      final uri = session.client.voiceCallUri(callId: incomingCallId);
      final channel = _wsConnector(uri, {'Authorization': 'Bearer $token'});
      await channel.ready.timeout(const Duration(seconds: 12));
      if (_disposed) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      _speaker.onIdle = () {
        agentSpeaking = false;
        _replyAudioOpen = false;
        _emit();
      };
      await _speaker.setCallAudio(true);

      _wsSub = channel.stream.listen(
        _onServerMessage,
        onError: (Object err) => _fail('Connection lost ($err).'),
        onDone: _onSocketClosed,
      );

      final micStream = await _mic.start();
      if (_disposed) {
        await _mic.stop();
        return;
      }
      _micSub = micStream.listen(
        (chunk) {
          if (!muted && status == BrainCallStatus.active && chunk.isNotEmpty) {
            _channel?.sink.add(chunk);
          }
        },
        onError: (_) {},
      );
    } catch (e) {
      await _cleanupAudioAndSocket();
      _fail('Could not connect to Cerebro voice ($e).');
    }
  }

  void toggleMute() {
    muted = !muted;
    _emit();
  }

  void sendText(String text) {
    final clean = text.trim();
    if (clean.isEmpty || status != BrainCallStatus.active) return;
    _appendTranscript('user', clean);
    _channel?.sink.add(jsonEncode({'type': 'text', 'text': clean}));
    _emit();
  }

  Future<void> hangUp() async {
    if (status == BrainCallStatus.ended || status == BrainCallStatus.idle) return;
    try {
      _channel?.sink.add(jsonEncode({'type': 'hangup'}));
    } catch (_) {}
    await _cleanupAudioAndSocket();
    status = BrainCallStatus.ended;
    agentSpeaking = false;
    _emit();
  }

  void _onServerMessage(dynamic data) {
    if (_disposed) return;
    if (data is Uint8List || data is List<int>) {
      final bytes = data is Uint8List ? data : Uint8List.fromList(data as List<int>);
      if (bytes.isEmpty) return;
      if (!_replyAudioOpen) {
        _replyAudioOpen = true;
        agentSpeaking = true;
        _speaker.startReply(24000);
        _emit();
      }
      _speaker.addAudio(bytes);
      return;
    }
    if (data is! String) return;
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(data) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final type = msg['type'] as String? ?? '';
    if (type == 'ready') {
      callId = msg['callId'] as String?;
      final serverReason = msg['reason'] as String? ?? '';
      if (serverReason.isNotEmpty) reason = serverReason;
      status = BrainCallStatus.active;
      _startedAt = DateTime.now();
      _clock?.cancel();
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_startedAt != null && status == BrainCallStatus.active) {
          elapsed = DateTime.now().difference(_startedAt!);
          _emit();
        }
      });
      _emit();
      return;
    }
    if (type == 'transcript') {
      final role = msg['role'] as String? ?? 'agent';
      final text = (msg['text'] as String? ?? '').trim();
      if (text.isNotEmpty) {
        _appendTranscript(role, text);
        _emit();
      }
      return;
    }
    if (type == 'tool_event') {
      final summary = (msg['summary'] as String? ?? '').trim();
      if (summary.isNotEmpty) {
        transcript.add(BrainTranscriptEntry(role: 'tool', text: summary));
        _emit();
      }
      return;
    }
    if (type == 'interrupted') {
      _replyAudioOpen = false;
      agentSpeaking = false;
      unawaited(_speaker.interrupt());
      _emit();
      return;
    }
    if (type == 'turn_complete') {
      if (_replyAudioOpen) {
        _replyAudioOpen = false;
        _speaker.finishReply();
      }
      return;
    }
    if (type == 'error') {
      if (msg['code'] == 'voice_unconfigured') {
        voiceUnconfigured = true;
      }
      _fail(msg['message'] as String? ?? 'Voice call error.');
      return;
    }
    if (type == 'ended') {
      unawaited(_finishRemote());
    }
  }

  void _appendTranscript(String role, String delta) {
    if (transcript.isNotEmpty && transcript.last.role == role && role != 'tool') {
      final prev = transcript.last.text;
      final needsSpace = prev.isNotEmpty && !prev.endsWith(' ') && !delta.startsWith(' ');
      transcript[transcript.length - 1] = BrainTranscriptEntry(
        role: role,
        text: needsSpace ? '$prev $delta' : '$prev$delta',
      );
      return;
    }
    transcript.add(BrainTranscriptEntry(role: role, text: delta));
  }

  Future<void> _finishRemote() async {
    if (status == BrainCallStatus.ended) return;
    if (status != BrainCallStatus.error) {
      status = BrainCallStatus.ended;
    }
    agentSpeaking = false;
    _emit();
    await _cleanupAudioAndSocket();
  }

  void _onSocketClosed() {
    if (_disposed) return;
    if (status == BrainCallStatus.connecting || status == BrainCallStatus.active) {
      unawaited(_finishRemote());
    }
  }

  void _fail(String message) {
    error = message;
    status = BrainCallStatus.error;
    agentSpeaking = false;
    unawaited(_cleanupAudioAndSocket());
    _emit();
  }

  Future<void> _cleanupAudioAndSocket() async {
    _clock?.cancel();
    _clock = null;
    await _micSub?.cancel();
    _micSub = null;
    try {
      await _mic.stop();
    } catch (_) {}
    await _wsSub?.cancel();
    _wsSub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _replyAudioOpen = false;
    try {
      await _speaker.interrupt();
      await _speaker.setCallAudio(false);
    } catch (_) {}
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_cleanupAudioAndSocket().then((_) async {
      try {
        await _mic.dispose();
        await _speaker.dispose();
      } catch (_) {}
    }));
    super.dispose();
  }
}
