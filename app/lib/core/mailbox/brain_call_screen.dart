import 'dart:async';

import 'package:flutter/material.dart';

import '../core_scope.dart';
import 'brain_call_controller.dart';
import 'mailbox_screen.dart';

class BrainCallScreen extends StatefulWidget {
  const BrainCallScreen({
    super.key,
    this.incomingCallId,
    this.initialReason,
    this.controller,
    this.autoStart = true,
    this.onReadyToAnswer,
    this.onAnswer,
    this.onDecline,
    this.autoCloseDelay = const Duration(milliseconds: 1200),
  });

  final String? incomingCallId;
  final String? initialReason;
  final BrainCallController? controller;
  final bool autoStart;
  final void Function(VoidCallback answer)? onReadyToAnswer;
  final VoidCallback? onAnswer;
  final VoidCallback? onDecline;
  final Duration? autoCloseDelay;

  @override
  State<BrainCallScreen> createState() => _BrainCallScreenState();
}

class _BrainCallScreenState extends State<BrainCallScreen> with SingleTickerProviderStateMixin {
  BrainCallController? _controller;
  bool _ownsController = false;
  bool _resolvedIncoming = false;
  Timer? _autoCloseTimer;
  final ScrollController _scroll = ScrollController();
  int _seenCount = 0;
  String _seenLastText = '';
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    if (widget.controller != null) {
      _controller = widget.controller;
      _ownsController = false;
    } else {
      _controller = BrainCallController(
        session: CoreScope.of(context),
        incomingCallId: widget.incomingCallId,
        initialReason: widget.initialReason,
      );
      _ownsController = true;
    }
    _controller!.addListener(_onControllerChanged);
    if (widget.autoStart) {
      _resolvedIncoming = true;
      _controller!.start();
    } else if (widget.incomingCallId != null) {
      widget.onReadyToAnswer?.call(_answerIncoming);
    }
  }

  void _answerIncoming() {
    if (_resolvedIncoming) return;
    _resolvedIncoming = true;
    widget.onAnswer?.call();
    _controller?.start();
  }

  void _declineIncoming() {
    if (!_resolvedIncoming) {
      _resolvedIncoming = true;
      widget.onDecline?.call();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _controller?.removeListener(_onControllerChanged);
    if (widget.incomingCallId != null && !_resolvedIncoming) {
      _resolvedIncoming = true;
      widget.onDecline?.call();
    }
    _pulse.dispose();
    _scroll.dispose();
    if (_ownsController) {
      _controller?.dispose();
    }
    super.dispose();
  }

  void _onControllerChanged() {
    final controller = _controller!;
    if (controller.status == BrainCallStatus.ended) {
      final delay = widget.autoCloseDelay;
      if (delay != null && _autoCloseTimer == null) {
        _autoCloseTimer = Timer(delay, () {
          if (mounted && _controller?.status == BrainCallStatus.ended && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        });
      }
    } else if (_autoCloseTimer != null) {
      _autoCloseTimer?.cancel();
      _autoCloseTimer = null;
    }
    final transcript = controller.transcript;
    final count = transcript.length;
    final lastText = transcript.isEmpty ? '' : transcript.last.text;
    if (count == _seenCount && lastText == _seenLastText) return;
    _seenCount = count;
    _seenLastText = lastText;
    if (count == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
  }

  void _scrollToEnd() {
    if (!mounted || !_scroll.hasClients) return;
    final target = _scroll.position.maxScrollExtent;
    if ((_scroll.offset - target).abs() < 1) return;
    _scroll.animateTo(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut).then((_) {
      if (mounted && _scroll.hasClients && _scroll.offset < _scroll.position.maxScrollExtent - 1) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _openTextMailbox() async {
    if (widget.incomingCallId != null && !_resolvedIncoming) {
      _resolvedIncoming = true;
      widget.onDecline?.call();
    }
    await _controller?.hangUp();
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const MailboxScreen()),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isLive = controller.status == BrainCallStatus.active;
        final isConnecting = controller.status == BrainCallStatus.connecting;
        final isRinging = widget.incomingCallId != null && !_resolvedIncoming && controller.status == BrainCallStatus.idle;

        final statusLabel = isRinging
            ? 'Incoming Cerebro Call'
            : switch (controller.status) {
                BrainCallStatus.connecting => 'Connecting to Cerebro…',
                BrainCallStatus.active => controller.muted
                    ? 'Muted · ${_formatDuration(controller.elapsed)}'
                    : controller.agentSpeaking
                        ? 'Cerebro speaking · ${_formatDuration(controller.elapsed)}'
                        : 'Listening · ${_formatDuration(controller.elapsed)}',
                BrainCallStatus.ended => 'Call ended',
                BrainCallStatus.error => 'Call unavailable',
                BrainCallStatus.idle => 'Ready to call Cerebro',
              };

        return Scaffold(
          appBar: AppBar(
            title: const Text('Cerebro Call'),
            actions: [
              IconButton(
                key: const Key('brain-call-text-mode'),
                tooltip: 'Type instead & APK history',
                onPressed: _openTextMailbox,
                icon: const Icon(Icons.keyboard_alt_outlined),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 12),
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) {
                    final scale = (isRinging || isLive || isConnecting) ? 0.94 + (_pulse.value * 0.12) : 1.0;
                    final orbColor = controller.status == BrainCallStatus.error
                        ? scheme.error
                        : isRinging
                            ? Colors.green.shade600
                            : controller.agentSpeaking
                                ? scheme.primary
                                : isLive
                                    ? scheme.tertiary
                                    : scheme.outline;
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: orbColor.withValues(alpha: 0.16),
                          border: Border.all(color: orbColor, width: 2.5),
                        ),
                        child: Icon(
                          controller.muted
                              ? Icons.mic_off_rounded
                              : controller.agentSpeaking
                                  ? Icons.graphic_eq_rounded
                                  : Icons.call_rounded,
                          size: 44,
                          color: orbColor,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  statusLabel,
                  key: const Key('brain-call-status'),
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (controller.reason.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                    child: Text(
                      controller.reason,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                if (controller.error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Card(
                      color: scheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            Text(
                              controller.error!,
                              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onErrorContainer),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),
                            FilledButton.tonalIcon(
                              key: const Key('brain-call-fallback-text'),
                              onPressed: _openTextMailbox,
                              icon: const Icon(Icons.keyboard_alt_outlined, size: 18),
                              label: const Text('Use text mailbox'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Expanded(
                  child: controller.transcript.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Text(
                              isRinging
                                  ? 'Tap Answer to connect with Cerebro and hear the update.'
                                  : 'Speak naturally to suggest features, report bugs, or check your latest APK build.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: controller.transcript.length,
                          itemBuilder: (context, index) {
                            final item = controller.transcript[index];
                            if (item.role == 'tool') {
                              return Center(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    item.text,
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: scheme.onSecondaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              );
                            }
                            final isUser = item.role == 'user';
                            return Align(
                              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                constraints: const BoxConstraints(maxWidth: 320),
                                decoration: BoxDecoration(
                                  color: isUser ? scheme.primaryContainer : scheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  item.text,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: isUser ? scheme.onPrimaryContainer : scheme.onSurface,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: isRinging
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton.filled(
                                  key: const Key('brain-call-decline'),
                                  style: IconButton.styleFrom(
                                    backgroundColor: scheme.error,
                                    foregroundColor: scheme.onError,
                                  ),
                                  onPressed: _declineIncoming,
                                  iconSize: 30,
                                  padding: const EdgeInsets.all(20),
                                  icon: const Icon(Icons.call_end_rounded),
                                ),
                                const SizedBox(height: 6),
                                Text('Decline', style: theme.textTheme.labelMedium),
                              ],
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton.filled(
                                  key: const Key('brain-call-answer'),
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.green.shade600,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: _answerIncoming,
                                  iconSize: 30,
                                  padding: const EdgeInsets.all(20),
                                  icon: const Icon(Icons.call_rounded),
                                ),
                                const SizedBox(height: 6),
                                Text('Answer', style: theme.textTheme.labelMedium),
                              ],
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            IconButton.filledTonal(
                              key: const Key('brain-call-mute'),
                              onPressed: isLive ? controller.toggleMute : null,
                              iconSize: 26,
                              padding: const EdgeInsets.all(16),
                              icon: Icon(controller.muted ? Icons.mic_off_rounded : Icons.mic_rounded),
                            ),
                            if (isLive || isConnecting)
                              IconButton.filled(
                                key: const Key('brain-call-hangup'),
                                style: IconButton.styleFrom(
                                  backgroundColor: scheme.error,
                                  foregroundColor: scheme.onError,
                                ),
                                onPressed: () async {
                                  await controller.hangUp();
                                  if (context.mounted) Navigator.of(context).pop();
                                },
                                iconSize: 30,
                                padding: const EdgeInsets.all(20),
                                icon: const Icon(Icons.call_end_rounded),
                              )
                            else
                              IconButton.filled(
                                key: const Key('brain-call-redial'),
                                onPressed: controller.start,
                                iconSize: 30,
                                padding: const EdgeInsets.all(20),
                                icon: const Icon(Icons.call_rounded),
                              ),
                            IconButton.filledTonal(
                              key: const Key('brain-call-open-mailbox'),
                              onPressed: _openTextMailbox,
                              iconSize: 26,
                              padding: const EdgeInsets.all(16),
                              icon: const Icon(Icons.chat_bubble_outline_rounded),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
