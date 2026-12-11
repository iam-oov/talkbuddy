import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth/brain_session.dart';
import 'auth/identity_provider.dart';
import 'core_scope.dart';
import 'mailbox/brain_call_screen.dart';
import 'mailbox/cerebro_client.dart';
import 'mailbox/mailbox_screen.dart';
import 'push/brain_push_bridge.dart';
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
    this.pushBridge,
    this.requireAuth = !skipGoogleAuth,
    this.callScreenBuilder,
    this.installedVersionCode,
    this.openUrl,
  });

  final String title;
  final Widget home;
  final ThemeData theme;
  final ThemeData darkTheme;
  final BrainSession? session;
  final BrainPushBridge? pushBridge;
  final bool requireAuth;
  final Widget Function({String? incomingCallId, String? initialReason})? callScreenBuilder;
  final int? installedVersionCode;
  final Future<bool> Function(Uri url)? openUrl;

  @override
  State<CoreShell> createState() => _CoreShellState();
}

class _CoreShellState extends State<CoreShell> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final BrainSession _session =
      widget.session ?? BrainSession(client: CerebroClient(), identity: GoogleIdentityProvider());
  late final BrainPushBridge _push = widget.pushBridge ?? BrainPushBridge();
  bool _inBrainCall = false;
  String? _ringingCallId;
  VoidCallback? _answerRingingCall;
  int? _installedVersionCode;
  CerebroBuild? _availableUpdate;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _push.attach(
      session: _session,
      onIncomingCall: _openIncomingCall,
      onCallDeclined: _onExternalDecline,
    );
    _session.addListener(_onSessionChange);
    if (widget.requireAuth) {
      _session.restore();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSessionChange);
    _push.detach();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _session.status == SessionStatus.signedIn) {
      _push.checkPendingIncomingCall();
      _checkForAppUpdate();
    }
  }

  void _onSessionChange() {
    if (_session.status == SessionStatus.signedIn) {
      _push.syncRegistration();
      _push.checkPendingIncomingCall();
      _checkForAppUpdate();
    } else if (_availableUpdate != null && mounted) {
      setState(() => _availableUpdate = null);
    }
  }

  Future<void> _checkForAppUpdate() async {
    if (_checkingUpdate || _session.status != SessionStatus.signedIn) return;
    _checkingUpdate = true;
    try {
      _installedVersionCode ??= widget.installedVersionCode ?? await _push.getInstalledVersionCode();
      final installed = _installedVersionCode;
      if (installed == null) return;
      final status = await _session.withToken(_session.client.appStatus);
      final latest = status.latest;
      final next = (latest != null && latest.versionCode > installed) ? latest : null;
      if (!mounted) return;
      if (next?.versionCode != _availableUpdate?.versionCode) {
        setState(() => _availableUpdate = next);
      }
    } catch (_) {
    } finally {
      _checkingUpdate = false;
    }
  }

  Future<void> _downloadLatestUpdate() async {
    try {
      final uri = await _session.withToken(_session.client.downloadLink);
      final opener = widget.openUrl ?? (u) => launchUrl(u, mode: LaunchMode.externalApplication);
      await opener(uri);
    } catch (_) {}
  }

  void _openCall({String? incomingCallId, String? initialReason, bool autoStart = true}) {
    if (_inBrainCall) return;
    _inBrainCall = true;
    if (autoStart) {
      _push.stopRinger();
      _ringingCallId = null;
      _answerRingingCall = null;
    } else {
      _ringingCallId = incomingCallId;
    }
    final page = widget.callScreenBuilder != null
        ? widget.callScreenBuilder!(incomingCallId: incomingCallId, initialReason: initialReason)
        : BrainCallScreen(
            incomingCallId: incomingCallId,
            initialReason: initialReason,
            autoStart: autoStart,
            onReadyToAnswer: autoStart ? null : (answer) => _answerRingingCall = answer,
            onAnswer: () {
              _ringingCallId = null;
              _answerRingingCall = null;
              _push.stopRinger();
            },
            onDecline: () {
              final id = incomingCallId;
              _ringingCallId = null;
              _answerRingingCall = null;
              if (id != null && id.isNotEmpty) {
                _push.declineCall(id);
              } else {
                _push.stopRinger();
              }
            },
          );
    _navigator.currentState?.push(MaterialPageRoute<void>(builder: (_) => page)).whenComplete(() {
      _inBrainCall = false;
      _ringingCallId = null;
      _answerRingingCall = null;
      _checkForAppUpdate();
    });
  }

  void _openRecentRequests() {
    _navigator.currentState
        ?.push(MaterialPageRoute<void>(builder: (_) => const RecentRequestsScreen()))
        .whenComplete(_checkForAppUpdate);
  }

  Future<void> _openMenu() async {
    final navContext = _navigator.currentContext;
    if (navContext == null || _inBrainCall) return;
    final update = _availableUpdate;
    final choice = await showModalBottomSheet<String>(
      context: navContext,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (update != null)
                ListTile(
                  key: const Key('core-menu-update'),
                  leading: Icon(Icons.system_update_alt_rounded, color: scheme.primary),
                  title: Text('Nueva versión disponible (v${update.versionCode})'),
                  subtitle: const Text('Toca para descargar el APK actualizado'),
                  trailing: const Icon(Icons.download_rounded),
                  onTap: () => Navigator.of(sheetContext).pop('update'),
                ),
              ListTile(
                key: const Key('core-menu-status'),
                leading: const Icon(Icons.list_alt_rounded),
                title: const Text('Ver estado de mis últimas 5 solicitudes'),
                onTap: () => Navigator.of(sheetContext).pop('status'),
              ),
              ListTile(
                key: const Key('core-menu-call'),
                leading: const Icon(Icons.call_rounded),
                title: const Text('Iniciar llamada'),
                onTap: () => Navigator.of(sheetContext).pop('call'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (choice == 'update') await _downloadLatestUpdate();
    if (choice == 'status') _openRecentRequests();
    if (choice == 'call') _openCall();
  }

  void _openIncomingCall(IncomingBrainCall call) {
    if (_session.status != SessionStatus.signedIn) return;
    if (_inBrainCall && _ringingCallId == call.callId) {
      if (call.autoAnswer) {
        _answerRingingCall?.call();
      }
      return;
    }
    _openCall(
      incomingCallId: call.callId,
      initialReason: call.reason,
      autoStart: call.autoAnswer,
    );
  }

  void _onExternalDecline(String callId) {
    if (_inBrainCall && _ringingCallId == callId) {
      _ringingCallId = null;
      _answerRingingCall = null;
      _navigator.currentState?.maybePop();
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
          onOpenCall: _openMenu,
          showWhenSignedInOnly: widget.requireAuth,
          availableUpdateVersion: _availableUpdate?.versionCode,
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
    required this.onOpenCall,
    required this.showWhenSignedInOnly,
    required this.availableUpdateVersion,
    required this.child,
  });

  final VoidCallback onOpenCall;
  final bool showWhenSignedInOnly;
  final int? availableUpdateVersion;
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
              label: availableUpdateVersion != null ? 'Call Cerebro (new version v$availableUpdateVersion)' : 'Call Cerebro',
              button: true,
              child: Badge(
                key: const Key('core-update-badge'),
                isLabelVisible: availableUpdateVersion != null,
                label: Text(availableUpdateVersion != null ? 'v$availableUpdateVersion' : ''),
                child: FloatingActionButton.small(
                  key: const Key('core-suggestions'),
                  heroTag: null,
                  onPressed: onOpenCall,
                  child: const Icon(Icons.call_rounded),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
