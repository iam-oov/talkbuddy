import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models.dart';

class AgentOrb extends StatefulWidget {
  const AgentOrb({
    super.key,
    required this.state,
    required this.phase,
    required this.isStretched,
  });

  final SessionState state;
  final String phase;
  final bool isStretched;

  @override
  State<AgentOrb> createState() => _AgentOrbState();
}

class _AgentOrbState extends State<AgentOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _accentColor(scheme);
    final iconColor = _iconColor(scheme);
    final icon = _stateIcon();

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final wave = math.sin(t * math.pi * 2);
        final pulse = switch (widget.state) {
          SessionState.speaking => 1.0 + 0.08 * wave,
          SessionState.listening => 1.0 + 0.035 * wave,
          SessionState.thinking => 1.0 + 0.05 * math.sin(t * math.pi * 4),
          _ => 1.0,
        };
        final ringScale = widget.state == SessionState.speaking
            ? 1.0 + 0.36 * t
            : 1.0 + 0.20 * ((wave + 1) / 2);
        final ringAlpha = widget.state == SessionState.speaking
            ? (1.0 - t) * 0.40
            : 0.16;

        return SizedBox(
          width: 144,
          height: 144,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: ringScale,
                child: Container(
                  width: 106,
                  height: 106,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accent.withValues(alpha: ringAlpha),
                      width: 2.5,
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: 1.0 + 0.12 * ((wave + 1) / 2),
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent.withValues(alpha: 0.12),
                  ),
                ),
              ),
              Transform.scale(
                scale: pulse,
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        accent.withValues(alpha: 0.92),
                        accent.withValues(alpha: 0.65),
                      ],
                      center: const Alignment(-0.25, -0.25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.35),
                        blurRadius: 24,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                  child: Icon(icon, size: 34, color: iconColor),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _accentColor(ColorScheme scheme) {
    if (widget.phase == 'micro_drill') return scheme.tertiary;
    if (widget.isStretched) return AppTheme.stretchAccent(scheme.brightness);
    return switch (widget.state) {
      SessionState.speaking => scheme.primary,
      SessionState.thinking => scheme.secondary,
      SessionState.listening => AppTheme.listeningAccent(scheme.brightness),
      _ => scheme.outline,
    };
  }

  Color _iconColor(ColorScheme scheme) {
    if (widget.phase == 'micro_drill') return scheme.onTertiary;
    if (widget.isStretched) return AppTheme.onStretchAccent(scheme.brightness);
    return switch (widget.state) {
      SessionState.speaking => scheme.onPrimary,
      SessionState.thinking => scheme.onSecondary,
      SessionState.listening => AppTheme.onListeningAccent(scheme.brightness),
      _ => scheme.surface,
    };
  }

  IconData _stateIcon() {
    if (widget.phase == 'micro_drill') return Icons.replay_rounded;
    return switch (widget.state) {
      SessionState.speaking => Icons.graphic_eq_rounded,
      SessionState.thinking => Icons.auto_awesome_rounded,
      SessionState.listening => Icons.mic_rounded,
      SessionState.connecting => Icons.sync_rounded,
      SessionState.offline => Icons.call_end_rounded,
    };
  }
}
