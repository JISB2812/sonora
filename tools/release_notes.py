"""Notas de versión en lenguaje de usuario (plan 2 · 11.33).

Uso: release_notes.py VERSION < git-log-%B
Arma: la fila de docs/plan/versiones.md de esa versión (qué cambia para
la persona) y debajo un renglón por cambio, tomado de los títulos «* …»
del commit unido (o de las líneas «- …» completas si no hay títulos).
"""
import re
import sys

SKIP = re.compile(
    r'co-authored|claude-session|^v\d+\.\d+\.\d+ en el plan|^plan:|^plan de versiones|^ci:|^guía y plan',
    re.I,
)


def summary(version, versiones):
    for line in versiones.splitlines():
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        if len(cells) >= 3 and cells[0] == f'v{version}':
            return cells[2]
    return ''


def bullets(log):
    titles, dashes, cur = [], [], None
    for raw in log.splitlines():
        if raw.startswith('* '):
            titles.append(raw[2:].strip())
        elif raw.startswith('- '):
            cur = raw[2:].strip()
            dashes.append(cur)
        elif cur is not None and raw.startswith('  ') and raw.strip():
            # Renglón que sigue a un «- …» partido en dos.
            dashes[-1] += ' ' + raw.strip()
        else:
            cur = None
    out, seen = [], set()
    for b in titles or dashes:
        if SKIP.search(b) or b.lower() in seen:
            continue
        seen.add(b.lower())
        out.append(b)
    return out[:30]


def main():
    version = sys.argv[1]
    try:
        versiones = open('docs/plan/versiones.md', encoding='utf-8').read()
    except OSError:
        versiones = ''
    s = summary(version, versiones)
    b = bullets(sys.stdin.read())
    if s:
        print(s.rstrip('.') + '.')
        print()
    for x in b:
        print(f'- {x}')


if __name__ == '__main__':
    main()
