import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:talkbuddy/core/auth/brain_session.dart';
import 'package:talkbuddy/core/auth/identity_provider.dart';
import 'package:talkbuddy/core/core_shell.dart';
import 'package:talkbuddy/core/mailbox/cerebro_client.dart';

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
      home: const Scaffold(body: Center(child: Text('Tutor Home'))),
    ));
    await tester.pumpAndSettle();

    // Signed out initially -> Sign-In gate shown, no Suggestions button yet
    expect(find.byKey(const Key('core-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('core-suggestions')), findsNothing);

    // Tap Sign in with Google -> enters Tutor Home & reveals floating Suggestions button
    await tester.tap(find.byKey(const Key('core-sign-in')));
    await tester.pumpAndSettle();

    expect(find.text('Tutor Home'), findsOneWidget);
    expect(find.byKey(const Key('core-suggestions')), findsOneWidget);

    // Open Mailbox and submit a suggestion to coordinating-brain
    await tester.tap(find.byKey(const Key('core-suggestions')));
    await tester.pumpAndSettle();

    expect(find.text('Suggestions'), findsOneWidget);
    expect(find.byKey(const Key('mailbox-download')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('mailbox-input')), 'Add a slow playback button to replay the last tutor sentence');
    await tester.tap(find.byKey(const Key('mailbox-send')));
    await tester.pumpAndSettle();

    expect(sentTexts, ['Add a slow playback button to replay the last tutor sentence']);
    expect(find.text('Add a slow playback button to replay the last tutor sentence'), findsOneWidget);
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
}
