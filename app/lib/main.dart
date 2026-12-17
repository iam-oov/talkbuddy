import 'package:flutter/material.dart';

import 'core/cerebro_button.dart';
import 'core/core_scope.dart';
import 'core/core_shell.dart';
import 'session/session_controller.dart';
import 'ui/call_screen.dart';
import 'ui/home_screen.dart';
import 'ui/recap_screen.dart';

void main() => runApp(const TalkBuddyApp());

abstract final class AppTheme {
  static const seed = Color(0xFF3279F9);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light).copyWith(
      primary: const Color(0xFF1A62E8),
      onPrimary: Colors.white,
      surface: const Color(0xFFFBFCFF),
    );
    return ThemeData(colorScheme: scheme);
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark).copyWith(
      primary: const Color(0xFF8AB4F8),
      onPrimary: const Color(0xFF062E6F),
      surface: const Color(0xFF0E0F13),
      surfaceContainerLowest: const Color(0xFF08090C),
      surfaceContainerLow: const Color(0xFF14161B),
      surfaceContainer: const Color(0xFF181A20),
      surfaceContainerHigh: const Color(0xFF1F2229),
      surfaceContainerHighest: const Color(0xFF272A33),
    );
    return ThemeData(colorScheme: scheme);
  }
}

class TalkBuddyApp extends StatelessWidget {
  const TalkBuddyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return CoreShell(
      title: 'TalkBuddy',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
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
