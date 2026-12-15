"""Genera el PDF del plan de mejoras desde docs/plan/plan.json.

Uso: python3 tools/plan_pdf.py docs/plan/plan.json salida.pdf
Requiere reportlab y la fuente DejaVuSans.
"""
import json
import sys
from collections import Counter

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (KeepTogether, PageBreak, Paragraph,
                                SimpleDocTemplate, Spacer, Table, TableStyle)

FD = '/usr/share/fonts/truetype/dejavu/'
pdfmetrics.registerFont(TTFont('DV', FD + 'DejaVuSans.ttf'))
pdfmetrics.registerFont(TTFont('DVB', FD + 'DejaVuSans-Bold.ttf'))

ACC = colors.HexColor('#E0484E')
INK = colors.HexColor('#1F2328')
MUT = colors.HexColor('#5E6670')
ST = {'Hecho': colors.HexColor('#1E8E3E'), 'Parcial': colors.HexColor('#B06000'),
      'Pendiente': colors.HexColor('#80868B')}

def S(name, **kw):
    base = dict(fontName='DV', fontSize=10, leading=14, textColor=INK)
    base.update(kw)
    return ParagraphStyle(name, **base)

H1 = S('h1', fontName='DVB', fontSize=30, leading=36)
H2 = S('h2', fontName='DVB', fontSize=17, leading=22, spaceAfter=4)
SUB = S('sub', fontSize=12, leading=16, textColor=MUT)
BODY = S('b')
SMALL = S('s', fontSize=8.5, leading=11.5, textColor=MUT)
TIT = S('t', fontName='DVB', fontSize=10)
NOTE = S('n', fontSize=8.5, leading=11.5, textColor=ST['Parcial'])

