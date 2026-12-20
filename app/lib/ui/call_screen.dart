import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models.dart';
import '../session/session_controller.dart';
import 'agent_orb.dart';
import 'correction_card.dart';
import 'transcript_sheet.dart';
import 'voice_picker.dart';

class CallScreen extends StatelessWidget {
  const CallScreen({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final phase = session.livePhase;
    final currentPhase = phase?.phase ?? 'lesson';
    final isStretched = phase?.isStretched ?? false;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            _CallTopBar(session: session, phase: phase),
            if (session.error != null)
              MaterialBanner(
                backgroundColor: scheme.errorContainer,
                content: Text(session.error!),
                actions: [
                  TextButton(onPressed: () => session.start(), child: const Text('Retry')),
                ],
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    const SizedBox(height: 6),
                    AgentOrb(
                      state: session.endingCall ? SessionState.thinking : session.state,
                      phase: currentPhase,
                      isStretched: isStretched,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _statusLabel(session, phase),
                      style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _LiveCaptionArea(session: session),
                            _HintLifeline(session: session, phase: phase),
                            const SizedBox(height: 12),
                            _FocusCard(session: session, phase: phase),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _CallControls(session: session),
          ],
        ),
      ),
    );
  }

  String _statusLabel(SessionController session, LivePhaseState? phase) {
    if (session.endingCall) return 'Wrapping up & saving your recap…';
    if (phase?.phase == 'micro_drill' && session.state == SessionState.listening) {
      return 'Quick fix — say it out loud';
    }
    return switch (session.state) {
      SessionState.connecting => 'Connecting…',
      SessionState.listening => 'Listening',
      SessionState.thinking => 'Thinking…',
      SessionState.speaking => 'Speaking — talk to interrupt',
      SessionState.offline => 'Call ended',
    };
  }
}

class _CallTopBar extends StatelessWidget {
  const _CallTopBar({required this.session, required this.phase});

  final SessionController session;
  final LivePhaseState? phase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final phaseLabel = switch (phase?.phase) {
      'lesson' => 'Lesson',
      'drill' => 'Drill ${phase?.drillIndex ?? 1}/${phase?.drillTotal ?? 3}',
      'micro_drill' => 'Quick fix',
      'conversation' => 'Conversation',
      _ => 'Live Class',
    };

    final unitTitle = phase?.unitTitle ?? session.activeUnit?.title ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: phase?.phase == 'micro_drill' ? scheme.tertiaryContainer : scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  phaseLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: phase?.phase == 'micro_drill' ? scheme.onTertiaryContainer : scheme.onPrimaryContainer,
                  ),
                ),
              ),
              if (phase?.isStretched == true) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.stretchContainer(scheme.brightness),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bolt_rounded, size: 13, color: AppTheme.onStretchContainer(scheme.brightness)),
                      const SizedBox(width: 3),
                      Text(
                        'B1 Stretch',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppTheme.onStretchContainer(scheme.brightness),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              VoicePicker(session: session),
              IconButton(
                tooltip: 'Session transcript',
                onPressed: () => showTranscriptSheet(context, session.turns),
                icon: const Icon(Icons.history_rounded),
              ),
            ],
          ),
          if (unitTitle.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 8),
              child: Text(
                unitTitle,
                style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

class _LiveCaptionArea extends StatelessWidget {
  const _LiveCaptionArea({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final partial = session.partial.trim();
    final tutorLine = session.currentTutorLine;

    if (partial.isNotEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          partial,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    }

    if (!session.showSubtitles || tutorLine.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        tutorLine,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _HintLifeline extends StatelessWidget {
  const _HintLifeline({required this.session, required this.phase});

  final SessionController session;
  final LivePhaseState? phase;

  @override
  Widget build(BuildContext context) {
    final hints = session.currentHints;
    final eligiblePhase = phase?.phase == 'drill' || phase?.phase == 'conversation';
    final visible =
        eligiblePhase &&
        session.state == SessionState.listening &&
        session.partial.trim().isEmpty &&
        !session.endingCall &&
        hints != null &&
        hints.hints.isNotEmpty;

    if (!visible) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220);

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AnimatedSwitcher(
        duration: duration,
        child: session.hintRevealed
            ? Container(
                key: const Key('hint-lifeline-card'),
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.lightbulb_outline_rounded, size: 16, color: scheme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            hints.isStretched ? 'B1 starter' : 'Try saying',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    for (final item in hints.hints) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.isFull ? 'Example' : 'Starter',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.text,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: item.isFull ? FontWeight.w500 : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              )
            : Align(
                key: const Key('hint-lifeline-trigger'),
                alignment: Alignment.center,
                child: FilledButton.tonalIcon(
                  key: const Key('need-hint-button'),
                  onPressed: session.revealHint,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    elevation: 0,
                    backgroundColor: scheme.surfaceContainerHigh,
                    foregroundColor: scheme.onSurface,
                    side: BorderSide(color: scheme.outlineVariant),
                    shape: const StadiumBorder(),
                  ),
                  icon: Icon(Icons.lightbulb_outline_rounded, size: 18, color: scheme.primary),
                  label: const Text('Need a hint?'),
                ),
              ),
      ),
    );
  }
}

class _FocusCard extends StatelessWidget {
  const _FocusCard({required this.session, required this.phase});

  final SessionController session;
  final LivePhaseState? phase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (phase == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          'Preparing today\'s lesson…',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }

    if (phase!.phase == 'micro_drill' && phase!.microDrillTip != null) {
      final tip = phase!.microDrillTip!;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.tertiaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: scheme.tertiary.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.replay_rounded, size: 18, color: scheme.tertiary),
                const SizedBox(width: 8),
                Text(
                  'Quick spoken fix',
                  style: theme.textTheme.titleSmall?.copyWith(color: scheme.tertiary, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: tip.issue,
                  style: TextStyle(color: scheme.error, decoration: TextDecoration.lineThrough),
                ),
                const TextSpan(text: '  →  '),
                TextSpan(text: tip.fix, style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 6),
            Text(tip.why, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      );
    }

    if (phase!.phase == 'lesson' || phase!.phase == 'drill') {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (phase!.drillTotal != null)
              Row(
                children: [
                  for (var i = 1; i <= phase!.drillTotal!; i++) ...[
                    Expanded(
                      child: Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: (phase!.drillIndex ?? 0) >= i ? scheme.primary : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    if (i < phase!.drillTotal!) const SizedBox(width: 6),
                  ],
                ],
              ),
            if (phase!.drillPrompt != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    phase!.drillStatus == 'retry' ? Icons.refresh_rounded : Icons.record_voice_over_rounded,
                    size: 16,
                    color: phase!.drillStatus == 'retry' ? scheme.tertiary : scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    phase!.drillStatus == 'retry' ? 'Try once more' : 'Drill ${phase!.drillIndex} of ${phase!.drillTotal}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: phase!.drillStatus == 'retry' ? scheme.tertiary : scheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(phase!.drillPrompt!, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
            ],
            if (phase!.isStretched) ...[
              const SizedBox(height: 12),
              _StretchBanner(hint: phase!.stretchHint, connectors: phase!.stretchConnectors),
            ],
            const SizedBox(height: 12),
            for (final structure in phase!.structures) ...[
              Text(
                structure.pattern,
                style: theme.textTheme.labelLarge?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                structure.explanation,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              for (final example in structure.examples)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('“$example”', style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500)),
                ),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: session.skipToChat,
                icon: const Icon(Icons.skip_next_rounded, size: 18),
                label: const Text('Skip to chat'),
              ),
            ),
          ],
        ),
      );
    }

    final latestCard = session.latestCorrectionCard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (phase!.scene != null) ...[
                Row(
                  children: [
                    Icon(Icons.theater_comedy_rounded, size: 16, color: scheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        phase!.scene!.title,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  phase!.scene!.setting,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(
                  'Role: ${phase!.scene!.tutorRole}',
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Icon(Icons.track_changes_rounded, size: 16, color: scheme.primary),
                  const SizedBox(width: 6),
                  Text('Active focus', style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 4),
              Text(phase!.mission ?? phase!.unitTitle, style: theme.textTheme.bodySmall),
              if (phase!.isStretched) ...[
                const SizedBox(height: 10),
                _StretchBanner(hint: phase!.stretchHint, connectors: phase!.stretchConnectors),
              ],
            ],
          ),
        ),
        if (latestCard != null) ...[
          const SizedBox(height: 10),
          CorrectionCardView(card: latestCard),
        ],
      ],
    );
  }
}

