# Sonora

Reproductor de música ligero para **Android**, **Android TV / Google TV** y **Windows 10/11**, hecho en Flutter con `media_kit` (libmpv). Sin WebView.

## Funciones
- Búsqueda de canciones con scroll infinito.
- Reproducción solo-audio, cola editable (reordenar, quitar, "reproducir a continuación").
- Aleatorio, repetir (todo / una), **radio automática** con canciones relacionadas al terminar la cola.
- Favoritos e historial guardados localmente.
- Vista "Reproduciendo" a pantalla completa.
- Android: notificación, pantalla de bloqueo y segundo plano (`audio_service`).
- Android TV: aparece en el lanzador (banner), navegación con D-pad, teclas multimedia del control.
- Windows: control de volumen, teclas multimedia.

## Compilar
Requiere Flutter estable.
```bash
flutter pub get
flutter build apk --release --split-per-abi   # Android y Android TV
flutter build windows --release                # Windows (desde Windows)
```
GitHub Actions (`.github/workflows/build.yml`) genera los APK y el ZIP de Windows en cada push; con un tag `v*` crea una Release.

## Instalar en Android TV
Copia `app-armeabi-v7a-release.apk` (la mayoría de TV) o `app-arm64-v8a-release.apk` y ábrelo con un gestor de archivos, o: `adb connect <IP_TV> && adb install app-arm64-v8a-release.apk`.

## Aviso
Usa la API no oficial de YouTube (`youtube_explode_dart`). Solo para uso personal; no publicar en tiendas.
