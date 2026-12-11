import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/cerebro_button.dart';
import '../models.dart';
import '../session/session_controller.dart';
import 'model_picker.dart';
import 'voice_picker.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final home = session.home;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TalkBuddy', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: const [CerebroButton(), SizedBox(width: 8)],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (session.error != null)
              MaterialBanner(
                backgroundColor: scheme.errorContainer,
                content: Text(session.error!),
                actions: [TextButton(onPressed: session.loadDashboard, child: const Text('Refresh'))],
              ),
            if (home != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _RoadBar(home: home),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: session.loadDashboard,
                child: home == null
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          if (session.loadingHome)
                            const Padding(
                              padding: EdgeInsets.only(top: 64),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else
                            _OfflineCard(
                              message: session.homeError ?? 'Could not load your tutor dashboard.',
                              onRetry: session.loadDashboard,
                            ),
                        ],
                      )
                    : _UnitRoad(session: session, home: home),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitRoad extends StatefulWidget {
  const _UnitRoad({required this.session, required this.home});

  final SessionController session;
  final HomeSnapshot home;

  @override
  State<_UnitRoad> createState() => _UnitRoadState();
}

class _UnitRoadState extends State<_UnitRoad> {
  final _nodeKeys = <String, GlobalKey>{};
  String? _shownUnitId;

  GlobalKey _keyFor(String unitId) => _nodeKeys.putIfAbsent(unitId, GlobalKey.new);

  List<CurriculumUnit> get _units {
    final units = widget.session.units.isEmpty ? [widget.home.recommendedUnit] : widget.session.units;
    return [...units]..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
  }

