import 'package:flutter/services.dart';

class _SentenceMark {
  const _SentenceMark({required this.startByte, required this.text});

  final int startByte;
  final String text;
}

class PcmSpeaker {
  PcmSpeaker({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('talkbuddy/pcm_player') {
    _channel.setMethodCallHandler(_onNativeCall);
  }

  final MethodChannel _channel;
  final List<_SentenceMark> _sentences = [];
  int _generation = 0;
  int _queuedBytes = 0;
  bool _active = false;

  void Function()? onIdle;

  Future<void> setCallAudio(bool active) async {
    try {
      await _channel.invokeMethod<void>('setCallAudio', {'active': active});
    } on MissingPluginException {
      return;
    }
  }

  void startReply(int sampleRate) {
    _generation++;
    _queuedBytes = 0;
    _sentences.clear();
    _active = true;
    _channel.invokeMethod<void>('start', {
      'sampleRate': sampleRate,
      'generation': _generation,
    });
  }

  void markSentence(String text) {
    if (!_active) return;
    _sentences.add(_SentenceMark(startByte: _queuedBytes, text: text));
  }

  void addAudio(Uint8List pcm) {
    if (!_active || pcm.isEmpty) return;
    _queuedBytes += pcm.length;
    _channel.invokeMethod<void>('write', {
      'bytes': pcm,
      'generation': _generation,
    });
  }

  void finishReply() {
    if (!_active) return;
    _channel.invokeMethod<void>('finish', {'generation': _generation});
  }

  Future<String> interrupt() async {
    _generation++;
    final wasActive = _active;
    _active = false;
    final marks = List<_SentenceMark>.from(_sentences);
    _sentences.clear();
    _queuedBytes = 0;
    if (!wasActive) return '';
    final playedBytes = (await _channel.invokeMethod<int>('stop')) ?? 0;
    return spokenTextForBytes(marks.map((m) => (m.startByte, m.text)).toList(), playedBytes);
  }

  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    await interrupt();
  }

  Future<void> _onNativeCall(MethodCall call) async {
    if (call.method == 'onComplete' && call.arguments == _generation && _active) {
      _active = false;
      _sentences.clear();
      _queuedBytes = 0;
      onIdle?.call();
    }
  }
}

String spokenTextForBytes(List<(int, String)> sentenceStarts, int playedBytes) {
  if (playedBytes <= 0 || sentenceStarts.isEmpty) return '';
  final spoken = <String>[];
  for (final (startByte, text) in sentenceStarts) {
    if (startByte < playedBytes) {
      spoken.add(text);
    } else {
      break;
    }
  }
  return spoken.join(' ').trim();
}
