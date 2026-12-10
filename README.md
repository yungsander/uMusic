<div align="center">

<img src="banner.png" alt="uMusic Banner" width="100%" />

<br />

<h3>Un reproductor de música local con estética Frutiger Aero para Android.</h3>

**[⬇️ Descargar última versión (APK)](https://github.com/yungsander/uMusic/releases/latest)** • **[☕ Apoyar en Ko-fi](https://ko-fi.com/yungsander)** • **Hecho con Flutter** • **Para Android**

</div>

---

## Características

- **Estética Frutiger Aero & Modo Oscuro:** Interfaz translúcida tipo cristal (*Glassmorphism*), ondas vectoriales fluidas y burbujas flotantes inspiradas en los años 2000, con tema claro y oscuro.
- **Colores Dinámicos Globales:** Adapta automáticamente la paleta de colores de toda la aplicación a la carátula en reproducción, con interruptor en Ajustes para alternar con el tema Aero clásico.
- **Recortador de Audio y Creador de Tonos:** Editor nativo con forma de onda interactiva, ajuste fino (`-0.5s` / `+0.5s`), preescucha en bucle, fundido suave de entrada/salida (*fade-in / fade-out*) y exportación directa como tono de llamada, notificación o alarma.
- **Listas Inteligentes y Estadísticas:** Playlists automáticas de *Más reproducidas* y *Escuchadas recientemente*, acompañadas de métricas de tiempo total escuchado y conteo de reproducciones.
- **Letras Sincronizadas Estilo Karaoke:** Busca letras automáticamente (con limpieza de títulos de YouTube/SnapTube), las guarda en caché offline, incluye buscador manual y ajuste de sincronización con efecto de luz y auto-scroll centrado.
- **Temporizador de Apagado:** Programa el apagado por minutos o al final de la pista, con cuenta regresiva en vivo en el reproductor y descenso suave del volumen antes de pausar.
- **Audio Personalizable:** Incluye **Ecualizador** integrado y transición suave (**Crossfade**) entre canciones.
- **100% Offline:** Escanea y reproduce toda tu biblioteca de música local sin necesidad de conexión a internet (y descarga letras cuando tengas conexión para usarlas luego sin red).
- **Experiencia Fluida:** Transiciones animadas entre portadas y letras, además de cola de reproducción accesible directamente debajo del reproductor.
- **Gestión Rápida:** Crea listas de reproducción, edita etiquetas de tus pistas, controla la música desde la pantalla de bloqueo o mantén presionada cualquier canción para eliminarla del dispositivo.
- **Pantalla Acerca e Historial:** Acceso directo al perfil del desarrollador, enlaces externos a GitHub, Instagram y Ko-fi, licencias de código abierto y registro de cambios completo desde la `v1.0.0`.
- **Ligero y Compatible:** App optimizada (~20 MB) con soporte para celulares modernos, antiguos y emuladores.

---

## Capturas de pantalla

<p align="center">
  <img src="ss1.jpeg" width="230" alt="Reproductor modo claro" />
  &nbsp;&nbsp;&nbsp;
  <img src="ss2.jpeg" width="230" alt="Biblioteca modo claro" />
  &nbsp;&nbsp;&nbsp;
  <img src="ss3.jpeg" width="230" alt="Cola de reproducción" />
</p>

<p align="center">
  <img src="ss4.jpeg" width="230" alt="Reproductor modo oscuro" />
  &nbsp;&nbsp;&nbsp;
  <img src="ss5.jpeg" width="230" alt="Biblioteca modo oscuro" />
  &nbsp;&nbsp;&nbsp;
  <img src="ss6.jpeg" width="230" alt="Ecualizador y Crossfade" />
</p>

---

## Instalación en Android

1. Ve a la sección de [**Releases**](https://github.com/yungsander/uMusic/releases) y descarga el archivo `.apk` según tu dispositivo:
   - **`arm64-v8a`:** Para la mayoría de celulares Android modernos *(recomendado)*.
   - **`armeabi-v7a`:** Para celulares Android más antiguos (32 bits).
   - **`x86_64`:** Para emuladores de Android en PC.
2. Abre el archivo descargado desde tu gestor de archivos en Android.
3. Si es la primera vez que instalas una app fuera de Play Store, activa el permiso para **"Instalar aplicaciones desconocidas"**.
4. Si aparece un aviso de Google Play Protect, toca en **"Más detalles" -> "Instalar de todos modos"**.
5. **Actualizar automáticamente con [Obtainium](https://obtainium.imranr.dev/):** Añade `https://github.com/yungsander/umusic` en la app para recibir nuevas versiones al instante.

---

## Tecnologías utilizadas

- **Flutter & Dart** — Framework principal y renderizado gráfico personalizado (`CustomPainter`).
- **Provider** — Gestión de estado reactiva.
- **just_audio & audio_service** — Motor de audio, ecualización y controles en segundo plano.
- **on_audio_query** — Escaneo de metadatos y archivos locales.
- **Android MediaCodec & MediaMuxer** — Extracción de forma de onda y recorte nativo de audio.

---

## Apoya el desarrollo

**uMusic** es un proyecto gratuito y de código abierto. Si disfrutas la aplicación y deseas apoyar su desarrollo de forma totalmente voluntaria, puedes invitarme un café en Ko-fi:

- **[☕ Apoyar en Ko-fi](https://ko-fi.com/yungsander)**
- También puedes apoyar dejando una estrella en el repositorio o reportando sugerencias en [**Issues**](https://github.com/yungsander/uMusic/issues).

---

<div align="center">
  desarrollado con mucho cariño por <a href="https://github.com/yungsander">@yungdresan</a>
</div>
