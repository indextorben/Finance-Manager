# Ergebnis: Web-App neben iOS-App

Bilder: Web = `ios/ergebnis/web/` (390 pt breit, @2x, Demodaten), iOS = `ios/ci-ergebnisse/shots/` (iPhone 16 Pro, Simulator, CI-Lauf; auf 390 px Breite verkleinert).
Beide Seiten zeigen dieselben **erfundenen** Demodaten (`ios/ci/seed-demo.js`).

| Seite | Status | Web hell | iOS hell | Web dunkel | iOS dunkel | Anmerkung |
|---|---|---|---|---|---|---|
| Anmeldung | teilweise | – | [iOS](ios/ci-ergebnisse/shots/login-light.png) | – | – | Primärer Knopf im Markenverlauf |
| Dashboard | weitgehend angeglichen | [Web](ios/ergebnis/web/dashboard-light.png) | [iOS](ios/ci-ergebnisse/shots/dashboard-light.png) | [Web](ios/ergebnis/web/dashboard-dark.png) | [iOS](ios/ci-ergebnisse/shots/dashboard-dark.png) | Kopf, Auswahlfelder, Vermögenskarte, Kennzahlen wie Web; offen: Sparkline in der Vermögenskarte, „Dashboard anpassen“, Widget-Raster (bewusst nicht) |
| Transaktionen | weitgehend angeglichen | [Web](ios/ergebnis/web/buchungen-light.png) | [iOS](ios/ci-ergebnisse/shots/buchungen-light.png) | [Web](ios/ergebnis/web/buchungen-dark.png) | [iOS](ios/ci-ergebnisse/shots/buchungen-dark.png) | Seitenkopf wie Web; Kartenzeilen statt breiter Tabelle; Filter im Blatt statt Feldleiste |
| Erfassen | iOS-eigen | – | [iOS](ios/ci-ergebnisse/shots/erfassen-light.png) | – | [iOS](ios/ci-ergebnisse/shots/erfassen-dark.png) | Eingabeformular, Web nutzt Modal |
| Konten | weitgehend angeglichen | [Web](ios/ergebnis/web/konten-light.png) | [iOS](ios/ci-ergebnisse/shots/konten-light.png) | [Web](ios/ergebnis/web/konten-dark.png) | [iOS](ios/ci-ergebnisse/shots/konten-dark.png) | Einzelkarten, Outline-Knopf |
| Kategorien | weitgehend angeglichen | [Web](ios/ergebnis/web/kategorien-light.png) | [iOS](ios/ci-ergebnisse/shots/kategorien-light.png) | [Web](ios/ergebnis/web/kategorien-dark.png) | [iOS](ios/ci-ergebnisse/shots/kategorien-dark.png) | Einzelkarten mit Farbbalken, Outline-Knöpfe |
| Wiederkehrend | weitgehend angeglichen | [Web](ios/ergebnis/web/wiederkehrend-light.png) | [iOS](ios/ci-ergebnisse/shots/wiederkehrend-light.png) | [Web](ios/ergebnis/web/wiederkehrend-dark.png) | [iOS](ios/ci-ergebnisse/shots/wiederkehrend-dark.png) | Art-Etikett, Outline-Knöpfe; „Jetzt buchen“ und Preisvorlage-Etikett fehlen |
| Rechnungen | weitgehend angeglichen | [Web](ios/ergebnis/web/rechnungen-light.png) | [iOS](ios/ci-ergebnisse/shots/rechnungen-light.png) | [Web](ios/ergebnis/web/rechnungen-dark.png) | [iOS](ios/ci-ergebnisse/shots/rechnungen-dark.png) | Karten statt Tabelle (Web-Tabelle scrollt seitlich) |
| Belege | angeglichen (ungeprüft) | [Web](ios/ergebnis/web/belege-light.png) | [iOS](ios/ci-ergebnisse/shots/belege-light.png) | [Web](ios/ergebnis/web/belege-dark.png) | [iOS](ios/ci-ergebnisse/shots/belege-dark.png) | Upload-Karte oben wie Web |
| Steuer | teilweise | [Web](ios/ergebnis/web/steuer-light.png) | [iOS](ios/ci-ergebnisse/shots/steuer-light.png) | [Web](ios/ergebnis/web/steuer-dark.png) | [iOS](ios/ci-ergebnisse/shots/steuer-dark.png) |  |
| Kunden | ungeprüft | [Web](ios/ergebnis/web/kunden-light.png) | [iOS](ios/ci-ergebnisse/shots/kunden-light.png) | [Web](ios/ergebnis/web/kunden-dark.png) | [iOS](ios/ci-ergebnisse/shots/kunden-dark.png) |  |
| Lieferanten | ungeprüft | [Web](ios/ergebnis/web/lieferanten-light.png) | [iOS](ios/ci-ergebnisse/shots/lieferanten-light.png) | [Web](ios/ergebnis/web/lieferanten-dark.png) | [iOS](ios/ci-ergebnisse/shots/lieferanten-dark.png) |  |
| Projekte | ungeprüft | [Web](ios/ergebnis/web/projekte-light.png) | [iOS](ios/ci-ergebnisse/shots/projekte-light.png) | [Web](ios/ergebnis/web/projekte-dark.png) | [iOS](ios/ci-ergebnisse/shots/projekte-dark.png) |  |
| Import | ungeprüft | [Web](ios/ergebnis/web/import-light.png) | [iOS](ios/ci-ergebnisse/shots/import-light.png) | [Web](ios/ergebnis/web/import-dark.png) | [iOS](ios/ci-ergebnisse/shots/import-dark.png) |  |
| Protokoll | angeglichen (ungeprüft) | [Web](ios/ergebnis/web/protokoll-light.png) | [iOS](ios/ci-ergebnisse/shots/protokoll-light.png) | [Web](ios/ergebnis/web/protokoll-dark.png) | [iOS](ios/ci-ergebnisse/shots/protokoll-dark.png) | Zeile mit Aktion, Zeit, Benutzer, Objekt wie Web-Spalten |
| Updates | ungeprüft | [Web](ios/ergebnis/web/updates-light.png) | [iOS](ios/ci-ergebnisse/shots/updates-light.png) | [Web](ios/ergebnis/web/updates-dark.png) | [iOS](ios/ci-ergebnisse/shots/updates-dark.png) |  |
| Benutzer | angeglichen (ungeprüft) | [Web](ios/ergebnis/web/benutzer-light.png) | [iOS](ios/ci-ergebnisse/shots/benutzer-light.png) | [Web](ios/ergebnis/web/benutzer-dark.png) | [iOS](ios/ci-ergebnisse/shots/benutzer-dark.png) | Karte mit Rolle/Status-Etiketten; Benutzer anlegen bleibt in der Web-App |
| Konto | ungeprüft | [Web](ios/ergebnis/web/konto-light.png) | [iOS](ios/ci-ergebnisse/shots/konto-light.png) | [Web](ios/ergebnis/web/konto-dark.png) | [iOS](ios/ci-ergebnisse/shots/konto-dark.png) |  |

