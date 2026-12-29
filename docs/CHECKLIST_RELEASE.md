# Checklist antes de cada versión

Lo automático lo verifica GitHub Actions; lo manual se revisa en un equipo real.

## Automático (CI)
1. `flutter analyze` sin avisos (lints estrictos).
2. `flutter test` en verde y cobertura informada en el resumen.
3. APK firmado con la clave fija (si no, no se publica la Release).
4. Build de TV: lanzador leanback y banner presentes.
5. Windows: zip e instalador `sonora-windows-setup.exe`.
6. Huellas SHA-256 publicadas en `SHA256SUMS.txt`.
7. Notas de versión generadas desde las líneas "- " del commit.

## Manual (5 minutos)
8. Android: abrir, buscar una canción y que suene en menos de 5 s.
9. Pasar 3 canciones seguidas (siguiente, gesto en la portada y final natural).
10. Descargar una canción y escucharla en modo avión.
11. Android TV: recorrer Inicio con el control y reproducir.
12. Windows: instalar con el .exe, abrir el mini reproductor y volver.
13. Connect: controlar un equipo desde otro (permiso la primera vez).
14. Revisar Ajustes › Registro técnico: sin errores nuevos.
15. Escribir el commit con líneas "- " en lenguaje de usuario (son las Novedades).

## Capturas y publicación
- La Release sale al fusionar el PR (o con una etiqueta `v*`). Un push suelto a `main` no publica.
- Línea opcional en el commit: `Capturas: inicio, sonando, ajustar` (hasta 3 pantallas de `test/vitrina_test.dart`). Sin ella van inicio, sonando y estilos.
- No se publica si falla la prueba en Android (`motores.yml`) o en Windows (`tools/windows_smoke.ps1`).
