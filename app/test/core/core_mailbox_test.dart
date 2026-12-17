import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:talkbuddy/audio/mic_stream.dart';
import 'package:talkbuddy/audio/pcm_speaker.dart';
import 'package:talkbuddy/core/auth/brain_session.dart';
import 'package:talkbuddy/core/auth/identity_provider.dart';
import 'package:talkbuddy/core/core_scope.dart';
import 'package:talkbuddy/core/core_shell.dart';
import 'package:talkbuddy/core/mailbox/brain_call_controller.dart';
import 'package:talkbuddy/core/mailbox/brain_call_screen.dart';
import 'package:talkbuddy/core/mailbox/cerebro_client.dart';
import 'package:talkbuddy/core/mailbox/mailbox_screen.dart';
import 'package:talkbuddy/core/push/brain_push_bridge.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeMic implements MicStream {
  final StreamController<Uint8List> _controller = StreamController<Uint8List>.broadcast();

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<Stream<Uint8List>> start() async => _controller.stream;

  void emitAudio(Uint8List bytes) => _controller.add(bytes);

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

class _FakeSpeaker implements PcmSpeaker {
  int startedSampleRate = 0;
  int interrupts = 0;
  final List<Uint8List> written = [];

  @override
  void Function()? onIdle;

  @override
  Future<void> setCallAudio(bool active) async {}

  @override
  void startReply(int sampleRate) {
    startedSampleRate = sampleRate;
  }

  @override
  void markSentence(String text) {}

  @override
  void addAudio(Uint8List pcm) {
    written.add(pcm);
  }

  @override
  void finishReply() {}

  @override
  Future<String> interrupt() async {
    interrupts++;
    return '';
  }

  @override
  Future<void> dispose() async {}
}

class _FakeWebSocketChannel implements WebSocketChannel {
  final StreamController<dynamic> incoming = StreamController<dynamic>.broadcast();
  final List<dynamic> sent = [];
  late final _FakeWebSocketSink _sink = _FakeWebSocketSink(sent, incoming);

  @override
  Future<void> get ready => Future.value();

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  WebSocketSink get sink => _sink;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWebSocketSink implements WebSocketSink {
  _FakeWebSocketSink(this._sent, this._incoming);

  final List<dynamic> _sent;
  final StreamController<dynamic> _incoming;
  final Completer<void> _done = Completer<void>();

  @override
  void add(dynamic data) => _sent.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) async {
    await for (final item in stream) {
      _sent.add(item);
    }
  }

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    if (!_done.isCompleted) _done.complete();
    if (!_incoming.isClosed) await _incoming.close();
  }

  @override
  Future<void> get done => _done.future;
}

class _FakeIdentity implements IdentityProvider {
  _FakeIdentity({this.onSilent, this.interactiveToken = 'fake-google-id-token'});

  final Future<String?> Function()? onSilent;
  final String interactiveToken;
  int silentCalls = 0;

  @override
  Future<String?> silentIdToken() async {
    silentCalls++;
    if (onSilent != null) return onSilent!();
    return null;
  }

  @override
  Future<String> interactiveIdToken() async => interactiveToken;

  @override
  Future<void> signOut() async {}
}

