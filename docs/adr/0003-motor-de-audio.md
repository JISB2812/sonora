# 0003 · Motor de audio intercambiable

**Contexto.** libmpv de media_kit en Android a veces no abre URLs de YouTube (403, «Failed to open») y viene sin filtros de audio salvo `equalizer`. La app NewPipe usa ExoPlayer con éxito.

**Decisión.** Interfaz `AudioEngine` (`lib/core/engine.dart`) con `MpvEngine` (por defecto) y `ExoEngine` (Media3, Android, opcional en Sonido › «Motor ExoPlayer (beta)»). Las propiedades de mpv (`af`, `pitch`, `user-agent`) se traducen para ExoPlayer.

**Actualización (v1.48).** En Android los dos motores van detrás de `EngineSwitch`: si uno no puede con una canción, la toma el otro. mpv sigue siendo el predeterminado. Si el de respaldo rescata dos canciones, ese equipo empieza por él hasta la próxima versión (`Settings.engineLearned`); la elección de la persona no se toca. Los dos se prueban sonando en un emulador (`integration_test/motores_test.dart`, `.github/workflows/motores.yml`).

**Consecuencias.** El relevo (gapless/crossfade) sigue con mpv. ExoPlayer pliega el EQ de 10 bandas a las del equipo. Se podrá hacer ExoPlayer el predeterminado cuando las métricas de calidad lo justifiquen.
