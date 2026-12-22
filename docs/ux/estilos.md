# Estilos de Sonora

Cada estilo es un registro de datos (`PlayerSkin` + `SkinFx`, en
`lib/ui/skins/catalog.dart` y `fx.dart`). Para sumar uno: agregá el registro,
su fondo en `scenes.dart` y, si hace falta, un objeto central en `cores.dart`.

## De dónde sale cada tema del PDF «25 Temas Personalizables»

| N.º | Tema del PDF | Estilo en Sonora |
|---|---|---|
| 1 | Vinilo Dorado | `vinilo` (y `tocadiscos`) |
| 2 | Neon Synthwave 80s | `retro80` |
| 3 | Grunge Zine 90s | `grunge` |
| 4 | Cyber Y2K | `y2k` |
| 5 | Minimalista Zen | `zen` (y `minimal`) |
| 6 | Festival Solar | `solar` |
| 7 | Sinfonía Imperial | `sinfonia` |
| 8 | Club Nocturno | `club` |
| 9 | Futuro Espacial | `espacial` (y `futurista`, `galaxia`) |
| 10 | Anime Neon | `animeneon` (y `anime`) |
| 11 | Rock Edition | `rock` |
| 12 | Pixel Arcade | `pixel` |
| 13 | Cyberpunk | `cyberpunk` |
| 14 | Océano | `oceano` |
| 15 | Aurora Boreal | `aurora` |
| 16 | Lámpara de Lava | `lava` |
| 17 | Vaporwave Pastel | `vaporwave` |
| 18 | Matrix OLED | `matrix` |
| 19 | Cazadores | `gremio` |
| 20 | Frutiger Aero | `aero` |
| 21 | Bosque de acuarela | `bosque` |
| 22 | Bauhaus y Terrario | `bauhaus`, `terrario` |
| 23 | Épocas de Oro | `steampunk`, `noir`, `gatsby` |
| 24 | System RPG HUD | `sistema` |
| 25 | Shonen Beat | `shonen` |

## Qué quedó afuera y por qué

- Reverberación de salas, audio 3D, saturación de válvulas y ruido de púa: el
  motor de audio solo trae ecualizador. Cada estilo sugiere uno.
- Filtro por BPM y vibración con el bombo: no hay datos de tempo.
- Visualizadores y ondas son decorativos: el audio no se analiza.
- Sin personajes, logos ni nombres de obras ajenas; todo el dibujo es propio.
- Las letras son OFL; las licencias están en `assets/fonts/licencias/`.
