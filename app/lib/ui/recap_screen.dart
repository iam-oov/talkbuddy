import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models.dart';

class RecapScreen extends StatelessWidget {
  const RecapScreen({super.key, required this.recap, required this.onDone});

  final SessionRecap recap;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mastered = recap.unitStatus == 'mastered';
    final naturalPct = recap.turnsCount > 0 ? ((recap.naturalTurns / recap.turnsCount) * 100).round() : 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Session Recap'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: Icon(
                    mastered ? Icons.verified_rounded : Icons.trending_up_rounded,
                    size: 18,
                    color: mastered ? scheme.onPrimaryContainer : scheme.onTertiaryContainer,
                  ),
                  label: Text(mastered ? 'Unit Mastered' : 'Keep Practicing'),
                  backgroundColor: mastered ? scheme.primaryContainer : scheme.tertiaryContainer,
                  side: BorderSide.none,
                ),
                if (recap.reachedStretch)
                  Chip(
                    avatar: Icon(
                      Icons.bolt_rounded,
                      size: 18,
                      color: AppTheme.onStretchContainer(scheme.brightness),
                    ),
                    label: Text(
                      'B1 Stretch Reached',
                      style: TextStyle(color: AppTheme.onStretchContainer(scheme.brightness)),
                    ),
                    backgroundColor: AppTheme.stretchContainer(scheme.brightness),
                    side: BorderSide.none,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(recap.unitTitle, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            if (recap.scene != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.theater_comedy_rounded, size: 16, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Scene: ${recap.scene!.title}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(recap.summary, style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: _StatTile(label: 'Drills', value: '${recap.drillsCompleted}/3')),
                const SizedBox(width: 10),
                Expanded(child: _StatTile(label: 'Turns', value: '${recap.turnsCount}')),
                const SizedBox(width: 10),
                Expanded(child: _StatTile(label: 'Natural', value: '$naturalPct%')),
              ],
            ),
            if (recap.wins.isNotEmpty) ...[
              const SizedBox(height: 20),
              _SectionCard(
                title: 'What went well',
                icon: Icons.check_circle_outline,
                accent: scheme.primary,
                items: recap.wins,
              ),
            ],
            if (recap.focusNext.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SectionCard(
                title: 'Keep polishing',
                icon: Icons.track_changes_rounded,
                accent: scheme.tertiary,
                items: recap.focusNext,
              ),
            ],
            if (recap.nextTaskTitle != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.flag_rounded, size: 18, color: scheme.secondary),
                        const SizedBox(width: 8),
                        Text('Next micro-task', style: theme.textTheme.labelLarge?.copyWith(color: scheme.secondary)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(recap.nextTaskTitle!, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    if (recap.nextTaskDescription != null) ...[
                      const SizedBox(height: 4),
                      Text(recap.nextTaskDescription!, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: FilledButton.icon(
          onPressed: onDone,
          icon: const Icon(Icons.home_rounded),
          label: const Text('Back to Home'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
    ],
  ),
),
);
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(label, style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 8),
              Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•  ', style: TextStyle(color: accent, fontWeight: FontWeight.w700)),
                  Expanded(child: Text(item, style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
