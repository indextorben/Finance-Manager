#!/usr/bin/env python3
"""Erzeugt ios/ERGEBNIS.md: Web neben iOS je Seite (Bildverweise), Status aus Handeingabe unten."""
import os, sys
root = os.path.join(os.path.dirname(__file__), '..')
shots = os.path.join(root, 'ci-ergebnisse', 'shots')
status = {
 # Seite: (Web-Name, iOS-Name, Status, Anmerkung)
 'Anmeldung': (None, 'login', 'angeglichen', 'Primärer Knopf im Markenverlauf'),
 'Dashboard': ('dashboard', 'dashboard', 'teilweise', 'Kennzahlen, Cashflow; Widget-Raster der Web-App bewusst nicht übernommen'),
 'Transaktionen': ('buchungen', 'buchungen', 'teilweise', 'Kartenzeilen statt breiter Tabelle'),
 'Erfassen': (None, 'erfassen', 'iOS-eigen', 'Eingabeformular, Web nutzt Modal'),
 'Konten': ('konten', 'konten', 'teilweise', ''),
 'Kategorien': ('kategorien', 'kategorien', 'ungeprüft', ''),
 'Wiederkehrend': ('wiederkehrend', 'wiederkehrend', 'ungeprüft', ''),
 'Rechnungen': ('rechnungen', 'rechnungen', 'teilweise', ''),
 'Belege': ('belege', 'belege', 'ungeprüft', ''),
 'Steuer': ('steuer', 'steuer', 'teilweise', ''),
 'Kunden': ('kunden', 'kunden', 'ungeprüft', ''),
 'Lieferanten': ('lieferanten', 'lieferanten', 'ungeprüft', ''),
 'Projekte': ('projekte', 'projekte', 'ungeprüft', ''),
 'Import': ('import', 'import', 'ungeprüft', ''),
 'Protokoll': ('protokoll', 'verlauf', 'ungeprüft', ''),
 'Updates': ('updates', 'updates', 'ungeprüft', ''),
 'Benutzer': ('benutzer', 'benutzer', 'ungeprüft', ''),
 'Konto': ('konto', 'konto', 'ungeprüft', ''),
}
out = ['# Ergebnis: Web-App neben iOS-App', '',
 'Bilder: Web = `ios/ergebnis/web/` (390 pt breit, @2x, Demodaten), iOS = `ios/ci-ergebnisse/shots/` (iPhone 16 Pro, Simulator, CI-Lauf; auf 390 px Breite verkleinert).',
 'Beide Seiten zeigen dieselben **erfundenen** Demodaten (`ios/ci/seed-demo.js`).', '',
 '| Seite | Status | Web hell | iOS hell | Web dunkel | iOS dunkel | Anmerkung |', '|---|---|---|---|---|---|---|']
def img(path, label):
    return f'[{label}]({path})' if os.path.exists(os.path.join(root, '..', path)) else '–'
for page, (web, ios, st, note) in status.items():
    cells = []
    for mode in ('light', 'dark'):
        cells.append(img(f'ios/ergebnis/web/{web}-{mode}.png', 'Web') if web else '–')
        cells.append(img(f'ios/ci-ergebnisse/shots/{ios}-{mode}.png', 'iOS'))
    out.append(f'| {page} | {st} | {cells[0]} | {cells[1]} | {cells[2]} | {cells[3]} | {note} |')
out += ['', open(os.path.join(os.path.dirname(__file__), 'ergebnis-notizen.md')).read()]
open(os.path.join(root, 'ERGEBNIS.md'), 'w').write('\n'.join(out))
