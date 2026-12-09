import 'package:flutter/material.dart';

import 'auth/brain_session.dart';
import 'auth/identity_provider.dart';
import 'core_scope.dart';
import 'mailbox/cerebro_client.dart';
import 'mailbox/mailbox_screen.dart';
import 'sign_in_screen.dart';
import 'widgets.dart';

const skipGoogleAuth = bool.fromEnvironment('SKIP_GOOGLE_AUTH');

class CoreShell extends StatefulWidget {
  const CoreShell({
    super.key,
    required this.title,
    required this.home,
    required this.theme,
    required this.darkTheme,
    this.session,
    this.requireAuth = !skipGoogleAuth,
  });

  final String title;
  final Widget home;
  final ThemeData theme;
  final ThemeData darkTheme;
  final BrainSession? session;
  final bool requireAuth;

  @override
  State<CoreShell> createState() => _CoreShellState();
}

class _CoreShellState extends State<CoreShell> {
  final _navigator = GlobalKey<NavigatorState>();
  late final BrainSession _session =
      widget.session ?? BrainSession(client: CerebroClient(), identity: GoogleIdentityProvider());

  @override
  void initState() {
    super.initState();
    if (widget.requireAuth) {
      _session.restore();
    }
  }

  @override
  Widget build(BuildContext context) {
    return CoreScope(
      session: _session,
      child: MaterialApp(
        navigatorKey: _navigator,
        title: widget.title,
        debugShowCheckedModeBanner: false,
        theme: widget.theme,
        darkTheme: widget.darkTheme,
        home: widget.requireAuth ? _AuthGate(title: widget.title, child: widget.home) : widget.home,
        builder: (context, child) => _CoreFrame(
          navigator: _navigator,
          showWhenSignedInOnly: widget.requireAuth,
          child: child!,
        ),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return switch (CoreScope.of(context).status) {
      SessionStatus.signedIn => child,
      SessionStatus.signedOut => SignInScreen(title: title),
      SessionStatus.loading => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView(children: const [CoreProgressCard(text: 'Signing in…')]),
        ),
    };
  }
}

class _CoreFrame extends StatelessWidget {
  const _CoreFrame({
    required this.navigator,
    required this.showWhenSignedInOnly,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigator;
  final bool showWhenSignedInOnly;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final signedIn = CoreScope.of(context).status == SessionStatus.signedIn;
    final showButton = !showWhenSignedInOnly || signedIn;
    final inset = MediaQuery.paddingOf(context);
    return Stack(
      children: [
        child,
        if (showButton)
          Positioned(
            left: 16 + inset.left,
            bottom: 84 + inset.bottom,
            child: Semantics(
              label: 'Suggestions',
              button: true,
              child: FloatingActionButton.small(
                key: const Key('core-suggestions'),
                heroTag: null,
                onPressed: () => navigator.currentState?.push(
                  MaterialPageRoute<void>(builder: (_) => const MailboxScreen()),
                ),
                child: const Icon(Icons.lightbulb_outline),
              ),
            ),
          ),
      ],
    );
  }
}
