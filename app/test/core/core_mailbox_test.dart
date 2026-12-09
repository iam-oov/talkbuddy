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
  @override
  Future<String?> silentIdToken() async => null;

  @override
  Future<String> interactiveIdToken() async => 'fake-google-id-token';

  @override
  Future<void> signOut() async {}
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
}