## Ehrlicher Stand

- **Gebaut und gelaufen:** Die App wird in GitHub Actions (macOS, Simulator, XcodeGen) kompiliert und die
  Bildschirmtour läuft durch. Das ist der erste echte Nachweis; vorher war nichts je kompiliert worden.
- **Gefundener und behobener Fehler:** Dashboard und Buchungsliste bekamen 404, weil `?` in den
  Adressen als `%3F` kodiert wurde.
- **Hell und Dunkel** laufen im Simulator beide durch (Umschaltung per `simctl ui … appearance`).
- **Noch nicht verglichen/angeglichen:** Alle Zeilen mit „ungeprüft“ wurden noch nicht gegen die
  Web-Seite abgeglichen. „Status“ beschreibt nur meine Einschätzung auf Basis der Bilder, kein
  Pixelvergleich.
- **Web-App in Handybreite** ist selbst eine Desktop-Seite mit horizontalem Scrollen (Tabellen); die iOS-App
  zeigt dieselben Daten bewusst als Karten.
- **Schnittstelle:** gegen echte PostgreSQL 16 geprüft (lokal und in CI mit den Demodaten).
- Nicht gemacht/blockiert: Artefakt-Download aus der Cloud-Sitzung (Proxy sperrt den Speicher), darum
  schreibt der Lauf Logs und verkleinerte Bilder auf diesen Zweig (`ios/ci-ergebnisse/`). Ein eigener Zweig
  `ci/ios-ergebnisse` wurde nicht angelegt (Schreiben auf andere Zweige ist dieser Sitzung nicht erlaubt).

- Erzeugt mit `python3 ios/ci/make-ergebnis.py` (Bilder müssen vorhanden sein).
- Bekannte Abweichungen: Web hat Hauptknöpfe („Konto hinzufügen“) im Seitenkopf, iOS in der Navigationsleiste (＋).

- **Nicht 1:1:** „weitgehend angeglichen“ heißt: Aufbau, Farben und Abstände stimmen sichtbar überein, aber nicht pixelgenau; alle Seiten mit „ungeprüft“ sind noch nicht verglichen. Die Web-Seite zeigt auf dem Handy Desktop-Tabellen, die iOS-App Karten.
- Letzter Stand der CI: Läufe grün, Ergebnisse werden jetzt ohne Rebase zurückgeschrieben (zuvor gingen sie durch abgebrochene Läufe verloren).
