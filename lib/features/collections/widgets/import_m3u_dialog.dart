import 'package:material_ui/material_ui.dart';
import '../../../core/services/m3u_importer.dart';
import '../../../core/theme/app_theme.dart';

/// Muestra el resumen de importación y permite ajustar el nombre antes de crear la playlist.
Future<String?> showImportM3uDialog(
  BuildContext context,
  M3uImportResult result,
) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ImportM3uDialog(result: result),
  );
}

class _ImportM3uDialog extends StatefulWidget {
  final M3uImportResult result;

  const _ImportM3uDialog({required this.result});

  @override
  State<_ImportM3uDialog> createState() => _ImportM3uDialogState();
}

class _ImportM3uDialogState extends State<_ImportM3uDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.result.suggestedName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      widget.result.matchedSongIds.isNotEmpty &&
      _controller.text.trim().isNotEmpty;

  void _submit() {
    if (!_canSubmit) return;
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final r = widget.result;
    final preview = r.unmatched.take(5).toList();
    final remaining = r.unmatched.length - preview.length;

    return AlertDialog(
      title: const Text('Importar playlist'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 8),
            Text(
              'Se encontraron ${r.matchedSongIds.length} de ${r.totalEntries} canciones.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: r.matchedSongIds.isEmpty ? c.textSecondary : c.primary,
              ),
            ),
            if (r.duplicatesRemoved > 0) ...[
              const SizedBox(height: 4),
              Text(
                '${r.duplicatesRemoved} duplicadas omitidas.',
                style: TextStyle(fontSize: 12.5, color: c.textSecondary),
              ),
            ],
            if (r.unmatched.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'No encontradas (${r.unmatched.length}):',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              for (final name in preview)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '• $name',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: c.textSecondary),
                  ),
                ),
              if (remaining > 0)
                Text(
                  '… y $remaining más.',
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              const SizedBox(height: 6),
              Text(
                'Si alguna está en tu teléfono, revisa Carpetas de música u Ocultar audios cortos en Ajustes.',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _canSubmit ? _submit : null,
          child: const Text('Importar'),
        ),
      ],
    );
  }
}