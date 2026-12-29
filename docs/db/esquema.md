# Esquema de la base local (SQLite) · versión 7

Archivo: `sonora.db` en la carpeta de soporte de la app (web: `sqlite3.wasm` + IndexedDB).
Migraciones en `lib/core/db.dart` (`_steps`), una lista por versión; `PRAGMA user_version` marca la aplicada.
Regla: **nunca** editar un paso ya publicado; agregar uno nuevo y subir `schemaVersion`.

| Tabla | Clave | Para qué | Desde |
|---|---|---|---|
| tracks | id | JSON de cada canción conocida (compartido entre perfiles) | v1 |
| profiles | id | Perfiles: nombre, color, PIN (hash), orden | v1 |
| favorites | profile_id, track_id | Favoritas por perfil, con orden | v1 |
| history | profile_id, track_id | Último uso por canción (orden) | v1 |
| plays | id | Cada escucha: artista, fecha, segundos, salto. Índices por fecha y artista | v1 |
| playlists | id | Listas propias (src = origen importado), descripción y fijada (v3) | v1/v3 |
| playlist_items | playlist_id, pos | Canciones de cada lista; `added` = fecha (v3) | v1/v3 |
| kv | profile_id, key | Valores sueltos (perfil '' = global, p. ej. `migrated`, `sync:<colección>`) | v1 |
| podcast_subs / podcast_progress | perfil + feed / episodio | Suscripciones y avance de podcasts | v1 |
| source_stats | source | Éxitos/fallos/ms por fuente de audio (ordena la escalera) | v1 |
| downloads | track_id | Archivos descargados: ruta, tamaño, calidad | v2 |
| track_styles | profile_id, track_id | Estilo asignado a cada canción | v3 |
| profile_settings | profile_id, key | Ajustes guardados por perfil (`Settings.perProfileKeys`) | v4 |
| skins | id | Estilos creados por el usuario (`spec` = JSON de tokens) | v4 |
| ratings | profile_id, track_id | Me gusta (1) / No me gusta (-1) | v5 |
| blocked | profile_id, kind, value | «No recomendar» canción o artista | v5 |
| plays_by_day (vista) | — | Escuchas, segundos y saltos por día | v5 |
| co_plays | profile_id, a, b | Grafo de co-escucha: qué canción sigue a cuál; peso con vida media de 30 días | v6 |
| sync_items | profile_id, coll, item | Fecha (`t`), huella (`h`; NULL = borrado), autor (`updated_by`) y versión local (`rev`) de cada elemento que se sincroniza | v7 |
| sync_meta | id = 1 | Último `rev` de esta base y su seña (`epoch`; cambia al restaurar un respaldo) | v7 |
| outbox | id | Envíos pendientes: `coll` (`sync` = equipo, `escucha` = ListenBrainz), `payload`, `tries`, `next` | v7 |
| cache | key | Respuestas de páginas (`ytm:browse:<id>`) con `fetched` + `ttl` (ms) | v4 |

## Ciclo de la caché
- Fresca (`fetched + ttl > ahora`): se usa sin red.
- Vencida: se pide a la red; si falla, se muestra la vieja.
- Al abrir la app, `cachePrune()` borra lo vencido hace más de 7 días.

## Ajustes por perfil
`lib/core/profile_settings.dart`: al cambiar de perfil se guarda la foto de ajustes del anterior y se aplica la del nuevo; un perfil sin foto hereda los ajustes actuales.

## Sincronización de solo los cambios (v7)
- `plays`, `tracks`, `podcast_progress` y `sync_items` tienen `rev`; lo ponen disparadores (`*_new`, `*_mod`), no el código.
- Cada equipo guarda en `kv` (`'' / sync:peer:<id>`) la seña del otro (`e`), hasta dónde tiene lo suyo (`got`) y hasta dónde tiene el otro lo propio (`sent`). Se envía lo que tenga `rev > sent`.
- Seña distinta, versión anterior de Sonora o un tramo que falta → se envía todo.
- Las fechas (`t`) usan la hora común del grupo (`clockOffset`) y siempre superan a la que reemplazan.
