import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/aero.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String appVersion = '1.3.1';
  static const String devName = 'andrés donoso';
  static const String devRole = 'Lead Developer & Designer';
  static const String devHandle = '@yungdresan';
  static const String githubUser = '@yungsander';
  static const String repoUrl = 'https://github.com/yungsander/umusic';
  static const String profileUrl = 'https://github.com/yungsander';
  static const String instagramUrl = 'https://www.instagram.com/yungdresan';
  static const String donateUrl = 'https://ko-fi.com/yungsander';

  static const List<_ReleaseEntry> _changelog = [
    _ReleaseEntry(
      version: '1.3.1',
      title: 'Pantalla Acerca y pulido de interfaz',
      isLatest: true,
      changes: [
        'Pantalla Acerca integrada: Perfil del desarrollador, enlaces directos a GitHub, Instagram y Ko-fi, licencias de código abierto e historial completo de versiones.',
        'Desplazamiento fluido: Física elástica con rebote suave (AeroScrollBehavior) que evita cortes de desenfoque en las tarjetas translúcidas.',
        'Reproducción automática: Corrección al cambiar de pista estando en pausa desde la app, notificación o controles Bluetooth.',
      ],
    ),
    _ReleaseEntry(
      version: '1.3.0',
      title: 'Tonos, listas inteligentes y color global',
      changes: [
        'Recortador de audio y creador de tonos: Editor nativo con forma de onda interactiva, ajuste fino (-0.5s / +0.5s), accesos rápidos (15s, 30s), preescucha en bucle y exportación como tono, notificación, alarma o clip.',
        'Fundido suave en recortes: Controles independientes de entrada y salida (0s, 1s, 2s, 3s) con vista previa en la onda y procesamiento PCM nativo.',
        'Listas inteligentes y estadísticas de escucha: Listas dinámicas de Más reproducidas y Escuchadas recientemente en Playlists, más tarjeta de actividad con tiempo escuchado, conteo y reinicio de métricas.',
        'Colores dinámicos globales: Paleta extraída de la carátula aplicada de forma uniforme en biblioteca, playlists, ajustes, menús y reproductor.',
        'Interruptor de colores dinámicos: Opción en Ajustes → Apariencia para alternar en vivo entre la paleta de portada y el tema Frutiger Aero clásico.',
        'Menú contextual adaptable: Ajuste de altura con desplazamiento en opciones de canción para pantallas compactas.',
      ],
    ),
    _ReleaseEntry(
      version: '1.2.0',
      title: 'Karaoke y temporizador de apagado',
      changes: [
        'Letras sincronizadas estilo Karaoke: Búsqueda automática con limpieza de títulos de YouTube/SnapTube, caché offline, buscador manual y ajuste fino (-0.5s / +0.5s) por canción.',
        'Temporizador de apagado: Accesos rápidos (10, 15, 30, 45, 60 min), opción Fin de esta canción, botón +5 min y descenso gradual de volumen.',
        'Efecto de luz y auto-scroll: Barrido progresivo de luz por renglón y centrado automático en la frase activa.',
        'Accesos rápidos en el reproductor: Botones de letras y temporizador junto a la cola con cuenta regresiva en vivo (mm:ss o Fin pista).',
        'Transición portada ↔ letras: Cambio fluido manteniendo fijo el tamaño del visor para no desplazar los controles inferiores.',
        'Soporte de red en release: Permiso de Internet habilitado para descargar letras en la versión compilada.',
      ],
    ),
    _ReleaseEntry(
      version: '1.1.0',
      title: 'Modo oscuro, ecualizador y crossfade',
      changes: [
        'Modo oscuro: Nueva interfaz oscura para mayor comodidad visual.',
        'Ecualizador: Ajusta las frecuencias de sonido a tu gusto.',
        'Crossfade: Transición suave y continua entre canciones.',
        'Transición de portadas: Animación fluida al cambiar de canción.',
        'Cola de reproducción rediseñada: Ubicada debajo del reproductor para un acceso más rápido.',
        'Gestión de archivos: Mantén presionada una canción para eliminarla directamente de tu dispositivo desde la app.',
      ],
    ),
    _ReleaseEntry(
      version: '1.0.0',
      title: 'Lanzamiento inicial',
      changes: [
        'Lanzamiento inicial: Primera versión pública de uMusic, reproductor de música local offline con estética Frutiger Aero.',
      ],
    ),
  ];

  void _copy(BuildContext context, String label, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$label copiado: $text'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openUrl(
  BuildContext context,
  String label,
  String url,
) async {
  final uri = Uri.parse(url);
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
    if (await launchUrl(uri, mode: LaunchMode.platformDefault)) {
      return;
    }
  } catch (_) {}

  if (!context.mounted) return;
  _copy(context, label, url);
}

  void _showChangelog(BuildContext context) {
    final c = context.aero;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.80;
    final latest = _changelog.first;
    final history = _changelog.skip(1).toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            decoration: BoxDecoration(
              color: c.isDark
                  ? const Color(0xF50C243B)
                  : const Color(0xF8F3FBFE),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: c.border, width: 1.2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.textSecondary.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Registro de cambios',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      '${_changelog.length} versiones',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: ScrollConfiguration(
                    behavior: const AeroScrollBehavior(),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        // Versión actual destacada como topic principal
                        _ReleaseCard(release: latest),
                        if (history.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                            child: Row(
                              children: [
                                Text(
                                  'Historial de versiones',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: c.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Divider(
                                    height: 1,
                                    color: c.border.withValues(alpha: 0.6),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (var i = 0; i < history.length; i++) ...[
                            _ReleaseCard(release: history[i]),
                            if (i < history.length - 1)
                              const SizedBox(height: 10),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final topPadding = MediaQuery.paddingOf(context).top + kToolbarHeight + 8;

    return Stack(
      children: [
        const Positioned.fill(
          child: RepaintBoundary(child: AeroBackground()),
        ),
        Scaffold(
          backgroundColor: Colors.transparent,
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            title: const Text(
              'Acerca',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          body: ScrollConfiguration(
            behavior: const AeroScrollBehavior(),
            child: ListView(
              cacheExtent: 1200,
              padding: EdgeInsets.fromLTRB(16, topPadding, 16, 32),
              children: [
                // 1. Tarjeta de desarrollador
                GlassCard(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
                  radius: 24,
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Desarrollador',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [c.ribbonA, c.primary],
                          ),
                          border: Border.all(color: c.glassBorder, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: c.primary.withValues(alpha: 0.30),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'AD',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: c.onPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        devName,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        devRole,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: c.primary,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 2. Apoya el desarrollo
                _SectionCard(
                  title: 'Apoya el desarrollo',
                  children: [
                    _AboutRow(
                      icon: Icons.code_rounded,
                      title: 'GitHub',
                      subtitle: 'Resumen del proyecto en GitHub',
                      onTap: () => _openUrl(context, 'Repositorio', repoUrl),
                    ),
                    _AboutRow(
                      icon: Icons.volunteer_activism_outlined, 
                      title: 'Apoyame :3', 
                      subtitle:
                          'Aporte completamente voluntario si te gusta uMusic y quieres apoyar mi trabajo',
                      onTap: () => _openUrl(context, 'Ko-fi', donateUrl),
                      ),
                    _AboutRow(
                      icon: Icons.bug_report_outlined,
                      title: 'Reportar fallo',
                      subtitle:
                          '¿Encontraste un error o tienes una sugerencia? Repórtalo en el repositorio',
                      onTap: () => _openUrl(
                        context,
                        'Issues de GitHub',
                        '$repoUrl/issues',
                      ),
                    ),
                    _AboutRow(
                      icon: Icons.share_outlined,
                      title: 'Compartir',
                      subtitle: 'Copia el enlace para compartir uMusic',
                      onTap: () => _copy(
                        context,
                        'Enlace de uMusic',
                        'uMusic v$appVersion — $repoUrl',
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 3. Redes Sociales
                _SectionCard(
                  title: 'Redes Sociales',
                  children: [
                    _AboutRow(
                      icon: Icons.terminal_rounded,
                      title: 'GitHub ($githubUser)',
                      subtitle: 'Explora mis otros proyectos',
                      onTap: () =>
                          _openUrl(context, 'Perfil de GitHub', profileUrl),
                    ),
                    _AboutRow(
                      icon: Icons.camera_alt_outlined,
                      title: 'Instagram ($devHandle)',
                      subtitle: 'Sigue las novedades de desarrollo y diseño',
                      onTap: () =>
                          _openUrl(context, 'Instagram', instagramUrl),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 4. Otro
                _SectionCard(
                  title: 'Otro',
                  children: [
                    _AboutRow(
                      icon: Icons.article_outlined,
                      title: 'Registro de cambios',
                      subtitle: 'Ver las novedades',
                      onTap: () => _showChangelog(context),
                    ),
                    _AboutRow(
                      icon: Icons.workspace_premium_outlined,
                      title: 'Licencias de código abierto',
                      subtitle:
                          'Detalles de licencia para software de código abierto',
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'uMusic',
                        applicationVersion: appVersion,
                        applicationLegalese: '© 2026 $devName ($devHandle)',
                      ),
                    ),
                    const _AboutRow(
                      icon: Icons.info_outline_rounded,
                      title: 'Versión',
                      subtitle: appVersion,
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                Center(
                  child: Text(
                    'hecho con mucho cariño en Chile <3',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 10),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _AboutRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: c.primary),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                        color: c.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReleaseEntry {
  final String version;
  final String title;
  final bool isLatest;
  final List<String> changes;

  const _ReleaseEntry({
    required this.version,
    required this.title,
    this.isLatest = false,
    required this.changes,
  });
}

class _ReleaseCard extends StatelessWidget {
  final _ReleaseEntry release;
  const _ReleaseCard({required this.release});

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final highlighted = release.isLatest;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlighted
            ? c.primary.withValues(alpha: c.isDark ? 0.16 : 0.12)
            : c.textPrimary.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted
              ? c.primary.withValues(alpha: 0.50)
              : c.border.withValues(alpha: 0.6),
          width: highlighted ? 1.3 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: highlighted
                      ? c.primary
                      : c.textSecondary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'v${release.version}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: highlighted ? c.onPrimary : c.textPrimary,
                  ),
                ),
              ),
              if (highlighted) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    'ÚLTIMA',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: c.primary,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  release.title,
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: highlighted ? c.textPrimary : c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in release.changes)
            _ChangelogBullet(
              text: item,
              highlighted: highlighted,
            ),
        ],
      ),
    );
  }
}

class _ChangelogBullet extends StatelessWidget {
  final String text;
  final bool highlighted;

  const _ChangelogBullet({
    required this.text,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.aero;
    final sep = text.indexOf(': ');
    final hasLead = sep > 0;
    final baseColor = highlighted ? c.textPrimary : c.textSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: highlighted ? c.primary : c.textSecondary,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: baseColor,
                ),
                children: hasLead
                    ? [
                        TextSpan(
                          text: text.substring(0, sep + 1),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        TextSpan(text: text.substring(sep + 1)),
                      ]
                    : [TextSpan(text: text)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AeroScrollBehavior extends ScrollBehavior {
  const AeroScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    );
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}