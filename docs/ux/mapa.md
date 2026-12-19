# Mapa de navegación (plan 2 · 01.60)

```mermaid
flowchart TD
  A[Bienvenida] --> P{¿Varios perfiles?}
  P -- sí --> Q[¿Quién escucha?] --> S
  P -- no --> S[AppShell]
  S --> I[Inicio]
  S --> B[Buscar]
  S --> L[Biblioteca]
  S --> R[Radio y podcasts]
  S --> J[Ajustes]
  I --> H[«Para ahora» / Continuar aquí]
  I --> M[Mixes, filas, momentos]
  B --> AR[Artista] --> AL[Álbum]
  B --> AL
  L --> F[Favoritas] & LI[Listas] & HI[Historial] & ST[Estadísticas] & D[Descargas]
  S -. barra / «Sonando» .-> N[Reproductor]
  N --> LY[Letra] & SO[Sonido] & CO[Cola] & DV[Dispositivos]
  J --> PE[Personalización] & AC[Actualizaciones] & DI[Diagnóstico] & PR[Privacidad › No recomendar]
```

- Hojas (no rutas): menú de canción, «No recomendar», sonido, dispositivos, temporizador.
- Atrás en TV: pestaña → Inicio → «Pulsá Atrás otra vez para salir».
