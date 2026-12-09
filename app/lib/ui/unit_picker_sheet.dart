import 'package:flutter/material.dart';

import '../models.dart';

Future<CurriculumUnit?> showUnitPickerSheet({
  required BuildContext context,
  required List<CurriculumUnit> units,
  required String? selectedUnitId,
}) {
  return showModalBottomSheet<CurriculumUnit>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _UnitPickerBody(units: units, selectedUnitId: selectedUnitId),
  );
}

class _UnitPickerBody extends StatefulWidget {
  const _UnitPickerBody({required this.units, required this.selectedUnitId});

  final List<CurriculumUnit> units;
  final String? selectedUnitId;

  @override
  State<_UnitPickerBody> createState() => _UnitPickerBodyState();
}

class _UnitPickerBodyState extends State<_UnitPickerBody> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final filtered = widget.units.where((unit) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return unit.title.toLowerCase().contains(q) ||
          unit.summary.toLowerCase().contains(q) ||
          unit.cefrBand.toLowerCase().contains(q);
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('A2 → B1 Curriculum', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (value) => setState(() => _query = value.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search units or topics…',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final unit = filtered[index];
                final isSelected = unit.id == widget.selectedUnitId;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context).pop(unit),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isSelected ? scheme.primaryContainer.withValues(alpha: 0.45) : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _StatusIcon(status: unit.status),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _Badge(label: unit.cefrBand, color: scheme.secondaryContainer, textColor: scheme.onSecondaryContainer),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Unit ${unit.orderIndex}',
                                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                                  ),
                                  const Spacer(),
                                  if (unit.status != 'pending')
                                    _Badge(
                                      label: unit.status == 'mastered' ? 'Mastered' : 'In progress',
                                      color: unit.status == 'mastered' ? scheme.primaryContainer : scheme.tertiaryContainer,
                                      textColor: unit.status == 'mastered' ? scheme.onPrimaryContainer : scheme.onTertiaryContainer,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(unit.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text(
                                unit.summary,
                                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      'mastered' => Icon(Icons.check_circle, color: scheme.primary, size: 22),
      'in_progress' => Icon(Icons.timelapse_rounded, color: scheme.tertiary, size: 22),
      _ => Icon(Icons.radio_button_unchecked, color: scheme.outline, size: 22),
    };
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, required this.textColor});

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: textColor, fontWeight: FontWeight.w600)),
    );
  }
}
