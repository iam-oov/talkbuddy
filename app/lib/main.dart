import 'package:flutter/material.dart';

import 'core/cerebro_button.dart';
import 'core/core_scope.dart';
import 'core/core_shell.dart';
import 'session/session_controller.dart';
import 'ui/call_screen.dart';
import 'ui/home_screen.dart';
import 'ui/recap_screen.dart';

void main() => runApp(const TalkBuddyApp());

class TalkBuddyApp extends StatelessWidget {
  const TalkBuddyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return CoreShell(
      title: 'TalkBuddy',
      theme: ThemeData(colorSchemeSeed: Colors.teal, brightness: Brightness.light),
      darkTheme: ThemeData(colorSchemeSeed: Colors.teal, brightness: Brightness.dark),
      home: const TalkBuddyRoot(),
    );
  }
}

class TalkBuddyRoot extends StatefulWidget {
  const TalkBuddyRoot({super.key});

  @override
  State<TalkBuddyRoot> createState() => _TalkBuddyRootState();
}

class _TalkBuddyRootState extends State<TalkBuddyRoot> {
  SessionController? _session;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_session != null) return;
    final brain = CoreScope.maybeOf(context);
    final controller = SessionController(tokenProvider: brain?.freshGoogleIdToken);
    _session = controller;
    controller.loadDashboard();
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session!;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (session.inCall) {
          return CerebroHidden(child: CallScreen(session: session));
        }
        if (session.lastRecap != null) {
          return CerebroHidden(
            child: RecapScreen(
              recap: session.lastRecap!,
              onDone: session.dismissRecap,
            ),
          );
        }
        return HomeScreen(session: session);
      },
    );
  }
}
