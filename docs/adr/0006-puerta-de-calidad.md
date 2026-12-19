# 0006 · Puerta de calidad antes de compilar

**Contexto.** Cada push a `main` publica una Release que los equipos instalan solos; un error llega a toda la familia.

**Decisión.** Job `quality` en `build.yml`: gitleaks (árbol actual), `flutter analyze` y `flutter test` con cobertura. Android, Windows y web dependen de él. Permisos del workflow en solo lectura salvo `release`.

**Consecuencias.** Un fallo corta antes de gastar minutos de compilación. Las claves falsas de pruebas llevan `// gitleaks:allow`.
