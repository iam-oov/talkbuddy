import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../audio/mic_stream.dart';
import '../audio/speaker.dart';
import '../models.dart';

(int, Uint8List)? decodeAudioFrame(Uint8List frame) {
  if (frame.length <= 4) return null;
  final turnId = ByteData.sublistView(frame, 0, 4).getUint32(0, Endian.big);
  return (turnId, Uint8List.sublistView(frame, 4));
}

const backendUrl = String.fromEnvironment(
  'BACKEND_WS',
  defaultValue: 'ws://127.0.0.1:8787/session',
);
const backendToken = String.fromEnvironment('BACKEND_TOKEN');

Map<String, String> get _authHeaders => backendToken.isEmpty ? {} : {'Authorization': 'Bearer $backendToken'};

Uri _httpUri(String path) => Uri.parse(backendUrl.replaceFirst('ws', 'http')).replace(path: path);

class SessionController extends ChangeNotifier {
  SessionController({
    this.tokenProvider,
    this.sceneSwapper,
    this.hintSilenceDuration = const Duration(seconds: 7),
  });

  final Future<String?> Function()? tokenProvider;
  final Future<DailyScene?> Function(String unitId, String? currentTitle)? sceneSwapper;
  final Duration hintSilenceDuration;
  @visibleForTesting
  void Function(Map<String, Object>)? debugOnSend;
  final MicStream _mic = MicStream();
  final Speaker _speaker = Speaker();
  WebSocketChannel? _channel;
  StreamSubscription<Uint8List>? _micSubscription;
  Completer<SessionRecap?>? _recapCompleter;
  final Set<int> _cutTurns = {};
  final Set<int> _finishedTurns = {};
  int? _speakingTurnId;
  Timer? _hintSilenceTimer;
  int? _hintUsedSentTurnId;

  final List<Turn> turns = [];
  SessionState state = SessionState.offline;
  String partial = '';
  String? error;
  int silenceMs = 2000;
  int? lastLatencyMs;
  List<ModelOption> models = [];
  String modelId = 'claude-sonnet-5-5';
  List<VoiceOption> voices = [];
  String voiceId = 'deepgram-thalia';
  bool _userPickedVoice = false;

  HomeSnapshot? home;
  List<CurriculumUnit> units = [];
  String? selectedUnitId;
  bool loadingHome = false;
  String? homeError;
  final Map<String, DailyScene> _sceneOverrides = {};
  String? swappingSceneUnitId;

  LivePhaseState? livePhase;
  TurnHints? currentHints;
  bool hintRevealed = false;
  SessionRecap? lastRecap;
  bool endingCall = false;
  bool showSubtitles = true;

  bool get inCall => state != SessionState.offline || endingCall;

  ModelOption? get selectedModel => models.where((model) => model.id == modelId).firstOrNull;

  VoiceOption? get selectedVoice => voices.where((voice) => voice.id == voiceId).firstOrNull;

  CurriculumUnit? get activeUnit {
    if (selectedUnitId != null) {
      final match = units.where((u) => u.id == selectedUnitId || u.slug == selectedUnitId).firstOrNull;
      if (match != null) return match;
    }
    return home?.recommendedUnit;
  }

  String get currentTutorLine {
    for (var i = turns.length - 1; i >= 0; i--) {
      if (!turns[i].isUser && turns[i].text.trim().isNotEmpty) {
        return turns[i].text.trim();
      }
    }
    return '';
  }

  CorrectionCard? get latestCorrectionCard {
    for (var i = turns.length - 1; i >= 0; i--) {
      if (turns[i].isUser && turns[i].card != null) {
        return turns[i].card;
      }
    }
    return null;
  }

  void toggleSubtitles() {
    showSubtitles = !showSubtitles;
    notifyListeners();
  }

  void selectUnit(String unitId) {
    selectedUnitId = unitId;
    notifyListeners();
  }

  DailyScene? sceneFor(CurriculumUnit unit) => _sceneOverrides[unit.id] ?? unit.todayScene;