class _StretchBanner extends StatelessWidget {
  const _StretchBanner({required this.hint, required this.connectors});

  final String? hint;
  final List<String> connectors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.colorScheme.brightness;
    final accent = AppTheme.stretchAccent(brightness);
    final container = AppTheme.stretchContainer(brightness);
    final onContainer = AppTheme.onStretchContainer(brightness);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: container.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, size: 15, color: accent),
              const SizedBox(width: 4),
              Text(
                'B1 Stretch active',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(hint!, style: theme.textTheme.bodySmall),
          ],
          if (connectors.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final word in connectors)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: container,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      word,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: onContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CallControls extends StatelessWidget {
  const _CallControls({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canSend = session.partial.isNotEmpty && !session.endingCall;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5))),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _CircleAction(
            icon: session.showSubtitles ? Icons.closed_caption_rounded : Icons.closed_caption_disabled_rounded,
            label: 'Captions',
            active: session.showSubtitles,
            onPressed: session.toggleSubtitles,
          ),
          _CircleAction(
            icon: Icons.timer_outlined,
            label: 'Auto-send ${(session.silenceMs / 1000).toStringAsFixed(1)}s',
            active: false,
            onPressed: () => _showPauseSheet(context),
          ),
          FilledButton.tonal(
            onPressed: canSend ? session.sendNow : null,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            ),
            child: const Text('Send now'),
          ),
          IconButton.filled(
            onPressed: session.endingCall ? null : session.hangUp,
            iconSize: 28,
            padding: const EdgeInsets.all(16),
            style: IconButton.styleFrom(
              backgroundColor: scheme.errorContainer,
              foregroundColor: scheme.onErrorContainer,
            ),
            icon: const Icon(Icons.call_end_rounded),
          ),
        ],
      ),
    );
  }

  void _showPauseSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListenableBuilder(
        listenable: session,
        builder: (context, _) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pause before tutor answers', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: session.silenceMs.toDouble(),
                      min: 1000,
                      max: 5000,
                      divisions: 8,
                      onChanged: (value) => session.setSilence(value.round()),
                    ),
                  ),
                  Text('${(session.silenceMs / 1000).toStringAsFixed(1)} s'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleAction extends StatelessWidget {
  const _CircleAction({
    required this.icon,
    required this.label,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          onPressed: onPressed,
          style: IconButton.styleFrom(
            backgroundColor: active ? scheme.primaryContainer : scheme.surfaceContainerHigh,
            foregroundColor: active ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          ),
          icon: Icon(icon),
        ),
        const SizedBox(height: 4),
        Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }
}
