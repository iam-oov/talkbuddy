import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:talkbuddy/core/auth/brain_session.dart';
import 'package:talkbuddy/core/auth/identity_provider.dart';
import 'package:talkbuddy/core/core_scope.dart';
import 'package:talkbuddy/core/mailbox/cerebro_client.dart';
import 'package:talkbuddy/ui/download_apk_button.dart';

class _FakeIdentity implements IdentityProvider {
  @override
  Future<String> interactiveIdToken() async => 'id-token';

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> silentIdToken() async => null;
}

void main() {
  testWidgets('sin sesión muestra un aviso en español', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Center(child: DownloadApkButton())),
    ));

    expect(find.byTooltip('Descargar la última versión'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-download-apk')));
    await tester.pump();
    expect(find.text('Inicia sesión para descargar la última versión.'), findsOneWidget);
  });

  testWidgets('con sesión abre el enlace de descarga del APK', (tester) async {
    final client = CerebroClient(
      httpClient: MockClient((request) async {
        if (request.url.path == '/api/login/google') {
          return http.Response(jsonEncode({'token': 't1', 'user': {'name': 'Ana'}}), 200);
        }
        if (request.url.path.endsWith('/download-link')) {
          return http.Response(jsonEncode({'url': 'https://example.com/app.apk'}), 200);
        }
        return http.Response('{}', 404);
      }),
    );
    final session = BrainSession(client: client, identity: _FakeIdentity());
    await tester.runAsync(session.signIn);
    expect(session.status, SessionStatus.signedIn);

    Uri? opened;
    await tester.pumpWidget(CoreScope(
      session: session,
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: DownloadApkButton(openUrl: (uri) async {
              opened = uri;
              return true;
            }),
          ),
        ),
      ),
    ));

    await tester.tap(find.byKey(const Key('home-download-apk')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(opened, Uri.parse('https://example.com/app.apk'));
  });
}
