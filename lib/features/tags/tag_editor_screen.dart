import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart'
    show
        FilteringTextInputFormatter,
        LengthLimitingTextInputFormatter,
        TextInputFormatter,
        TextInputType;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:provider/provider.dart';
import '../../core/services/tag_editor.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/aero.dart';
import '../../widgets/song_artwork.dart';
import '../library/providers/library_provider.dart';
import '../player/providers/player_provider.dart';

class TagEditorScreen extends StatefulWidget {
  final SongModel song;

  const TagEditorScreen({super.key, required this.song});

  @override
  State<TagEditorScreen> createState() => _TagEditorScreenState();
}

class _TagEditorScreenState extends State<TagEditorScreen> {
  final _title = TextEditingController();
  final _artist = TextEditingController();
  final _album = TextEditingController();
  final _year = TextEditingController();

  Uint8List? _cover; // portada nueva elegida por el usuario
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _loadCurrent() async {
    final tags = await TagEditor.read(widget.song);
    if (!mounted) return;
    setState(() {
      _title.text = tags.title;
      _artist.text = tags.artist;
      _album.text = tags.album;
      _year.text = tags.year?.toString() ?? '';
      _loading = false;
    });
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _pickCover() async {
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 90,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() => _cover = bytes);
    } catch (e) {
      debugPrint('No se pudo elegir la imagen: $e');
      if (mounted) _toast('No se pudo abrir la galería');
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      _toast('El título no puede estar vacío');
      return;
    }

    final yearText = _year.text.trim();
    final year = yearText.isEmpty ? null : int.tryParse(yearText);
    if (yearText.isNotEmpty && (year == null || year < 1000)) {
      _toast('Escribe un año de 4 dígitos');
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final library = context.read<LibraryProvider>();
    final player = context.read<PlayerProvider>();
    final song = widget.song;
    final cover = _cover;

    void say(String text) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
    }

    // La primera vez, Android lleva al usuario a activar el permiso
    if (!await TagEditor.ensureAccess()) {
      say('Para editar etiquetas hay que permitir el acceso a todos los archivos');
      return;
    }

    setState(() => _saving = true);
    await Future.delayed(const Duration(milliseconds: 80)); // deja ver el indicador

    try {
      await TagEditor.save(
        song,
        title: title,
        artist: _artist.text.trim(),
        album: _album.text.trim(),
        year: year,
        cover: cover,
      );
    } catch (e) {
      debugPrint('No se pudieron guardar las etiquetas: $e');
      if (mounted) setState(() => _saving = false);
      say('No se pudieron guardar los cambios');
      return;
    }

    // La portada nueva se muestra de inmediato, sin esperar a Android
    if (cover != null) {
      ArtworkCache.override(song.id, cover);
    } else {
      ArtworkCache.invalidate(song.id);
    }

    await library.load();
    player.updateSongs(library.songsFor([song.id]));

    say('Etiquetas guardadas');
    navigator.pop();
  }

  InputDecoration _decoration(AeroColors c, String label) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: c.textSecondary),
      floatingLabelStyle: TextStyle(color: c.primary),
      filled: true,
      fillColor: c.chipFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: border(c.glassBorder),
      enabledBorder: border(c.glassBorder),
      disabledBorder: border(c.glassBorder),
      focusedBorder: border(c.primary, 1.5),
    );
  }

  Widget _field(
    AeroColors c,
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        enabled: !_saving,
        keyboardType: keyboardType,
        inputFormatters: formatters,
        cursorColor: c.primary,
        style: TextStyle(fontSize: 16, color: c.textPrimary),
        decoration: _decoration(c, label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final width = MediaQuery.of(context).size.width;
    final side = (width - 80).clamp(0.0, 240.0).toDouble();

    return AeroScaffold(
      appBar: AppBar(
        title: const Text(
          'Editar etiquetas',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                // Portada: se toca para cambiarla
                Center(
                  child: GestureDetector(
                    onTap: _saving ? null : _pickCover,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: c.border, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: c.shadowStrong,
                            blurRadius: 30,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(26),
                            child: SizedBox(
                              width: side,
                              height: side,
                              child: _cover != null
                                  ? Image.memory(_cover!, fit: BoxFit.cover)
                                  : SongArtwork(
                                      id: widget.song.id,
                                      size: side,
                                      radius: 26,
                                      resolution: 800,
                                      iconSize: 64,
                                    ),
                            ),
                          ),
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.primary,
                              ),
                              child: Icon(
                                Icons.edit,
                                size: 20,
                                color: c.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton.icon(
                    onPressed: _saving ? null : _pickCover,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(
                      _cover == null ? 'Cambiar portada' : 'Elegir otra portada',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _field(c, 'Título', _title),
                _field(c, 'Artista', _artist),
                _field(c, 'Álbum', _album),
                _field(
                  c,
                  'Año de lanzamiento',
                  _year,
                  keyboardType: TextInputType.number,
                  formatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Los cambios se escriben en el propio archivo de música.',
                  style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: c.onPrimary,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_saving ? 'Guardando…' : 'Guardar cambios'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ],
            ),
    );
  }
}