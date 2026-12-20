#!/usr/bin/env bash
# Release local (plan 2 · 10.39): verifica, sube la versión y prepara la rama.
# Uso: tools/release.sh 1.33.0 "- Nota para el usuario" ["- Otra nota" …]
# No publica nada: el push a main (vía PR) dispara la Release en CI.
set -euo pipefail
cd "$(dirname "$0")/.."
v=${1:?Falta la versión (p. ej. 1.33.0)}; shift
[[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Versión inválida: $v"; exit 1; }
[ $# -gt 0 ] || { echo "Falta al menos una nota «- …»"; exit 1; }
for n in "$@"; do [[ $n == "- "* ]] || { echo "Cada nota empieza con «- »: $n"; exit 1; }; done
[ -z "$(git status --porcelain)" ] || { echo "Hay cambios sin guardar"; exit 1; }
git fetch -q origin main
git switch -c "v$v" origin/main
flutter analyze --no-fatal-infos
flutter test
sed -i.bak -E "s/^version: .*/version: $v+1/" pubspec.yaml && rm -f pubspec.yaml.bak
printf '%s\n' "$@" > fastlane/metadata/android/es-ES/changelogs/default.txt
git add pubspec.yaml fastlane
{ echo "v$v"; echo; printf '%s\n' "$@"; } | git commit -q -F -
echo "Listo: rama v$v. Subila con: git push -u origin v$v y abrí el PR."