String _jwtWithExp(DateTime exp) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'RS256'}))).replaceAll('=', '');
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': '123', 'exp': exp.millisecondsSinceEpoch ~/ 1000})))
      .replaceAll('=', '');
  return '$header.$payload.sig';
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('CoreShell gates behind Google Sign-In, then exposes floating Suggestions mailbox for talkbuddy', (tester) async {
    final sentTexts = <String>[];
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/login/google') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['app'], 'talkbuddy');
        return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
      }
      if (request.url.path == '/api/apps') {
        return http.Response(
          jsonEncode({
            'apps': [
              {
                'slug': 'talkbuddy',
                'name': 'TalkBuddy',
                'latest': {'versionCode': 3, 'commit': 'abc1234', 'createdAt': 1796800000000},
              },
            ],
          }),
          200,
        );
      }
      if (request.url.path == '/api/apps/talkbuddy/requests' && request.method == 'GET') {
        return http.Response(jsonEncode({'requests': []}), 200);
      }
      if (request.url.path == '/api/apps/talkbuddy/requests' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final text = body['text'] as String;
        sentTexts.add(text);
        return http.Response(
          jsonEncode({
            'request': {
              'id': 10,
              'text': text,
              'status': 'approved',
              'statusLabel': 'Aprobada',
              'createdAt': 1796800000000,
            },
          }),
          201,
        );
      }
      return http.Response('not found', 404);
    });

    final session = BrainSession(
      client: CerebroClient(httpClient: mockHttp),
      identity: _FakeIdentity(),
    );

    await tester.pumpWidget(CoreShell(
      title: 'TalkBuddy',
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      session: session,
      requireAuth: true,
      callScreenBuilder: ({String? incomingCallId, String? initialReason}) => BrainCallScreen(
        incomingCallId: incomingCallId,
        initialReason: initialReason,
        controller: BrainCallController(
          session: session,
          incomingCallId: incomingCallId,
          initialReason: initialReason,
          mic: _FakeMic(),
          speaker: _FakeSpeaker(),
        ),
        autoStart: false,
      ),
      home: const Scaffold(body: Center(child: Text('Tutor Home'))),
    ));
    await tester.pumpAndSettle();

    // Signed out initially -> Sign-In gate shown, no Call Cerebro button yet
    expect(find.byKey(const Key('core-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('core-suggestions')), findsNothing);

    // Tap Sign in with Google -> enters Tutor Home & reveals floating Call Cerebro button
    await tester.tap(find.byKey(const Key('core-sign-in')));
    await tester.pumpAndSettle();

    expect(find.text('Tutor Home'), findsOneWidget);
    expect(find.byKey(const Key('core-suggestions')), findsOneWidget);

    // Floating button shows a menu with status and call options
    await tester.tap(find.byKey(const Key('core-suggestions')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('core-menu-status')), findsOneWidget);
    expect(find.byKey(const Key('core-menu-call')), findsOneWidget);

    // Call option opens voice-first BrainCallScreen
    await tester.tap(find.byKey(const Key('core-menu-call')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Cerebro Call'), findsOneWidget);
    expect(find.byKey(const Key('brain-call-text-mode')), findsOneWidget);

    // Secondary keyboard button opens text MailboxScreen and submits a suggestion
    await tester.tap(find.byKey(const Key('brain-call-text-mode')));
    await tester.pumpAndSettle();

    expect(find.text('Suggestions'), findsOneWidget);
    expect(find.byKey(const Key('mailbox-download')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('mailbox-input')), 'Add a slow playback button to replay the last tutor sentence');
    await tester.tap(find.byKey(const Key('mailbox-send')));
    await tester.pumpAndSettle();

    expect(sentTexts, ['Add a slow playback button to replay the last tutor sentence']);
    expect(find.text('Add a slow playback button to replay the last tutor sentence'), findsOneWidget);
  });

  test('BrainCallController streams 16kHz mic PCM, plays 24kHz server PCM, handles transcripts and barge-in', () async {
    final loginHttp = MockClient((request) async {
      return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
    });
    final session = BrainSession(client: CerebroClient(httpClient: loginHttp), identity: _FakeIdentity());
    await session.signIn();

    final fakeWs = _FakeWebSocketChannel();
    final fakeMic = _FakeMic();
    final fakeSpeaker = _FakeSpeaker();
    Uri? connectedUri;
    Map<String, String>? connectedHeaders;

    final controller = BrainCallController(
      session: session,
      incomingCallId: 'call-99',
      wsConnector: (uri, headers) {
        connectedUri = uri;
        connectedHeaders = headers;
        return fakeWs;
      },
      mic: fakeMic,
      speaker: fakeSpeaker,
    );

    await controller.start();
    expect(connectedUri?.scheme, 'wss');
    expect(connectedUri?.path, '/api/apps/talkbuddy/voice');
    expect(connectedUri?.queryParameters['callId'], 'call-99');
    expect(connectedHeaders?['Authorization'], 'Bearer brain-tok');

    // Server ready transitions to active
    fakeWs.incoming.add(jsonEncode({'type': 'ready', 'callId': 'call-99', 'reason': 'Build v3 ready'}));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(controller.status, BrainCallStatus.active);
    expect(controller.reason, 'Build v3 ready');

    // Mic audio forwards over WebSocket unless muted
    final micChunk = Uint8List.fromList([1, 2, 3, 4]);
    fakeMic.emitAudio(micChunk);
    await Future<void>.delayed(Duration.zero);
    controller.toggleMute();
    fakeMic.emitAudio(Uint8List.fromList([5, 6]));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(fakeWs.sent.whereType<Uint8List>().length, 1);

    // Server 24kHz PCM streams to speaker, transcripts & tool_events appear, interrupted triggers barge-in
    fakeWs.incoming.add(Uint8List.fromList([9, 8, 7, 6]));
    fakeWs.incoming.add(jsonEncode({'type': 'transcript', 'role': 'agent', 'text': 'Tu build v3 ya quedó listo.'}));
    fakeWs.incoming.add(jsonEncode({'type': 'tool_event', 'summary': 'Request #7: approved'}));
    fakeWs.incoming.add(jsonEncode({'type': 'interrupted'}));
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(fakeSpeaker.startedSampleRate, 24000);
    expect(fakeSpeaker.written.length, 1);
    expect(fakeSpeaker.interrupts, 1);
    expect(controller.transcript.length, 2);
    expect(controller.transcript.last.role, 'tool');

    await controller.hangUp();
    expect(controller.status, BrainCallStatus.ended);
    controller.dispose();
  });

  test('BrainSession caches fresh Google ID token, deduplicates refreshes, and times out stalled silent auth', () async {
    final loginHttp = MockClient((request) async {
      return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
    });

    // Regression: concurrent calls right after signIn() must reuse the fresh token without hitting Credential Manager
    final freshJwt = _jwtWithExp(DateTime.now().add(const Duration(minutes: 50)));
    final id1 = _FakeIdentity(interactiveToken: freshJwt);
    final s1 = BrainSession(client: CerebroClient(httpClient: loginHttp), identity: id1);
    await s1.signIn();

    final tokens = await Future.wait([
      s1.freshGoogleIdToken(),
      s1.freshGoogleIdToken(),
      s1.freshGoogleIdToken(),
    ]);
    expect(tokens, [freshJwt, freshJwt, freshJwt]);
    expect(id1.silentCalls, 0);

    // Concurrent calls when token is expired deduplicate into one silentIdToken() call
    final expiredJwt = _jwtWithExp(DateTime.now().subtract(const Duration(minutes: 1)));
    final refreshedJwt = _jwtWithExp(DateTime.now().add(const Duration(minutes: 55)));
    final gate = Completer<String?>();
    final id2 = _FakeIdentity(interactiveToken: expiredJwt, onSilent: () => gate.future);
    final s2 = BrainSession(client: CerebroClient(httpClient: loginHttp), identity: id2);
    await s2.signIn();

    final pending = Future.wait([s2.freshGoogleIdToken(), s2.freshGoogleIdToken(), s2.freshGoogleIdToken()]);
    gate.complete(refreshedJwt);
    expect(await pending, [refreshedJwt, refreshedJwt, refreshedJwt]);
    expect(id2.silentCalls, 1);

    // Stalled silentIdToken() times out cleanly instead of hanging HomeScreen forever
    final stuck = Completer<String?>();
    final id3 = _FakeIdentity(onSilent: () => stuck.future);
    final s3 = BrainSession(
      client: CerebroClient(httpClient: loginHttp),
      identity: id3,
      silentTimeout: const Duration(milliseconds: 30),
    );
    expect(await s3.freshGoogleIdToken(), isNull);
    expect(id3.silentCalls, 1);
  });

  testWidgets('Incoming call with autoStart=false shows Answer/Decline ringing UI and only connects when answered', (tester) async {
    final loginHttp = MockClient((request) async {
      return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
    });
    final session = BrainSession(client: CerebroClient(httpClient: loginHttp), identity: _FakeIdentity());
    await tester.runAsync(session.signIn);

    var answered = 0;
    var declined = 0;
    var wsOpens = 0;
    final fakeChannel = _FakeWebSocketChannel();
    final controller = BrainCallController(
      session: session,
      incomingCallId: 'call-ring-1',
      initialReason: 'Version 4 is ready to test',
      mic: _FakeMic(),
      speaker: _FakeSpeaker(),
      wsConnector: (uri, headers) {
        wsOpens++;
        return fakeChannel;
      },
    );

    // Regression: fullScreenIntent launches ringing screen without auto-answering or opening WebSocket
    await tester.pumpWidget(MaterialApp(
      home: BrainCallScreen(
        incomingCallId: 'call-ring-1',
        initialReason: 'Version 4 is ready to test',
        controller: controller,
        autoStart: false,
        onAnswer: () => answered++,
        onDecline: () => declined++,
      ),
    ));
    await tester.pump();

    expect(find.text('Incoming Cerebro Call'), findsOneWidget);
    expect(find.byKey(const Key('brain-call-answer')), findsOneWidget);
    expect(find.byKey(const Key('brain-call-decline')), findsOneWidget);
    expect(wsOpens, 0);
    expect(answered, 0);

    // Tapping Answer stops ringer via callback and connects to Cerebro
    await tester.tap(find.byKey(const Key('brain-call-answer')));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();

    expect(answered, 1);
    expect(declined, 0);
    expect(wsOpens, 1);
    expect(find.byKey(const Key('brain-call-answer')), findsNothing);

    await tester.runAsync(controller.hangUp);
    controller.dispose();
  });

  testWidgets('Declining a ringing incoming call invokes onDecline without connecting', (tester) async {
    final loginHttp = MockClient((request) async {
      return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
    });
    final session = BrainSession(client: CerebroClient(httpClient: loginHttp), identity: _FakeIdentity());
    await tester.runAsync(session.signIn);

    var declined = 0;
    var wsOpens = 0;
    final controller = BrainCallController(
      session: session,
      incomingCallId: 'call-ring-2',
      initialReason: 'Build failed',
      mic: _FakeMic(),
      speaker: _FakeSpeaker(),
      wsConnector: (uri, headers) {
        wsOpens++;
        return _FakeWebSocketChannel();
      },
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => BrainCallScreen(
                  incomingCallId: 'call-ring-2',
                  initialReason: 'Build failed',
                  controller: controller,
                  autoStart: false,
                  onDecline: () => declined++,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byKey(const Key('brain-call-decline')), findsOneWidget);
    await tester.tap(find.byKey(const Key('brain-call-decline')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(declined, 1);
    expect(wsOpens, 0);
    expect(find.text('Open'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('CoreShell displays update badge and download menu item when newer APK exists on Cerebro', (tester) async {
    Uri? openedUrl;
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/login/google') {
        return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
      }
      if (request.url.path == '/api/apps') {
        return http.Response(
          jsonEncode({
            'apps': [
              {
                'slug': 'talkbuddy',
                'name': 'TalkBuddy',
                'latest': {'versionCode': 6, 'commit': 'def5678', 'createdAt': 1796900000000},
              },
            ],
          }),
          200,
        );
      }
      if (request.url.path == '/api/apps/talkbuddy/download-link') {
        return http.Response(jsonEncode({'url': 'https://cerebro.valdoh.com/dl/tok123'}), 200);
      }
      return http.Response('not found', 404);
    });

    final session = BrainSession(client: CerebroClient(httpClient: mockHttp), identity: _FakeIdentity());

    await tester.pumpWidget(CoreShell(
      title: 'TalkBuddy',
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      session: session,
      requireAuth: true,
      installedVersionCode: 5,
      openUrl: (u) async {
        openedUrl = u;
        return true;
      },
      home: const Scaffold(body: Center(child: Text('Tutor Home'))),
    ));
    await tester.pumpAndSettle();

    // Sign in -> checks /api/apps and shows v6 badge on the floating Cerebro button
    await tester.tap(find.byKey(const Key('core-sign-in')));
    await tester.pumpAndSettle();

    final badge = tester.widget<Badge>(find.byKey(const Key('core-update-badge')));
    expect(badge.isLabelVisible, isTrue);
    expect(find.text('v6'), findsOneWidget);

    // Tapping the floating button shows the update menu option and opens the APK download link
    await tester.tap(find.byKey(const Key('core-suggestions')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('core-menu-update')), findsOneWidget);
    expect(find.text('Nueva versión disponible (v6)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('core-menu-update')));
    await tester.pumpAndSettle();
    expect(openedUrl.toString(), 'https://cerebro.valdoh.com/dl/tok123');
  });

  testWidgets('RecentRequestsScreen lets admin force a rejected/discarded request with extra comments', (tester) async {
    String? sentNotes;
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/login/google') {
        return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
      }
      if (request.url.path == '/api/apps/talkbuddy/requests' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'requests': [
              {
                'id': 42,
                'text': 'Agregar filtro rapido en el menu',
                'status': 'discarded',
                'statusLabel': 'Descartada',
                'reason': 'Necesita tocar el core protegido.',
                'forceable': true,
                'createdAt': 1796900000000,
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.url.path == '/api/apps/talkbuddy/requests/42/force' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sentNotes = body['notes'] as String?;
        return http.Response(
          jsonEncode({
            'request': {
              'id': 42,
              'text': 'Agregar filtro rapido en el menu\n\nComentarios extra: ${sentNotes ?? ''}',
              'status': 'approved',
              'statusLabel': 'Aprobada',
              'forceable': false,
              'createdAt': 1796900000000,
            },
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('not found', 404);
    });

    final session = BrainSession(client: CerebroClient(httpClient: mockHttp), identity: _FakeIdentity());
    await session.signIn();

    await tester.pumpWidget(CoreScope(
      session: session,
      child: const MaterialApp(home: RecentRequestsScreen()),
    ));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Descartada'), findsOneWidget);
    expect(find.byKey(const Key('request-force-42')), findsOneWidget);

    await tester.tap(find.byKey(const Key('request-force-42')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Necesita tocar el core protegido.'), findsWidgets);
    await tester.enterText(find.byKey(const Key('force-notes-input')), 'Sí, autorizo tocar el menú flotante.');
    await tester.tap(find.byKey(const Key('force-confirm-button')));
    await tester.pumpAndSettle();

    expect(sentNotes, 'Sí, autorizo tocar el menú flotante.');
    expect(find.text('Aprobada'), findsOneWidget);
    expect(find.byKey(const Key('request-force-42')), findsNothing);
  });

  testWidgets('Answering a new incoming call while a previous call screen is open replaces it and connects', (tester) async {
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/login/google') {
        return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
      }
      if (request.url.path == '/api/apps') {
        return http.Response(jsonEncode({'apps': []}), 200);
      }
      return http.Response('not found', 404);
    });

    final session = BrainSession(client: CerebroClient(httpClient: mockHttp), identity: _FakeIdentity());
    final push = _TestPushBridge();
    final openedCalls = <String?>[];

    await tester.pumpWidget(CoreShell(
      title: 'TalkBuddy',
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      session: session,
      pushBridge: push,
      requireAuth: true,
      callScreenBuilder: ({String? incomingCallId, String? initialReason}) {
        openedCalls.add(incomingCallId);
        return Scaffold(
          body: Center(child: Text('Call:${incomingCallId ?? 'outbound'}:${initialReason ?? ''}')),
        );
      },
      home: const Scaffold(body: Center(child: Text('Tutor Home'))),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('core-sign-in')));
    await tester.pumpAndSettle();

    // Open an initial outbound call
    await tester.tap(find.byKey(const Key('core-suggestions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('core-menu-call')));
    await tester.pumpAndSettle();
    expect(find.text('Call:outbound:'), findsOneWidget);

    // Regression: a new incoming call answered while the previous call screen is still open must replace it
    push.emitIncoming(const IncomingBrainCall(
      callId: 'call-fail-2',
      reason: 'No se pudo implementar',
      triggerEvent: 'discarded',
      autoAnswer: true,
    ));
    await tester.pumpAndSettle();

    expect(openedCalls, [null, 'call-fail-2']);
    expect(find.text('Call:call-fail-2:No se pudo implementar'), findsOneWidget);
    expect(find.text('Call:outbound:'), findsNothing);
  });

  testWidgets('BrainCallScreen auto-closes cleanly after remote hangup', (tester) async {
    final loginHttp = MockClient((request) async {
      return http.Response(jsonEncode({'token': 'brain-tok', 'user': {'name': 'Osvaldo'}}), 200);
    });
    final session = BrainSession(client: CerebroClient(httpClient: loginHttp), identity: _FakeIdentity());
    await tester.runAsync(session.signIn);

    final fakeWs = _FakeWebSocketChannel();
    final controller = BrainCallController(
      session: session,
      mic: _FakeMic(),
      speaker: _FakeSpeaker(),
      wsConnector: (_, __) => fakeWs,
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => BrainCallScreen(
                  controller: controller,
                  autoCloseDelay: const Duration(milliseconds: 50),
                ),
              ),
            ),
            child: const Text('Start Call'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Start Call'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();

    fakeWs.incoming.add(jsonEncode({'type': 'ready', 'callId': 'c1'}));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(controller.status, BrainCallStatus.active);
    expect(find.text('Cerebro Call'), findsOneWidget);

    // Server ends the call after confirming the request -> screen auto-pops back home
    fakeWs.incoming.add(jsonEncode({'type': 'ended', 'reason': 'request_submitted'}));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(controller.status, BrainCallStatus.ended);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Start Call'), findsOneWidget);
    expect(find.text('Cerebro Call'), findsNothing);
    controller.dispose();
  });
}

class _TestPushBridge extends BrainPushBridge {
  void Function(IncomingBrainCall call)? _handler;

  @override
  void attach({
    required BrainSession session,
    required void Function(IncomingBrainCall call) onIncomingCall,
    void Function(String callId)? onCallDeclined,
  }) {
    _handler = onIncomingCall;
  }

  @override
  void detach() {
    _handler = null;
  }

  @override
  Future<void> syncRegistration() async {}

  @override
  Future<void> checkPendingIncomingCall() async {}

  @override
  Future<void> stopRinger() async {}

  void emitIncoming(IncomingBrainCall call) => _handler?.call(call);
}
