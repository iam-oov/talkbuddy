import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/core_scope.dart';
import '../core/mailbox/cerebro_client.dart';

class DownloadApkButton extends StatefulWidget {
  const DownloadApkButton({super.key, this.openUrl});

  final Future<bool> Function(Uri url)? openUrl;

  @override
  State<DownloadApkButton> createState() => _DownloadApkButtonState();
}

class _DownloadApkButtonState extends State<DownloadApkButton> {
  bool _downloading = false;

  void _showMessage(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _download() async {
    final session = CoreScope.maybeOf(context);
    if (session == null) {
      _showMessage('Inicia sesión para descargar la última versión.');
      return;
    }
    setState(() => _downloading = true);
    try {
      final uri = await session.withToken(session.client.downloadLink);
      final opener = widget.openUrl ?? (u) => launchUrl(u, mode: LaunchMode.externalApplication);
      final ok = await opener(uri);
      if (!ok && mounted) _showMessage('No se pudo abrir el enlace de descarga.');
    } on CerebroException {
      if (mounted) _showMessage('No se pudo obtener la última versión. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('home-download-apk'),
      tooltip: 'Descargar la última versión',
      onPressed: _downloading ? null : _download,
      icon: _downloading
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.system_update_rounded),
    );
  }
}
