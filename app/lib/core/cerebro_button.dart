import 'package:flutter/material.dart';

class CerebroController extends ChangeNotifier {
  CerebroController({required this.onOpen});

  final VoidCallback onOpen;
  int _inlineButtons = 0;
  int _hiders = 0;
  int _routeDepth = 0;
  int? _updateVersion;
  bool _disposed = false;

  int? get updateVersion => _updateVersion;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  bool get showFloating => _inlineButtons == 0 && _hiders == 0 && _routeDepth <= 1;

  set updateVersion(int? value) {
    if (_disposed || value == _updateVersion) return;
    _updateVersion = value;
    notifyListeners();
  }

  void _change(void Function() apply) {
    if (_disposed) return;
    apply();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  void _routesChanged(int depth) => _change(() => _routeDepth = depth);
}

class CerebroScope extends InheritedNotifier<CerebroController> {
  const CerebroScope({super.key, required CerebroController controller, required super.child})
      : super(notifier: controller);

  static CerebroController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CerebroScope>()?.notifier;
}

class CerebroRouteObserver extends NavigatorObserver {
  CerebroRouteObserver(this.controller);

  final CerebroController controller;
  int _depth = 0;

  void _set(int depth) {
    _depth = depth < 0 ? 0 : depth;
    controller._routesChanged(_depth);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(_depth + 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(_depth - 1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(_depth - 1);
}

class CerebroButton extends StatefulWidget {
  const CerebroButton({super.key});

  @override
  State<CerebroButton> createState() => _CerebroButtonState();
}

class _CerebroButtonState extends State<CerebroButton> {
  CerebroController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = CerebroScope.maybeOf(context);
    if (identical(next, _controller)) return;
    _controller?._change(() => _controller!._inlineButtons--);
    _controller = next;
    _controller?._change(() => _controller!._inlineButtons++);
  }

  @override
  void dispose() {
    _controller?._change(() => _controller!._inlineButtons--);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();
    final update = controller.updateVersion;
    return Badge(
      key: const Key('core-update-badge-inline'),
      isLabelVisible: update != null,
      label: Text(update != null ? 'v$update' : ''),
      offset: const Offset(-2, 4),
      child: IconButton(
        key: const Key('core-suggestions-inline'),
        tooltip: update != null ? 'Cerebro · new version v$update' : 'Cerebro',
        onPressed: controller.onOpen,
        icon: const Icon(Icons.tips_and_updates_rounded),
      ),
    );
  }
}

class CerebroHidden extends StatefulWidget {
  const CerebroHidden({super.key, required this.child});

  final Widget child;

  @override
  State<CerebroHidden> createState() => _CerebroHiddenState();
}

class _CerebroHiddenState extends State<CerebroHidden> {
  CerebroController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = CerebroScope.maybeOf(context);
    if (identical(next, _controller)) return;
    _controller?._change(() => _controller!._hiders--);
    _controller = next;
    _controller?._change(() => _controller!._hiders++);
  }

  @override
  void dispose() {
    _controller?._change(() => _controller!._hiders--);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
