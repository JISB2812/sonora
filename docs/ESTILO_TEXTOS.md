# Guía de estilo de textos

- **Voz (plan 2 · 11.21):** cercana, breve y en **voseo rioplatense** ("Tocá", "Elegí", "podés"). Decidido el 19-12-2026. Frases cortas. Nada de tecnicismos (mpv, extractor, 403) en pantalla; esos van al registro técnico.
- **Botones:** verbo + objeto: "Reproducir", "Guardar lista", "Borrar datos". Evitar "OK"/"Aceptar".
- **Errores:** qué pasó + qué hacemos/qué puede hacer: "No se pudo cargar esta sección" + "Reintentar".
- **Vacíos:** explicar cómo llenarlo: "Reproduce algo y tu Inicio se irá armando solo".
- **Confirmaciones destructivas:** nombrar el objeto y decir si se puede deshacer.
- **Términos únicos:** canción (no tema/track), lista (no playlist en UI), cola, favoritos, descargas, perfil.
- **Mayúsculas:** solo la primera palabra ("Tus artistas", no "Tus Artistas").
- **Números:** separador de miles con punto (1.000).
- **Accesibilidad:** todo botón de icono lleva `tooltip`/`semanticLabel`.

## Voz de marca (plan 2)

| Sí | No |
|---|---|
| «No pudimos cargar esta canción. Probamos otra versión.» | «Error 403: Failed to open.» |
| «Tus listas están al día en 3 equipos.» | «Sync OK.» |
| «Pulsá OK para empezar.» | «Presione el botón de confirmación para iniciar la reproducción.» |

- **TV (11.23):** máximo 4 palabras por botón y 2 líneas por aviso.
- **Errores (11.24):** siempre causa + salida: qué pasó y qué hacemos o qué puede hacer la persona.
- Glosario obligatorio: ver `docs/copy/glosario.md`.
