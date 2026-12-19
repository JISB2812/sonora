# 0003 · Motor de audio intercambiable

**Contexto.** libmpv de media_kit en Android a veces no abre URLs de YouTube (403, «Failed to open») y viene sin filtros de audio salvo `equalizer`. La app NewPipe usa ExoPlayer con éxito.

**Decisión.** Interfaz `AudioEngine` (`lib/core/engine.dart`) con `MpvEngine` (por defecto) y `ExoEngine` (Media3, Android, opcional en Sonido › «Motor ExoPlayer (beta)»). Las propiedades de mpv (`af`, `pitch`, `user-agent`) se traducen para ExoPlayer.

**Consecuencias.** El relevo (gapless/crossfade) sigue con mpv. ExoPlayer pliega el EQ de 10 bandas a las del equipo. Se podrá hacer ExoPlayer el predeterminado cuando las métricas de calidad lo justifiquen.
