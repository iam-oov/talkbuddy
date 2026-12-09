import 'package:flutter/material.dart';

import '../models.dart';
import '../session/session_controller.dart';

class VoicePicker extends StatelessWidget {
  const VoicePicker({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = session.selectedVoice?.shortLabel ?? session.voiceId;
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        for (final voice in session.voices)
          _VoiceItem(voice: voice, selected: voice.id == session.voiceId, session: session),
      ],
      builder: (context, controller, _) => TextButton.icon(
        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
        onPressed: session.voices.isEmpty
            ? session.loadModels
            : () => controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.record_voice_over, size: 16),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: theme.textTheme.labelMedium),
            const Icon(Icons.expand_more, size: 16),
          ],
        ),
      ),
    );
  }
}

class _VoiceItem extends StatelessWidget {
  const _VoiceItem({required this.voice, required this.selected, required this.session});

  final VoiceOption voice;
  final bool selected;
  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MenuItemButton(
      onPressed: voice.available && !selected ? () => session.selectVoice(voice.id) : null,
      leadingIcon: Icon(selected ? Icons.check : null, size: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(voice.label),
          Text(
            voice.available ? voice.provider : '${voice.provider} · no API key',
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
