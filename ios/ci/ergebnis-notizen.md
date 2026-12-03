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
