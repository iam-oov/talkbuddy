import 'package:flutter/material.dart';

import '../models.dart';
import '../session/session_controller.dart';
import 'download_apk_button.dart';
import 'model_picker.dart';
import 'unit_picker_sheet.dart';
import 'voice_picker.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final home = session.home;
    final unit = session.activeUnit;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TalkBuddy', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          const DownloadApkButton(),
          VoicePicker(session: session),
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ModelPicker(session: session),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (session.error != null)
              MaterialBanner(
                backgroundColor: scheme.errorContainer,
                content: Text(session.error!),
                actions: [
                  TextButton(onPressed: session.loadDashboard, child: const Text('Refresh')),
                ],
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: session.loadDashboard,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  children: [
                    if (session.loadingHome && home == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 64),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (home == null)
                      _OfflineCard(
                        message: session.homeError ?? 'Could not load your tutor dashboard.',
                        onRetry: session.loadDashboard,
                      )
                    else ...[
                      _ProgressCard(home: home),
                      const SizedBox(height: 14),
                      if (unit != null)
                        _TodayLessonCard(
                          unit: unit,
                          isRecommended: unit.id == home.recommendedUnit.id,
                          onChange: () async {
                            final picked = await showUnitPickerSheet(
                              context: context,
                              units: session.units,
                              selectedUnitId: unit.id,
                            );
                            if (picked != null) session.selectUnit(picked.id);
                          },
                        ),
                      if (home.activeTask != null || home.weakPatterns.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _FocusAndTasksCard(task: home.activeTask, patterns: home.weakPatterns),
                      ],
                      if (home.lastSession != null) ...[
                        const SizedBox(height: 14),
                        _LastSessionCard(summary: home.lastSession!),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton.icon(
                onPressed: () => session.start(unitId: unit?.id),
                icon: const Icon(Icons.call_rounded, size: 22),
                label: const Text('Start Class', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.home});

  final HomeSnapshot home;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ratio = home.total > 0 ? home.mastered / home.total : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${home.level} → B1',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              Icon(Icons.local_fire_department_rounded, size: 18, color: scheme.tertiary),
              const SizedBox(width: 4),
              Text(
                '${home.streakDays}d streak',
                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(value: ratio, minHeight: 8),
          ),
          const SizedBox(height: 8),
          Text(
            '${home.mastered} of ${home.total} units mastered',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _TodayLessonCard extends StatelessWidget {
  const _TodayLessonCard({
    required this.unit,
    required this.isRecommended,
    required this.onChange,
  });

  final CurriculumUnit unit;
  final bool isRecommended;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                isRecommended ? 'TODAY\'S RECOMMENDED LESSON' : 'SELECTED LESSON',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: onChange,
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                child: const Text('Change'),
              ),
            ],
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Unit ${unit.orderIndex} · ${unit.cefrBand}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(unit.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(unit.summary, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          for (final structure in unit.structures)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.auto_awesome_rounded, size: 14, color: scheme.primary),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(structure.pattern, style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FocusAndTasksCard extends StatelessWidget {
  const _FocusAndTasksCard({required this.task, required this.patterns});

  final TutorTask? task;
  final List<ErrorPattern> patterns;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (task != null) ...[
            Row(
              children: [
                Icon(Icons.flag_rounded, size: 16, color: scheme.tertiary),
                const SizedBox(width: 6),
                Text('Active task', style: theme.textTheme.labelLarge?.copyWith(color: scheme.tertiary, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 6),
            Text(task!.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(task!.description, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
          if (task != null && patterns.isNotEmpty) const SizedBox(height: 14),
          if (patterns.isNotEmpty) ...[
            Text('Patterns to polish', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final pattern in patterns)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${pattern.label} · ${pattern.occurrences}x',
                      style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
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

class _LastSessionCard extends StatelessWidget {
  const _LastSessionCard({required this.summary});

  final StudySessionSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Last session', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              if (summary.reachedStretch)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.deepPurpleAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'B1 Stretch',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.deepPurpleAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(summary.unitTitle, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          if (summary.recapSummary != null) ...[
            const SizedBox(height: 4),
            Text(summary.recapSummary!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }
}

class _OfflineCard extends StatelessWidget {
  const _OfflineCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
