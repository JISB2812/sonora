# Sonora · Producto

## Visión
Música gratis, sin anuncios ni cuentas, para toda la familia en teléfono, TV y PC.

## Métrica norte
% de canciones que suenan sin error al primer toque. Meta: > 98 %. Fuente: registro técnico y saltos automáticos.

## Personas
1. **Dueño técnico:** instala, configura, reporta fallos.
2. **Familiar no técnico:** quiere tocar y escuchar; usa Inicio y búsqueda.
3. **Sala de estar (TV):** control remoto, radio y listas largas.
4. **PC de trabajo:** teclado, mini reproductor, concentración.

## Recorrido objetivo
Abrir → elegir perfil → primera canción sonando en **< 5 s**.

## Priorización (RICE)
Puntaje = Alcance × Impacto × Confianza ÷ Esfuerzo. Se revisa al inicio de cada ciclo; el plan de 240 mejoras está en el PDF del proyecto.

## Hoja de ruta
- **Q1:** fiabilidad de audio (ExoPlayer en Android), migración a SQLite, caché de streams.
- **Q2:** páginas de artista/álbum, Android Auto, Cast.
- **Q3:** gapless/crossfade, widget Android, mini reproductor Windows.

## Ciclo de publicación
- Estable cada 2 semanas; correcciones cuando hagan falta.
- 20 % de cada ciclo para deuda técnica y pruebas.

## Definición de terminado
Código con test (si aplica), textos según ESTILO_TEXTOS.md, probado en Android, TV y Windows, accesibilidad revisada, nota en README.

## Gestión de riesgos
YouTube puede cambiar: escalera de fuentes (NewPipe → YTM → yt-dlp → explode), sonda en CI y registro técnico.

## Benchmark (trimestral)
Spotify, YouTube Music, Rustle, ViMusic: comparar Inicio, búsqueda, letras, offline y TV.

## Legal
Uso personal. No se publica en tiendas. Fuentes no oficiales; respetar los términos de cada servicio.

## Retrospectiva (plantilla tras cada versión)
- ¿Qué salió bien?
- ¿Qué falló o costó?
- ¿Qué cambiamos en el próximo ciclo?
