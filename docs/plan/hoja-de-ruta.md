# Hoja de ruta y reglas de proceso (plan 2)

## Objetivo del trimestre: calidad percibida (12.21)
- Meta: que cada canción empiece en menos de 2 s (p50) y menos de 5 s (p95), y menos de 1 fallo de carga por cada 50 canciones.
- Cómo se mide: `QualityMetrics` (Ajustes › Diagnóstico › «Calidad en este equipo»): tiempo al primer sonido, arranque de la app y fallos por día.
- Revisión: al cerrar cada versión se anota p50/p95 del equipo de prueba en las notas internas.

## Congelar funciones nuevas (12.23)
- Durante la fase 1 (v1.23.x) solo entran fundaciones, calidad y seguridad.
- Las funciones nuevas del plan esperan a la fase 2 (v1.24+), salvo arreglos pedidos por el usuario.

## Aprobación por fases (12.24)
- Cada fase se aprueba una vez (tarjeta de decisión). El plan 2 completo quedó aprobado el 2026-12-19.
- Dentro de una fase aprobada no se vuelve a preguntar, salvo pasos que no se pueden deshacer (borrar Releases, mover la firma, cambios de cuenta).

## Fases
| Fase | Versiones | Foco |
|---|---|---|
| F1 | v1.23.x | Fundaciones: tokens, foco TV, motor de audio, métricas, CI de calidad, seguridad LAN |
| F2 | v1.24–v1.25 | Experiencia y estilo: Para ahora, Hero, diseños de reproductor, ajustes por perfil |
| F3 | v1.26–v1.27 | Personalización y plataforma |
| F4 | continuo | Mejoras chicas y mantenimiento |

## Publicación
- Cada push a `main` publica una Release. Solo se fusiona con la puerta de calidad (`quality`: gitleaks + analyze + tests) y las compilaciones en verde.
