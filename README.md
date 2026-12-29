# Sonora

[![Build](https://github.com/JISB2812/sonora/actions/workflows/build.yml/badge.svg)](https://github.com/JISB2812/sonora/actions/workflows/build.yml)
[![Última versión](https://img.shields.io/github/v/release/JISB2812/sonora?label=versi%C3%B3n)](https://github.com/JISB2812/sonora/releases/latest)

Guía de uso: [docs/GUIA_USUARIO.md](docs/GUIA_USUARIO.md) · Producto: [docs/PRODUCTO.md](docs/PRODUCTO.md) · Textos: [docs/ESTILO_TEXTOS.md](docs/ESTILO_TEXTOS.md)

Reproductor de música ligero para **Android**, **Android TV / Google TV** y **Windows 10/11**, hecho en Flutter con `media_kit` (libmpv). Sin WebView.

## Funciones
- Búsqueda de canciones con scroll infinito.
- Reproducción solo-audio, cola editable (reordenar, quitar, "reproducir a continuación").
- Aleatorio, repetir (todo / una), **radio automática** con canciones relacionadas al terminar la cola.
- **Perfiles** ("¿Quién escucha?"): cada familiar con su historial y favoritos, guardados solo en el dispositivo; sin cuentas ni servidor.
- Vista "Reproduciendo" a pantalla completa.
- Android: notificación, pantalla de bloqueo y segundo plano (`audio_service`).
- Android TV: aparece en el lanzador (banner), navegación con D-pad, teclas multimedia del control.
- Windows: control de volumen, teclas multimedia.

## Funciones de la v1.9
- Atajos de teclado (Espacio, Ctrl+←/→, Shift+←/→, Ctrl+F, Ctrl+L, Alt+1…5, ayuda con F1 o ?).
- Cambio rápido de perfil desde el avatar del Inicio; "Borrar los datos" por perfil.
- Vibración de confirmación (desactivable), negro puro también en hojas, diálogos y menús, densidad global.
- Tarjetas con rebote al tocar y foco ampliado en TV; respeta "Quitar animaciones" del sistema.
- Insignia "Offline" en canciones descargadas y animación de descarga.
- Letras guardadas en el equipo (300 últimas) y traducción con Gemini.
- ListenBrainz opcional (historial de escuchas abierto, solo token).
- Copiar enlace de YouTube Music, logros en Estadísticas, preguntas frecuentes y encuesta de 1 toque.
- Splash nativo oscuro; APK ofuscado; tests en CI (parser con fuzz, ajustes del Inicio, proxy).

## Funciones de la v1.8
- Inicio rediseñado y personalizable: filtros, "Seguir escuchando", accesos rápidos, mixes, moods, estanterías con esqueleto/reintento y hoja "Personalizar Inicio" (orden, visibilidad, tamaño, géneros).

## Funciones de la v1.7
- Proxy local de audio: pide el audio a YouTube como NewPipe (POST + &range + &rn, User-Agent del cliente, por bloques de 1 MB) con modos de respaldo. Test: test/audio_proxy_test.dart.
- Límites de tiempo en búsquedas y en el asistente IA (con progreso).
- Registro técnico copiable (Ajustes › Actualizaciones y acerca de).
- Sonda de CI (tools/probe, manual): los runners de GitHub están bloqueados por YouTube ("confirm you're not a bot"), así que solo sirve para la búsqueda.

## Funciones de la v1.6
- Carga robusta: límites de tiempo, vigilante de reproducción, otra fuente → otra versión → saltar; precarga de la siguiente.
- Sonido inteligente: EQ automático por canción y salida (auriculares/parlante/TV), afinado opcional con Gemini; panel de sonido rediseñado.
- Radio en vivo (Radio Browser: Chile, géneros, búsqueda, favoritas).
- Podcasts (directorio de Apple + RSS): populares, búsqueda, suscripciones y continuar donde quedaste.

## Funciones de la v1.5
- Botón de sonido en el reproductor: calidad, ecualizador de 10 bandas editable (17 presets), realce, preamplificador, modo noche, velocidad y tono.
- Listas propias (crear, ordenar, borrar) y listas inteligentes (lo más escuchado, descubrimientos).
- Importar playlists/álbumes públicos de Spotify por enlace, o texto/CSV (Exportify).
- "Sugerencias para ti" en Inicio, según lo que escuchas.

## Funciones de la v1.4
- Búsqueda de canciones de YouTube Music (NewPipe en Android/TV, innertube en Windows) con respaldos: corrige errores de los moods y estantes con un solo resultado.
- Radio real de YouTube Music para "Porque escuchaste" y la cola automática.
- Sonido: modo puro, velocidad (0.5x–2x, sin cambiar tono), tono (±6 semitonos), modo noche y preamplificador (+6 dB). Todo con el filtro equalizer, el único incluido en libmpv de media_kit; si un efecto falla, se desactiva y la canción sigue sonando.
- Estilos: Oscuro clásico, Neón morado y Minimal claro.
- Asistente IA (Gemini, clave gratuita propia de Google AI Studio): pide música con tus palabras y arma la lista según tus gustos.

## Funciones de la v1.3
- Bienvenida (perfil, color, géneros) e **Inicio estilo Spotify**: volver a escuchar, moods, "Porque escuchaste…", tus artistas, "Para ti".
- Biblioteca con pestañas (favoritos, historial, descargas, estadísticas).
- Ajustes por categorías; color de acento, negro puro (AMOLED), color dinámico de la carátula.
- **Volumen extra sin distorsión**: preamplificador hasta +12 dB con limitador; modo noche (compresor).

## Funciones de la v1.2
- Calidad de audio (alta / normal / ahorro) para streaming y descargas.
- **Descargas** para escuchar sin conexión.
- **Letras sincronizadas** (LRCLIB) que siguen la canción; toca una línea para saltar.
- Temporizador para dormir, ecualizador con presets y nivelación de volumen (filtros de mpv).
- Tema oscuro / claro / sistema.

## Conexión entre dispositivos
Con Sonora abierta en varios equipos de la misma red Wi-Fi, toca el icono de transmitir (🔊) y elige otro dispositivo: la cola y la posición pasan a ese equipo y este queda como control remoto (play/pausa, saltar, volumen, cola). Descubrimiento por UDP broadcast (puerto 47812) y control por WebSocket. En Windows, permite el acceso en el aviso del firewall.

**Chromecast y Google TV (sin Sonora instalada):** aparecen en la misma lista. Sonora habla el protocolo de Google Cast (`lib/core/cast/`), abre el receptor de Google en la TV y le sirve el audio desde este equipo por la red local, con una dirección al azar que existe solo mientras dura la conexión.

## Autoactualización (Android y Android TV)
Al fusionar un PR en `main` (o con una etiqueta `v*`, o a mano desde Actions) se publica una Release `bN` con los APK; un push suelto se prueba pero no se publica. La app revisa la última Release al abrir y cada 6 h, descarga el APK de su arquitectura y abre el instalador (Android exige confirmar la instalación y permitir "instalar apps desconocidas" la primera vez).

Requiere firma fija: añade en *Settings → Secrets and variables → Actions* los secretos `KEYSTORE_BASE64` (keystore en base64, alias `sonora`) y `KEYSTORE_PASSWORD`. Sin ellos la CI compila pero no publica Releases.

## Versión web (link)
**Recomendado:** en la app de Windows, *Ajustes → Compartir por link* sirve la web desde tu PC (tu IP de casa, que YouTube no bloquea) y crea un link público `https://….trycloudflare.com` con Cloudflare Tunnel. Funciona mientras el PC esté encendido.

**Servidor en la nube** (Render, `render.yaml`): la búsqueda funciona, pero YouTube suele bloquear el audio desde IPs de centros de datos.

`server/` es un servidor Dart que busca, da relacionados y retransmite el audio (el navegador no puede pedir a YouTube por CORS), y sirve la app web compilada. Despliegue con el `Dockerfile` (p. ej. Render: *New → Blueprint* usando `render.yaml`). Local:
```bash
flutter build web && cd server && dart pub get && WEB_DIR=../build/web dart run bin/server.dart
```

## Compilar
Requiere Flutter estable.
```bash
flutter pub get
flutter build apk --release --split-per-abi   # Android y Android TV
flutter build windows --release                # Windows (desde Windows)
```
GitHub Actions (`.github/workflows/build.yml`) genera los APK y el ZIP de Windows en cada push y, al fusionar un PR, publica la Release. Antes la prueba en un emulador de Android contra un YouTube simulado (`integration_test/`) y en un Windows real.

El repo es público: activá el freno de secretos una vez por equipo con `git config core.hooksPath .githooks`.

## Despliegue (cómo se publica)
1. Cambios en una rama → Pull Request (plantilla en `.github/pull_request_template.md`). El CI corre `flutter analyze`, `flutter test` y compila.
2. Al unir a `main`, el CI firma los APK con los secretos `KEYSTORE_BASE64` y `KEYSTORE_PASSWORD` (alias `sonora`) y publica la Release `bN` (N = número de ejecución).
3. Android detecta la Release y se autoactualiza (misma firma = instala encima). Windows: descargar el ZIP.
4. Sin los secretos, el CI compila con firma debug y **no** publica Release.
5. Símbolos de depuración del APK ofuscado: artefacto `sonora-symbols` de cada ejecución (para leer errores).

## Instalar en Android TV
Copia `app-armeabi-v7a-release.apk` (la mayoría de TV) o `app-arm64-v8a-release.apk` y ábrelo con un gestor de archivos, o: `adb connect <IP_TV> && adb install app-arm64-v8a-release.apk`.

## Aviso
Usa la API no oficial de YouTube (`youtube_explode_dart`). Solo para uso personal; no publicar en tiendas.
