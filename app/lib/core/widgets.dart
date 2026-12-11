import 'package:flutter/material.dart';

class CoreErrorBanner extends StatelessWidget {
  const CoreErrorBanner({super.key, required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Icon(Icons.error_outline, color: scheme.onErrorContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(message, style: TextStyle(color: scheme.onErrorContainer)),
              ),
            ),
            IconButton(onPressed: onClose, icon: Icon(Icons.close, color: scheme.onErrorContainer)),
          ],
        ),
      ),
    );
  }
}

class CoreProgressCard extends StatelessWidget {
  const CoreProgressCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(width: 16),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      );
}

const _coreMonths = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String coreFormatDateTime(DateTime d, {DateTime? now}) {
  String two(int n) => n.toString().padLeft(2, '0');
  final today = now ?? DateTime.now();
  final day = DateTime(d.year, d.month, d.day);
  final daysAgo = DateTime(today.year, today.month, today.day).difference(day).inDays;
  final time = '${two(d.hour)}:${two(d.minute)}';
  if (daysAgo == 0) return 'Hoy $time';
  if (daysAgo == 1) return 'Ayer $time';
  final date = '${d.day} ${_coreMonths[d.month - 1]}';
  return d.year == today.year ? '$date $time' : '$date ${d.year}';
}