  void _bringOpenStopIntoView(String unitId) {
    if (_shownUnitId == unitId) return;
    final firstTime = _shownUnitId == null;
    _shownUnitId = unitId;
    final still = MediaQuery.disableAnimationsOf(context);
    final settle = firstTime || still ? Duration.zero : _openDuration;
    Future<void>.delayed(settle, () {
      final targetContext = _keyFor(unitId).currentContext;
      final target = targetContext?.findRenderObject();
      if (target == null || !mounted || !target.attached) return;
      final viewport = RenderAbstractViewport.maybeOf(target);
      final position = Scrollable.maybeOf(targetContext!)?.position;
      if (viewport == null || position == null) return;
      final showEnd = viewport.getOffsetToReveal(target, 1.0).offset;
      final showStart = viewport.getOffsetToReveal(target, 0.0).offset;
      final wanted = position.pixels.clamp(math.min(showEnd, showStart), showStart);
      final offset = wanted.clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
      if ((offset - position.pixels).abs() < 1) return;
      if (firstTime || still) {
        position.jumpTo(offset);
      } else {
        position.animateTo(offset, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final home = widget.home;
    final units = _units;
    final open = session.activeUnit ?? home.recommendedUnit;
    _bringOpenStopIntoView(open.id);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        for (var i = 0; i < units.length; i++)
          _PathNode(
            key: _keyFor(units[i].id),
            unit: units[i],
            isOpen: units[i].id == open.id,
            isRecommended: units[i].id == home.recommendedUnit.id,
            isLast: i == units.length - 1,
            railDone: units[i].status == 'mastered',
            lastSession: home.lastSession?.unitId == units[i].id ? home.lastSession : null,
            onOpen: () => session.selectUnit(units[i].id),
            stop: units[i].id == open.id ? _TodayStop(session: session, home: home, unit: units[i]) : null,
          ),
      ],
    );
  }
}

const _openDuration = Duration(milliseconds: 300);

class _RoadBar extends StatelessWidget {
  const _RoadBar({required this.home});

  final HomeSnapshot home;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ratio = home.total > 0 ? home.mastered / home.total : 0.0;
    final streak = home.streakDays;

    return Semantics(
      label:
          '${home.level} to B1. ${home.mastered} of ${home.total} units mastered. '
          '${streak > 0 ? '$streak-day streak' : 'No streak yet'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                home.level,
                style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: math.max(ratio, 0.03),
                    minHeight: 8,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'B1',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 4,
              spacing: 12,
              children: [
                Text(
                  '${home.mastered} of ${home.total} units mastered',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 16,
                      color: streak > 0 ? scheme.primary : scheme.outline,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      streak > 0 ? '$streak-day streak' : 'Start a streak today',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: streak > 0 ? scheme.onSurface : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PathNode extends StatelessWidget {
  const _PathNode({
    super.key,
    required this.unit,
    required this.isOpen,
    required this.isRecommended,
    required this.isLast,
    required this.railDone,
    required this.lastSession,
    required this.onOpen,
    required this.stop,
  });

  final CurriculumUnit unit;
  final bool isOpen;
  final bool isRecommended;
  final bool isLast;
  final bool railDone;
  final StudySessionSummary? lastSession;
  final VoidCallback onOpen;
  final Widget? stop;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final content = isOpen && stop != null
        ? stop!
        : _ClosedStop(unit: unit, isRecommended: isRecommended, note: _closedNote);

    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 44,
            child: Column(
              children: [
                isOpen ? _GlowNode(number: unit.orderIndex) : _UnitDot(unit: unit),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: railDone ? scheme.primary.withValues(alpha: 0.6) : scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnimatedSize(
              duration: still ? Duration.zero : _openDuration,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
                child: AnimatedSwitcher(
                  duration: still ? Duration.zero : const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (current, previous) =>
                      Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                  child: KeyedSubtree(key: ValueKey(isOpen), child: content),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (isOpen) return row;
    final note = _closedNote;
    return Semantics(
      button: true,
      label: 'Unit ${unit.orderIndex}, ${unit.title}${note != null ? ', $note' : ''}. Open as today\'s lesson',
      excludeSemantics: true,
      child: InkWell(onTap: onOpen, borderRadius: BorderRadius.circular(16), child: row),
    );
  }

  String? get _closedNote => lastSession != null
      ? 'Last time: ${lastSession!.recapSummary ?? 'you practiced this unit'}'
      : switch (unit.status) {
          'mastered' => 'Mastered',
          'in_progress' => 'In progress',
          _ => isRecommended ? 'Recommended next' : null,
        };
}

class _UnitDot extends StatelessWidget {
  const _UnitDot({required this.unit});

  final CurriculumUnit unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mastered = unit.status == 'mastered';
    final started = unit.status == 'in_progress';

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: mastered ? scheme.primaryContainer : scheme.surfaceContainerHigh,
        border: Border.all(
          color: mastered ? scheme.primaryContainer : (started ? scheme.primary : scheme.outlineVariant),
          width: 2,
        ),
      ),
      alignment: Alignment.center,
      child: mastered
          ? Icon(Icons.check_rounded, size: 20, color: scheme.onPrimaryContainer)
          : Text(
              '${unit.orderIndex}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: started ? scheme.primary : scheme.outline,
                fontWeight: FontWeight.w700,
              ),
            ),
    );
  }
}

class _GlowNode extends StatefulWidget {
  const _GlowNode({required this.number});

  final int number;

  @override
  State<_GlowNode> createState() => _GlowNodeState();
}

class _GlowNodeState extends State<_GlowNode> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SizedBox(
      width: 44,
      height: 44,
      child: AnimatedBuilder(
        animation: _breath,
        builder: (context, child) {
          final wave = (math.sin(_breath.value * math.pi * 2) + 1) / 2;
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Transform.scale(scale: 1.25 + 0.15 * wave, child: _ring(scheme.primary.withValues(alpha: 0.10))),
              Transform.scale(scale: 1.08 + 0.06 * wave, child: _ring(scheme.primary.withValues(alpha: 0.18))),
              child!,
            ],
          );
        },
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primary),
          alignment: Alignment.center,
          child: Text(
            '${widget.number}',
            style: theme.textTheme.titleSmall?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }

  Widget _ring(Color color) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class _ClosedStop extends StatelessWidget {
  const _ClosedStop({required this.unit, required this.isRecommended, required this.note});

  final CurriculumUnit unit;
  final bool isRecommended;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pending = unit.status == 'pending';
    final highlight = note == 'Recommended next';

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 9, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              unit.title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: pending ? scheme.onSurfaceVariant : scheme.onSurface,
                fontWeight: pending ? FontWeight.w500 : FontWeight.w600,
              ),
            ),
            if (note != null) ...[
              const SizedBox(height: 2),
              Text(
                note!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: highlight ? scheme.primary : scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodayStop extends StatelessWidget {
  const _TodayStop({required this.session, required this.home, required this.unit});

  final SessionController session;
  final HomeSnapshot home;
  final CurriculumUnit unit;

  String? get _focus {
    final task = home.activeTask;
    final forThisUnit = task?.unitId == null ? unit.id == home.recommendedUnit.id : task!.unitId == unit.id;
    if (task != null && forThisUnit) return task.title;
    if (unit.id != home.recommendedUnit.id || home.weakPatterns.isEmpty) return null;
    final top = [...home.weakPatterns]..sort((a, b) => b.occurrences.compareTo(a.occurrences));
    return top.first.label;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scene = session.sceneFor(unit);
    final isSwapping = session.swappingSceneUnitId == unit.id;
    final still = MediaQuery.disableAnimationsOf(context);
    final focus = _focus;
    final tutor = session.selectedVoice?.shortLabel ?? 'your tutor';
    final recap = home.lastSession?.unitId == unit.id ? home.lastSession?.recapSummary : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(unit.title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          if (recap != null) ...[
            const SizedBox(height: 4),
            Text(
              'Last time: $recap',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final structure in unit.structures)
                _Tag(text: structure.pattern, color: scheme.secondaryContainer, textColor: scheme.onSecondaryContainer),
              if (focus != null)
                _Tag(
                  text: focus,
                  semanticsLabel: 'Focus: $focus',
                  icon: Icons.flag_rounded,
                  textColor: scheme.primary,
                  border: scheme.primary,
                  singleLine: true,
                ),
            ],
          ),
          if (scene != null) ...[
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.theater_comedy_rounded, size: 20, color: scheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Today's scene",
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        scene.title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        scene.setting,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('swap-scene'),
                  tooltip: 'Swap scene',
                  onPressed: isSwapping ? null : () => session.swapScene(unit),
                  icon: isSwapping && !still
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary),
                        )
                      : Icon(Icons.refresh_rounded, size: 18, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('home-start'),
            onPressed: () => session.start(unitId: unit.id),
            icon: const Icon(Icons.play_arrow_rounded, size: 24),
            label: Text('Start with $tutor', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              VoicePicker(session: session, compact: true),
              Flexible(child: ModelPicker(session: session)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({
    required this.text,
    required this.textColor,
    this.color,
    this.border,
    this.icon,
    this.semanticsLabel,
    this.singleLine = false,
  });

  final String text;
  final Color textColor;
  final Color? color;
  final Color? border;
  final IconData? icon;
  final String? semanticsLabel;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
        border: border != null ? Border.all(color: border!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: textColor), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              text,
              semanticsLabel: semanticsLabel,
              maxLines: singleLine ? 1 : null,
              overflow: singleLine ? TextOverflow.ellipsis : null,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: textColor),
            ),
          ),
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
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(18)),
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
