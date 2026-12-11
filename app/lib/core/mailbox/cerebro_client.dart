import 'dart:convert';

import 'package:http/http.dart' as http;

const cerebroBaseUrl = 'https://cerebro.valdoh.com';
const cerebroAppSlug = 'talkbuddy';

class CerebroException implements Exception {
  CerebroException(this.message, {this.sessionExpired = false});

  final String message;
  final bool sessionExpired;

  @override
  String toString() => message;
}

class CerebroBuild {
  const CerebroBuild({required this.versionCode, required this.commit, required this.createdAt});

  final int versionCode;
  final String commit;
  final DateTime createdAt;

  static CerebroBuild? fromJson(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    return CerebroBuild(
      versionCode: (j['versionCode'] as num).toInt(),
      commit: j['commit'] as String? ?? '',
      createdAt: DateTime.fromMillisecondsSinceEpoch((j['createdAt'] as num).toInt()),
    );
  }
}

class CerebroRequest {
  const CerebroRequest({
    required this.id,
    required this.text,
    required this.status,
    required this.statusLabel,
    required this.createdAt,
    this.reason,
    this.forceable = false,
    this.build,
  });

  final int id;
  final String text;
  final String status;
  final String statusLabel;
  final String? reason;
  final bool forceable;
  final DateTime createdAt;
  final CerebroBuild? build;

  bool get isOpen => status == 'pending' || status == 'approved' || status == 'running';

  static CerebroRequest fromJson(Map<String, dynamic> j) => CerebroRequest(
        id: (j['id'] as num).toInt(),
        text: j['text'] as String,
        status: j['status'] as String,
        statusLabel: j['statusLabel'] as String? ?? j['status'] as String,
        reason: j['reason'] as String?,
        forceable: j['forceable'] == true,
        createdAt: DateTime.fromMillisecondsSinceEpoch((j['createdAt'] as num).toInt()),
        build: CerebroBuild.fromJson(j['build']),
      );
}

class CerebroSession {
  const CerebroSession({required this.token, required this.userName});

  final String token;
  final String userName;
}

class CerebroAppStatus {
  const CerebroAppStatus({required this.hasAccess, this.latest});

  final bool hasAccess;
  final CerebroBuild? latest;
}

class FcmClientConfig {
  const FcmClientConfig({
    required this.projectId,
    required this.applicationId,
    required this.apiKey,
    required this.senderId,
  });

  final String projectId;
  final String applicationId;
  final String apiKey;
  final String senderId;

  Map<String, String> toMap() => {
        'projectId': projectId,
        'applicationId': applicationId,
        'apiKey': apiKey,
        'senderId': senderId,
      };

  static FcmClientConfig? fromJson(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    final projectId = j['projectId'] as String? ?? '';
    final applicationId = j['applicationId'] as String? ?? '';
    final apiKey = j['apiKey'] as String? ?? '';
    final senderId = j['senderId'] as String? ?? '';
    if (projectId.isEmpty || applicationId.isEmpty || apiKey.isEmpty || senderId.isEmpty) return null;
    return FcmClientConfig(
      projectId: projectId,
      applicationId: applicationId,
      apiKey: apiKey,
      senderId: senderId,
    );
  }
}

class CerebroPushConfig {
  const CerebroPushConfig({
    required this.configured,
    required this.voiceConfigured,
    this.fcm,
  });

  final bool configured;
  final bool voiceConfigured;
  final FcmClientConfig? fcm;
}

class CerebroClient {
  CerebroClient({http.Client? httpClient, this.baseUrl = cerebroBaseUrl, this.appSlug = cerebroAppSlug})
      : _http = httpClient ?? http.Client();

  final String baseUrl;
  final String appSlug;
  final http.Client _http;

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<CerebroSession> loginWithGoogle(String idToken) async {
    final data = await _send('POST', '/api/login/google', body: {'idToken': idToken, 'app': appSlug});
    return CerebroSession(
      token: data['token'] as String,
      userName: (data['user'] as Map?)?['name'] as String? ?? '',
    );
  }

  Future<CerebroAppStatus> appStatus(String token) async {
    final data = await _send('GET', '/api/apps', token: token);
    final apps = (data['apps'] as List? ?? const []).cast<Map<String, dynamic>>();
    final mine = apps.where((a) => a['slug'] == appSlug).firstOrNull;
    return CerebroAppStatus(hasAccess: mine != null, latest: CerebroBuild.fromJson(mine?['latest']));
  }

  Future<List<CerebroRequest>> requests(String token) async {
    final data = await _send('GET', '/api/apps/$appSlug/requests', token: token);
    return [
      for (final r in (data['requests'] as List? ?? const []).cast<Map<String, dynamic>>()) CerebroRequest.fromJson(r),
    ];
  }

  Future<CerebroRequest> send(String token, String text) async {
    final data = await _send('POST', '/api/apps/$appSlug/requests', token: token, body: {'text': text});
    return CerebroRequest.fromJson(data['request'] as Map<String, dynamic>);
  }

  Future<CerebroRequest> forceRequest(String token, int requestId, {String? notes}) async {
    final cleanNotes = (notes ?? '').trim();
    final data = await _send(
      'POST',
      '/api/apps/$appSlug/requests/$requestId/force',
      token: token,
      body: cleanNotes.isEmpty ? const <String, dynamic>{} : {'notes': cleanNotes},
    );
    return CerebroRequest.fromJson(data['request'] as Map<String, dynamic>);
  }

  Future<Uri> downloadLink(String token) async {
    final data = await _send('POST', '/api/apps/$appSlug/download-link', token: token);
    return Uri.parse(data['url'] as String);
  }

  Future<CerebroPushConfig> pushConfig(String token) async {
    final data = await _send('GET', '/api/push/config?app=${Uri.encodeQueryComponent(appSlug)}', token: token);
    return CerebroPushConfig(
      configured: data['configured'] == true,
      voiceConfigured: data['voiceConfigured'] == true,
      fcm: FcmClientConfig.fromJson(data['fcm']),
    );
  }

  Future<void> registerPushToken(String token, String fcmToken) async {
    await _send(
      'POST',
      '/api/devices/push-token',
      token: token,
      body: {'app': appSlug, 'token': fcmToken, 'platform': 'android'},
    );
  }

  Future<void> declineCall(String token, String callId) async {
    await _send('POST', '/api/calls/${Uri.encodeComponent(callId)}/decline', token: token);
  }

  Uri voiceCallUri({String? callId}) {
    final parsed = Uri.parse(baseUrl);
    final wsScheme = parsed.scheme == 'https' ? 'wss' : 'ws';
    return parsed.replace(
      scheme: wsScheme,
      path: '/api/apps/$appSlug/voice',
      queryParameters: callId != null && callId.isNotEmpty ? {'callId': callId} : null,
    );
  }

  Future<Map<String, dynamic>> _send(String method, String path, {String? token, Map<String, Object?>? body}) async {
    final req = http.Request(method, _uri(path));
    req.headers['accept'] = 'application/json';
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['content-type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req)).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw CerebroException('Could not reach Cerebro. Check your internet connection.');
    }
    Map<String, dynamic> data = const {};
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {
      data = const {};
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    final message = data['error'] as String?;
    if (res.statusCode == 401 && token != null) {
      throw CerebroException(message ?? 'Session expired.', sessionExpired: true);
    }
    throw CerebroException(message ?? 'Cerebro returned an error (${res.statusCode}).');
  }
}
