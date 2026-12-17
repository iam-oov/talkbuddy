import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth/brain_session.dart';
import 'cerebro_button.dart';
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
  Route<void>? _activeCallRoute;
  String? _ringingCallId;
  VoidCallback? _answerRingingCall;
  int? _installedVersionCode;
  CerebroBuild? _availableUpdate;
  bool _checkingUpdate = false;
  late final CerebroController _cerebro = CerebroController(onOpen: _openMenu);
  late final CerebroRouteObserver _routeObserver = CerebroRouteObserver(_cerebro);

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
    _cerebro.dispose();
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
      _cerebro.updateVersion = null;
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
        _cerebro.updateVersion = next?.versionCode;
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

  void _openCall({
    String? incomingCallId,
    String? initialReason,
    bool autoStart = true,
    bool replaceActive = false,
  }) {
    if (_inBrainCall && !replaceActive) return;
    final nav = _navigator.currentState;
    if (nav == null) return;
    final previousRoute = _activeCallRoute;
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
    final route = MaterialPageRoute<void>(builder: (_) => page);
    _activeCallRoute = route;
    Future<void> pending;
    if (replaceActive && previousRoute != null && previousRoute.isActive) {
      if (previousRoute.isCurrent) {
        pending = nav.pushReplacement<void, void>(route);
      } else {
        nav.removeRoute(previousRoute);
        pending = nav.push<void>(route);
      }
    } else {
      pending = nav.push<void>(route);
    }
    pending.whenComplete(() {
      if (_activeCallRoute != route) return;
      _activeCallRoute = null;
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
      isScrollControlled: true,
      builder: (sheetContext) => _CerebroMenu(
        update: update,
        onPick: (choice) => Navigator.of(sheetContext).pop(choice),
      ),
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
      replaceActive: _inBrainCall,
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
      child: CerebroScope(
        controller: _cerebro,
        child: MaterialApp(
        navigatorKey: _navigator,
        navigatorObservers: [_routeObserver],
        title: widget.title,
        debugShowCheckedModeBanner: false,
        theme: widget.theme,
        darkTheme: widget.darkTheme,
        home: widget.requireAuth ? _AuthGate(title: widget.title, child: widget.home) : widget.home,
        builder: (context, child) => _CoreFrame(
          controller: _cerebro,
          showWhenSignedInOnly: widget.requireAuth,
          child: child!,
        ),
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
    required this.controller,
    required this.showWhenSignedInOnly,
    required this.child,
  });

  final CerebroController controller;
  final bool showWhenSignedInOnly;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final signedIn = CoreScope.of(context).status == SessionStatus.signedIn;
    final allowed = !showWhenSignedInOnly || signedIn;
    final inset = MediaQuery.paddingOf(context);
    return Stack(
      children: [
        child,
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (!allowed || !controller.showFloating) return const SizedBox.shrink();
            final update = controller.updateVersion;
            return Positioned(
              left: 16 + inset.left,
              bottom: 84 + inset.bottom,
              child: Semantics(
                label: update != null ? 'Cerebro (new version v$update)' : 'Cerebro',
                button: true,
                child: Badge(
                  key: const Key('core-update-badge'),
                  isLabelVisible: update != null,
                  label: Text(update != null ? 'v$update' : ''),
                  child: FloatingActionButton.small(
                    key: const Key('core-suggestions'),
                    heroTag: null,
                    onPressed: controller.onOpen,
                    child: const Icon(Icons.tips_and_updates_rounded),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _CerebroMenu extends StatelessWidget {
  const _CerebroMenu({required this.update, required this.onPick});

  final CerebroBuild? update;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pending = update;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cerebro', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    'Pide cambios para tu versión de la app.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (pending != null)
              _MenuTile(
                key: const Key('core-menu-update'),
                icon: Icons.system_update_alt_rounded,
                title: 'Nueva versión disponible (v${pending.versionCode})',
                subtitle: 'Toca para descargar el APK actualizado',
                highlighted: true,
                onTap: () => onPick('update'),
              ),
            _MenuTile(
              key: const Key('core-menu-call'),
              icon: Icons.call_rounded,
              title: 'Hablar con Cerebro',
              subtitle: 'Cuéntale por voz qué quieres cambiar',
              onTap: () => onPick('call'),
            ),
            _MenuTile(
              key: const Key('core-menu-status'),
              icon: Icons.list_alt_rounded,
              title: 'Mis solicitudes',
              subtitle: 'Estado de las últimas 5',
              onTap: () => onPick('status'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      minVerticalPadding: 12,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      tileColor: highlighted ? scheme.primaryContainer.withValues(alpha: 0.45) : null,
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: highlighted ? scheme.primary : scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: highlighted ? scheme.onPrimary : scheme.onSecondaryContainer),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle),
      trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
    );
  }
}