  Future<void> swapScene(CurriculumUnit unit) async {
    if (swappingSceneUnitId == unit.id) return;
    swappingSceneUnitId = unit.id;
    error = null;
    notifyListeners();
    try {
      final currentTitle = sceneFor(unit)?.title;
      final swapped = sceneSwapper != null
          ? await sceneSwapper!(unit.id, currentTitle)
          : await _postSwapScene(unit.id, currentTitle);
      if (swapped != null) {
        _sceneOverrides[unit.id] = swapped;
      }
    } catch (e) {
      error = 'Could not swap scene ($e)';
    } finally {
      swappingSceneUnitId = null;
      notifyListeners();
    }
  }

  void dismissRecap() {
    lastRecap = null;
    notifyListeners();
  }

  Future<void> loadDashboard() async {
    loadingHome = true;
    homeError = null;
    notifyListeners();
    try {
      await Future.wait([loadModels(), _loadHomeAndUnits()]);
    } finally {
      loadingHome = false;
      notifyListeners();
    }
  }

  Future<void> _loadHomeAndUnits() async {
    try {
      final results = await Future.wait([_getJson('/home'), _getJson('/units')]);
      final homeJson = results[0];
      final unitsJson = results[1];
      if (homeJson != null) {
        home = HomeSnapshot.fromJson(homeJson);
        if (selectedUnitId == null || !units.any((u) => u.id == selectedUnitId)) {
          selectedUnitId = home!.recommendedUnit.id;
        }
      }
      if (unitsJson != null) {
        units = [
          for (final item in unitsJson['units'] as List<dynamic>)
            CurriculumUnit.fromJson(item as Map<String, dynamic>),
        ];
        if (home != null && (selectedUnitId == null || !units.any((u) => u.id == selectedUnitId))) {
          selectedUnitId = home!.recommendedUnit.id;
        }
      }
    } catch (e) {
      homeError = 'Cannot reach backend ($e)';
    }
  }

  Future<void> loadModels() async {
    try {
      final decoded = await _getJson('/models');
      if (decoded == null) return;
      _applyModels(decoded['models'] as List<dynamic>);
      final rawVoices = decoded['voices'] as List<dynamic>?;
      if (rawVoices != null) {
        _applyVoices(rawVoices, defaultVoice: decoded['voice'] as String?);
      }
    } catch (_) {
      return;
    }
  }

  Future<Map<String, String>> _resolveAuthHeaders() async {
    final dynamicToken = await tokenProvider?.call();
    if (dynamicToken != null && dynamicToken.isNotEmpty) {
      return {'Authorization': 'Bearer $dynamicToken'};
    }
    return _authHeaders;
  }

