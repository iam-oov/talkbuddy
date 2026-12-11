import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core_scope.dart';
import '../widgets.dart';
import 'brain_call_screen.dart';
import 'cerebro_client.dart';

class MailboxScreen extends StatefulWidget {
  const MailboxScreen({super.key, this.openUrl});

  final Future<bool> Function(Uri url)? openUrl;

  @override
  State<MailboxScreen> createState() => _MailboxScreenState();
}

class _MailboxScreenState extends State<MailboxScreen> {
  static const _minLength = 16;
  static const _maxLength = 280;

  final _input = TextEditingController();
  bool _loading = true;
  bool _sending = false;
  bool _downloading = false;
  String? _error;
  CerebroAppStatus? _status;
  List<CerebroRequest> _requests = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final session = CoreScope.of(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await session.withToken(session.client.appStatus);
      final requests = status.hasAccess ? await session.withToken(session.client.requests) : const <CerebroRequest>[];
      if (!mounted) return;
      setState(() {
        _status = status;
        _requests = requests;
      });
    } on CerebroException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.length < _minLength) {
      setState(() => _error = 'Write at least $_minLength characters describing your idea.');
      return;
    }
    final session = CoreScope.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final created = await session.withToken((token) => session.client.send(token, text));
      if (!mounted) return;
      _input.clear();
      setState(() => _requests = [created, ..._requests]);
    } on CerebroException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _downloadLatest() async {
    final session = CoreScope.of(context);
    setState(() {
      _downloading = true;
      _error = null;
    });
    try {
      final uri = await session.withToken(session.client.downloadLink);
      final opener = widget.openUrl ?? (u) => launchUrl(u, mode: LaunchMode.externalApplication);
      final ok = await opener(uri);
      if (!ok && mounted) setState(() => _error = 'Could not open the download link.');
    } on CerebroException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _force(CerebroRequest req) async {
    final notes = await _showForceRequestDialog(context, req);
    if (notes == null || !mounted) return;
    final session = CoreScope.of(context);
    setState(() => _error = null);
    try {
      final updated = await session.withToken((token) => session.client.forceRequest(token, req.id, notes: notes));
      if (!mounted) return;
      setState(() {
        _requests = [for (final item in _requests) item.id == updated.id ? updated : item];
      });
    } on CerebroException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = CoreScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasOpen = _requests.any((r) => r.isOpen);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Suggestions'),
        actions: [
          IconButton(
            key: const Key('mailbox-call-brain'),
            tooltip: 'Call Cerebro',
            onPressed: () {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(builder: (_) => const BrainCallScreen()),
              );
            },
            icon: const Icon(Icons.call_rounded),
          ),
          IconButton(tooltip: 'Refresh', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () async {
              Navigator.of(context).pop();
              await session.signOut();
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (_error != null) CoreErrorBanner(message: _error!, onClose: () => setState(() => _error = null)),
            if (_loading)
              const CoreProgressCard(text: 'Connecting to Cerebro…')
            else ...[
              if (_status?.latest != null)
                Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Your latest build', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(
                                'v${_status!.latest!.versionCode} · ${_status!.latest!.commit} · ${coreFormatDateTime(_status!.latest!.createdAt)}',
                                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonalIcon(
                          key: const Key('mailbox-download'),
                          onPressed: _downloading ? null : _downloadLatest,
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('APK'),
                        ),
                      ],
                    ),
                  ),
                ),
              Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Suggest an improvement', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(
                        'Describe one change you want in your copy of TalkBuddy. Cerebro will build your updated APK automatically.',
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('mailbox-input'),
                        controller: _input,
                        enabled: !_sending && !hasOpen,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: _maxLength,
                        decoration: InputDecoration(
                          hintText: hasOpen
                              ? 'Wait for your current request to finish…'
                              : 'Example: Add a button to repeat the tutor’s last sentence slowly',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          key: const Key('mailbox-send'),
                          onPressed: _sending || hasOpen ? null : _send,
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: Text(_sending ? 'Sending…' : 'Send idea'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Text('Your requests', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (_requests.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No requests yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                )
              else
                for (final req in _requests)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: _requestStatusColor(req.status, scheme),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  req.statusLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                coreFormatDateTime(req.createdAt),
                                style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(req.text, style: theme.textTheme.bodyMedium),
                          if (req.reason != null && req.reason!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(req.reason!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                          ],
                          if (req.forceable) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton.icon(
                                key: Key('request-force-${req.id}'),
                                onPressed: () => _force(req),
                                icon: const Icon(Icons.bolt_rounded, size: 18),
                                label: const Text('Forzar con comentarios'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

Color _requestStatusColor(String status, ColorScheme scheme) {
  return switch (status) {
    'built' => scheme.primaryContainer,
    'rejected' || 'failed' || 'discarded' => scheme.errorContainer,
    'approved' || 'running' => scheme.tertiaryContainer,
    _ => scheme.surfaceContainerHighest,
  };
}

List<CerebroRequest> latestRequests(List<CerebroRequest> requests, {int count = 5}) {
  final sorted = [...requests]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return sorted.take(count).toList();
}

class RecentRequestsScreen extends StatefulWidget {
  const RecentRequestsScreen({super.key});

  @override
  State<RecentRequestsScreen> createState() => _RecentRequestsScreenState();
}

class _RecentRequestsScreenState extends State<RecentRequestsScreen> {
  bool _loading = true;
  String? _error;
  List<CerebroRequest> _requests = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final session = CoreScope.of(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final requests = await session.withToken(session.client.requests);
      if (!mounted) return;
      setState(() => _requests = latestRequests(requests));
    } on CerebroException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _force(CerebroRequest req) async {
    final notes = await _showForceRequestDialog(context, req);
    if (notes == null || !mounted) return;
    final session = CoreScope.of(context);
    setState(() => _error = null);
    try {
      final updated = await session.withToken((token) => session.client.forceRequest(token, req.id, notes: notes));
      if (!mounted) return;
      setState(() {
        _requests = [for (final item in _requests) item.id == updated.id ? updated : item];
      });
    } on CerebroException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis últimas solicitudes'),
        actions: [
          IconButton(tooltip: 'Actualizar', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            if (_error != null) CoreErrorBanner(message: _error!, onClose: () => setState(() => _error = null)),
            if (_loading)
              const CoreProgressCard(text: 'Cargando solicitudes…')
            else if (_requests.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Todavía no tienes solicitudes.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              )
            else
              for (final req in _requests)
                Card(
                  key: Key('recent-request-${req.id}'),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: _requestStatusColor(req.status, scheme),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                req.statusLabel,
                                style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              coreFormatDateTime(req.createdAt),
                              style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(req.text, style: theme.textTheme.bodyMedium),
                        if (req.reason != null && req.reason!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(req.reason!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ],
                        if (req.forceable) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: OutlinedButton.icon(
                              key: Key('request-force-${req.id}'),
                              onPressed: () => _force(req),
                              icon: const Icon(Icons.bolt_rounded, size: 18),
                              label: const Text('Forzar con comentarios'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _showForceRequestDialog(BuildContext context, CerebroRequest req) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ForceRequestDialog(request: req),
  );
}

class _ForceRequestDialog extends StatefulWidget {
  const _ForceRequestDialog({required this.request});

  final CerebroRequest request;

  @override
  State<_ForceRequestDialog> createState() => _ForceRequestDialogState();
}

class _ForceRequestDialogState extends State<_ForceRequestDialog> {
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.request;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AlertDialog(
      title: Text('Forzar solicitud #${req.id}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(req.text, style: theme.textTheme.bodyMedium),
            if (req.reason != null && req.reason!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Feedback de Cerebro: ${req.reason!}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              key: const Key('force-notes-input'),
              controller: _notesController,
              minLines: 2,
              maxLines: 4,
              maxLength: 600,
              decoration: const InputDecoration(
                labelText: 'Comentarios extras (opcional)',
                hintText: 'Aclara detalles o mejora la petición antes de forzarla…',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          key: const Key('force-confirm-button'),
          onPressed: () => Navigator.of(context).pop(_notesController.text.trim()),
          icon: const Icon(Icons.bolt_rounded, size: 18),
          label: const Text('Forzar ahora'),
        ),
      ],
    );
  }
}