def main(src, out):
    d = json.load(open(src))
    ver = d.get('version', '')
    areas = d['areas']
    foot = f'Sonora · Plan de mejoras · estado tras {ver} · diciembre 2026'

    def deco(c, doc):
        c.saveState()
        c.setFont('DV', 8)
        c.setFillColor(MUT)
        c.drawString(18 * mm, 10 * mm, foot)
        c.drawRightString(A4[0] - 18 * mm, 10 * mm, str(doc.page))
        c.restoreState()

    doc = SimpleDocTemplate(out, pagesize=A4, leftMargin=18 * mm, rightMargin=18 * mm,
                            topMargin=18 * mm, bottomMargin=18 * mm,
                            title='Sonora: plan de 240 mejoras', author='Sonora')
    st = []
    allit = [i for a in areas for i in a['items']]
    pr = Counter(i['prio'] for i in allit)
    tot = Counter(i['status'] for i in allit)
    st += [Spacer(1, 40), Paragraph('Sonora', H1), Spacer(1, 6),
           Paragraph('Plan de mejoras', H2),
           Paragraph(f'{len(allit)} mejoras en {len(areas)} frentes · estado actualizado tras la {ver}', SUB),
           Spacer(1, 14),
           Paragraph(f'Prioridades: Alta {pr["Alta"]} · Media {pr["Media"]} · Baja {pr["Baja"]}', BODY),
           Paragraph('Alta = próximo build o siguiente · Media = próximo trimestre · Baja = cuando haya espacio.', SMALL),
           Spacer(1, 10),
           Paragraph(f'<b>Hecho {tot["Hecho"]}</b> · Parcial {tot["Parcial"]} · Pendiente {tot["Pendiente"]}', BODY),
           Spacer(1, 18), Paragraph('Índice', H2)]
    for a in areas:
        st.append(Paragraph(f'<font color="#E0484E"><b>{a["n"]}</b></font>&nbsp;&nbsp;&nbsp;{a["name"]}', BODY))
    st.append(PageBreak())

    # Resumen por área
    st.append(Paragraph('Resumen de avance', H2))
    st.append(Paragraph('Hecho = funciona en la app o el repositorio. Parcial = existe una base o una parte. Pendiente = por hacer.', SMALL))
    st.append(Spacer(1, 8))
    rows = [['Área', 'Hecho', 'Parcial', 'Pendiente', 'Nuevo en ' + ver]]
    for a in areas:
        c = Counter(i['status'] for i in a['items'])
        rows.append([Paragraph(a['name'], BODY), c['Hecho'], c['Parcial'], c['Pendiente'],
                     sum(1 for i in a['items'] if (i.get('since') == ver))])
    rows.append(['Total', tot['Hecho'], tot['Parcial'], tot['Pendiente'], sum(1 for i in allit if (i.get('since') == ver))])
    t = Table(rows, colWidths=[85 * mm, 20 * mm, 20 * mm, 22 * mm, 27 * mm])
    t.setStyle(TableStyle([
        ('FONT', (0, 0), (-1, 0), 'DVB', 9), ('FONT', (0, 1), (-1, -1), 'DV', 9),
        ('FONT', (0, -1), (-1, -1), 'DVB', 9),
        ('ALIGN', (1, 0), (-1, -1), 'CENTER'), ('VALIGN', (0, 0), (-1, -1), 'MIDDLE'),
        ('LINEBELOW', (0, 0), (-1, 0), 0.8, INK), ('LINEABOVE', (0, -1), (-1, -1), 0.8, INK),
        ('ROWBACKGROUNDS', (0, 1), (-1, -2), [colors.white, colors.HexColor('#F5F6F7')]),
        ('TEXTCOLOR', (1, 1), (1, -1), ST['Hecho']), ('TEXTCOLOR', (4, 1), (4, -1), ACC),
    ]))
    st += [t, Spacer(1, 14)]

    nuevos = [(a, i) for a in areas for i in a['items'] if (i.get('since') == ver)]
    if nuevos:
        st.append(Paragraph(f'Avance en {ver} ({len(nuevos)} mejoras)', H2))
        for a, i in nuevos:
            st.append(Paragraph(f'<b>{a["n"]}.{i["n"]:02d}</b>&nbsp; {i["title"]} · '
                                f'<font color="{ST[i["status"]].hexval().replace("0x", "#")}">{i["status"]}</font>', BODY))
        st.append(Spacer(1, 10))

    pend_baja = [(a, i) for a in areas for i in a['items']
                 if i['prio'] == 'Baja' and i['status'] == 'Pendiente']
    if pend_baja:
        st.append(Paragraph('Prioridad baja pendiente y por qué', H2))
        for a, i in pend_baja:
            why = d.get('notes', {}).get(f'{a["n"]}.{i["n"]:02d}', '')
            st.append(Paragraph(f'<b>{a["n"]}.{i["n"]:02d}</b>&nbsp; {i["title"]}' + (f' · {why}' if why else ''), SMALL))
    st.append(PageBreak())

    for a in areas:
        c = Counter(i['status'] for i in a['items'])
        st.append(Paragraph(f'{a["n"]} · {a["name"]}', H2))
        st.append(Paragraph(f'Hecho {c["Hecho"]} · Parcial {c["Parcial"]} · Pendiente {c["Pendiente"]}', SMALL))
        st.append(Spacer(1, 8))
        for i in a['items']:
            col = ST[i['status']].hexval().replace('0x', '#')
            mark = ' <font color="#E0484E">★ ' + ver + '</font>' if (i.get('since') == ver) else ''
            cells = [[Paragraph(str(i['n']), BODY), Paragraph(i['prio'], SMALL),
                      Paragraph(f'<b>{i["title"]}</b>{mark}', BODY),
                      Paragraph(f'<font color="{col}"><b>{i["status"]}</b></font>', BODY)],
                     ['', '', Paragraph(i['desc'], SMALL), '']]
            if i.get('note'):
                cells.append(['', '', Paragraph(i['note'], NOTE), ''])
            it = Table(cells, colWidths=[9 * mm, 14 * mm, 125 * mm, 26 * mm])
            it.setStyle(TableStyle([('VALIGN', (0, 0), (-1, -1), 'TOP'),
                                    ('ALIGN', (3, 0), (3, 0), 'RIGHT'),
                                    ('BOTTOMPADDING', (0, 0), (-1, -1), 1),
                                    ('TOPPADDING', (0, 0), (-1, -1), 1),
                                    ('LINEBELOW', (0, -1), (-1, -1), 0.3, colors.HexColor('#DDDDDD'))]))
            st += [KeepTogether(it), Spacer(1, 3)]
        st.append(PageBreak())
    doc.build(st, onFirstPage=deco, onLaterPages=deco)

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