  Future<Map<String, dynamic>?> _getJson(String path) async {
    final headers = await _resolveAuthHeaders();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(_httpUri(path)).timeout(const Duration(seconds: 10));
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw HttpException('Not authorized (${response.statusCode})');
      }
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      return jsonDecode(body) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }

  Future<DailyScene?> _postSwapScene(String unitId, String? currentSceneTitle) async {
    final headers = await _resolveAuthHeaders();
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(_httpUri('/scenes/swap')).timeout(const Duration(seconds: 10));
      headers.forEach(request.headers.set);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({
        'unitId': unitId,
        'currentSceneTitle': ?currentSceneTitle,
      }));
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw HttpException('Not authorized (${response.statusCode})');
      }
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final rawScene = decoded['scene'] as Map<String, dynamic>?;
      return rawScene != null ? DailyScene.fromJson(rawScene) : null;
    } finally {
      client.close(force: true);
    }
  }

  void selectModel(String id) {
    modelId = id;
    _send({'type': 'set_model', 'model': id});
    notifyListeners();
  }

  void selectVoice(String id) {
    voiceId = id;
    _userPickedVoice = true;
    _send({'type': 'set_voice', 'voice': id});
    notifyListeners();
  }

  void _applyModels(List<dynamic> raw) {
    models = [for (final entry in raw) ModelOption.fromJson(entry as Map<String, dynamic>)];
    notifyListeners();
  }

  void _applyVoices(List<dynamic> raw, {String? defaultVoice}) {
    voices = [for (final entry in raw) VoiceOption.fromJson(entry as Map<String, dynamic>)];
    if (!_userPickedVoice && defaultVoice != null) voiceId = defaultVoice;
    notifyListeners();
  }

  Future<void> start({String? unitId}) async {
    if (unitId != null) selectedUnitId = unitId;
    error = null;
    lastRecap = null;
    endingCall = false;
    livePhase = null;
    _clearHints();
    turns.clear();
    _cutTurns.clear();
    _finishedTurns.clear();
    partial = '';
    lastLatencyMs = null;
    _setState(SessionState.connecting);
    if (!await _mic.hasPermission()) {
      _fail('Microphone permission is needed to talk.');
      return;
    }
    await _speaker.init();
    _speaker.onIdle = _onSpeechFinished;
    try {
      final headers = await _resolveAuthHeaders();
      final WebSocketChannel channel = IOWebSocketChannel.connect(Uri.parse(backendUrl), headers: headers);
      await channel.ready;
      _channel = channel;
      channel.stream.listen(
        _onMessage,
        onDone: () {
          if (_channel == channel && !endingCall) _fail(error ?? 'Connection to the backend closed.');
        },
        onError: (Object e) {
          if (_channel == channel && !endingCall) _fail('Connection error: $e');
        },
      );
    } catch (e) {
      _fail('Cannot reach the backend at $backendUrl. Is it running, and did you run adb reverse?');
    }
  }

  Future<void> hangUp() async {
    error = null;
    partial = '';
    _clearHints();
    final learnerTurnCount = turns.where((t) => t.isUser).length;
    if (_channel != null && learnerTurnCount >= 2) {
      endingCall = true;
      notifyListeners();
      await _micSubscription?.cancel();
      _micSubscription = null;
      await _mic.stop();
      await _speaker.interrupt();
      await _speaker.leaveCall();
      _speakingTurnId = null;

      final completer = Completer<SessionRecap?>();
      _recapCompleter = completer;
      _send({'type': 'end_session'});
      final recap = await completer.future.timeout(const Duration(seconds: 10), onTimeout: () => null);
      _recapCompleter = null;
      lastRecap = recap;
    }
    await _teardown();
    endingCall = false;
    _setState(SessionState.offline);
    selectedUnitId = null;
    _sceneOverrides.clear();
    unawaited(loadDashboard());
  }

  void skipToChat() {
    _clearHints();
    _send({'type': 'skip_to_chat'});
    notifyListeners();
  }

  void revealHint() {
    final hints = currentHints;
    if (hints == null || hints.hints.isEmpty) return;
    _cancelHintSilenceTimer();
    final wasRevealed = hintRevealed;
    hintRevealed = true;
    if (_hintUsedSentTurnId != hints.turnId) {
      _hintUsedSentTurnId = hints.turnId;
      _send({'type': 'hint_used', 'turnId': hints.turnId});
    }
    if (!wasRevealed) {
      notifyListeners();
    }
  }

  @visibleForTesting
  Future<void> handleServerMessage(Map<String, dynamic> msg) => _handleJsonMessage(msg);

  @visibleForTesting
  void setStateForTest(SessionState next) => _setState(next);

  void sendNow() => _send({'type': 'send_now'});

  void setSilence(int ms) {
    silenceMs = ms;
    _send({'type': 'config', 'silenceMs': ms});
    notifyListeners();
  }

  Future<void> _onMessage(dynamic raw) async {
    if (_channel == null) return;
    if (raw is Uint8List) {
      _onAudioFrame(raw);
      return;
    }
    if (raw is List<int>) {
      _onAudioFrame(Uint8List.fromList(raw));
      return;
    }
    if (raw is! String) return;
    final msg = jsonDecode(raw) as Map<String, dynamic>;
    await _handleJsonMessage(msg);
  }

  Future<void> _handleJsonMessage(Map<String, dynamic> msg) async {
    switch (msg['type']) {
      case 'ready':
        _applyModels(msg['models'] as List<dynamic>);
        final rawVoices = msg['voices'] as List<dynamic>?;
        if (rawVoices != null) {
          _applyVoices(rawVoices, defaultVoice: msg['voice'] as String?);
        }
        _send({'type': 'config', 'silenceMs': silenceMs});
        if (msg['model'] != modelId) _send({'type': 'set_model', 'model': modelId});
        if (msg['voice'] != null && msg['voice'] != voiceId) _send({'type': 'set_voice', 'voice': voiceId});
        final audio = await _mic.start();
        await _speaker.enterCall();
        _micSubscription = audio.listen((chunk) => _channel?.sink.add(chunk));
        final currentUnit = activeUnit;
        final chosenUnit = currentUnit?.id ?? selectedUnitId;
        final chosenScene = currentUnit != null ? sceneFor(currentUnit) : null;
        _send({
          'type': 'start_session',
          'unitId': ?chosenUnit,
          if (chosenScene != null) 'scene': chosenScene.toJson(),
        });
        _setState(SessionState.thinking);
      case 'phase_update':
        livePhase = LivePhaseState.fromJson(msg['state'] as Map<String, dynamic>);
        if (livePhase!.phase == 'micro_drill' || livePhase!.phase == 'lesson') {
          _clearHints();
        } else {
          _syncHintSilenceTimer();
        }
        notifyListeners();
      case 'turn_hints':
        final incoming = TurnHints.fromJson(msg);
        if (incoming.hints.isEmpty) return;
        _cancelHintSilenceTimer();
        currentHints = incoming;
        hintRevealed = false;
        _hintUsedSentTurnId = null;
        _syncHintSilenceTimer();
        notifyListeners();
      case 'session_recap':
        final recap = SessionRecap.fromJson(msg['recap'] as Map<String, dynamic>);
        lastRecap = recap;
        if (_recapCompleter != null && !_recapCompleter!.isCompleted) {
          _recapCompleter!.complete(recap);
        }
        notifyListeners();
      case 'partial':
        partial = msg['text'] as String;
        if (partial.trim().isNotEmpty) {
          _cancelHintSilenceTimer();
        }
        _setState(_speakingTurnId == null ? SessionState.listening : state);
      case 'user_turn':
        partial = '';
        _clearHints();
        turns.add(Turn(turnId: msg['turnId'] as int, isUser: true, text: msg['text'] as String));
        _setState(SessionState.thinking);
      case 'reply_delta':
        final turnId = msg['turnId'] as int;
        if (_cutTurns.contains(turnId)) return;
        if (_speakingTurnId != turnId) {
          _speakingTurnId = turnId;
          _clearHints();
          _speaker.startReply(serverAudio: voiceId != 'device');
          turns.add(Turn(turnId: turnId, isUser: false));
        }
        final delta = msg['text'] as String;
        final botTurn = turns.lastWhere((t) => !t.isUser && t.turnId == turnId);
        botTurn.text += delta;
        _speaker.addText(delta);
        _setState(SessionState.speaking);
      case 'reply_done':
        if (_speakingTurnId == msg['turnId']) _speaker.finishReply();
      case 'tts_start':
        final turnId = msg['turnId'] as int;
        if (_cutTurns.contains(turnId) || _speakingTurnId != turnId) return;
        _speaker.startServerAudio(msg['sampleRate'] as int);
      case 'tts_sentence':
        final turnId = msg['turnId'] as int;
        if (_cutTurns.contains(turnId) || _speakingTurnId != turnId) return;
        _speaker.markServerSentence(msg['text'] as String);
      case 'tts_end':
        if (_speakingTurnId == msg['turnId']) _speaker.finishServerAudio();
      case 'interrupt':
        await _onInterrupt(msg['turnId'] as int);
      case 'card':
        final turnId = msg['turnId'] as int;
        for (final turn in turns.where((t) => t.isUser && t.turnId == turnId)) {
          turn.card = CorrectionCard.fromJson(msg['card'] as Map<String, dynamic>);
        }
        notifyListeners();
      case 'model':
        modelId = msg['model'] as String;
        notifyListeners();
      case 'voice':
        voiceId = msg['voice'] as String;
        notifyListeners();
      case 'latency':
        lastLatencyMs = msg['firstTextMs'] as int;
      case 'error':
        error = msg['message'] as String;
        notifyListeners();
    }
  }

  void _onAudioFrame(Uint8List frame) {
    final decoded = decodeAudioFrame(frame);
    if (decoded == null) return;
    final (turnId, pcm) = decoded;
    if (_cutTurns.contains(turnId) || _speakingTurnId != turnId) return;
    _speaker.addAudio(pcm);
  }

  Future<void> _onInterrupt(int turnId) async {
    _cutTurns.add(turnId);
    if (currentHints?.turnId == turnId) {
      _clearHints();
    }
    final index = turns.indexWhere((t) => !t.isUser && t.turnId == turnId);
    if (_finishedTurns.contains(turnId)) {
      final spoken = index >= 0 ? turns[index].text : '';
      _send({'type': 'interrupted', 'turnId': turnId, 'spokenText': spoken});
      return;
    }
    final wasSpeaking = _speakingTurnId == turnId;
    _speakingTurnId = null;
    final spoken = wasSpeaking ? await _speaker.interrupt() : '';
    if (index >= 0) {
      if (spoken.isEmpty) {
        turns.removeAt(index);
      } else {
        turns[index]
          ..text = spoken
          ..interrupted = true;
      }
    }
    _send({'type': 'interrupted', 'turnId': turnId, 'spokenText': spoken});
    _setState(SessionState.listening);
  }

  void _onSpeechFinished() {
    final turnId = _speakingTurnId;
    if (turnId == null) return;
    _finishedTurns.add(turnId);
    _speakingTurnId = null;
    _send({'type': 'tts_done', 'turnId': turnId});
    _setState(SessionState.listening);
  }

  bool get _isHintPhaseEligible {
    final phase = livePhase?.phase;
    return phase == 'drill' || phase == 'conversation';
  }

  bool get _isStretchedHintMode => (livePhase?.isStretched ?? false) || (currentHints?.isStretched ?? false);

  void _cancelHintSilenceTimer() {
    _hintSilenceTimer?.cancel();
    _hintSilenceTimer = null;
  }

  void _clearHints() {
    _cancelHintSilenceTimer();
    currentHints = null;
    hintRevealed = false;
    _hintUsedSentTurnId = null;
  }

  void _syncHintSilenceTimer() {
    final hints = currentHints;
    final shouldWait =
        !endingCall &&
        state == SessionState.listening &&
        partial.trim().isEmpty &&
        _isHintPhaseEligible &&
        !_isStretchedHintMode &&
        hints != null &&
        hints.hints.isNotEmpty &&
        !hintRevealed;

    if (!shouldWait) {
      _cancelHintSilenceTimer();
      return;
    }

    if (_hintSilenceTimer != null) return;
    _hintSilenceTimer = Timer(hintSilenceDuration, () {
      _hintSilenceTimer = null;
      if (!endingCall &&
          state == SessionState.listening &&
          partial.trim().isEmpty &&
          _isHintPhaseEligible &&
          !_isStretchedHintMode &&
          currentHints != null &&
          currentHints!.hints.isNotEmpty &&
          !hintRevealed) {
        revealHint();
      }
    });
  }

  void _send(Map<String, Object> msg) {
    debugOnSend?.call(msg);
    _channel?.sink.add(jsonEncode(msg));
  }

  void _setState(SessionState next) {
    state = next;
    _syncHintSilenceTimer();
    notifyListeners();
  }

  Future<void> _fail(String message) async {
    error = message;
    endingCall = false;
    await _teardown();
    _setState(SessionState.offline);
  }

  Future<void> _teardown() async {
    _clearHints();
    await _micSubscription?.cancel();
    _micSubscription = null;
    await _mic.stop();
    await _speaker.interrupt();
    await _speaker.leaveCall();
    _speakingTurnId = null;
    final channel = _channel;
    _channel = null;
    await channel?.sink.close();
  }

  @override
  void dispose() {
    _cancelHintSilenceTimer();
    _teardown();
    _mic.dispose();
    super.dispose();
  }
}
