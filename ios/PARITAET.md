# Parität iOS-App ↔ Web-App

## Fortsetzung (für die nächste Sitzung)

**Stand:** Der Swift-Code wird jetzt in GitHub Actions auf einem macOS-Runner **wirklich kompiliert**
(Workflow `.github/workflows/ios.yml`, Auslöser: Push auf `feature/ios-parity`). Der erste Lauf hat
App und UI-Test-Ziel fehlerfrei gebaut; die Bildschirmtour (hell und dunkel, alle Seiten) läuft grün – siehe
`ios/ERGEBNIS.md` für den Stand je Seite. Gefundener Fehler: `?` in API-Adressen wurde kodiert (behoben).

**Stand Scheibe vom 03.12.2026:**  Dashboard-Untertitel jetzt wie im Web (Vermögensvergleich als Satz; ungebaut). `npm test` grün (45/45, nach `npm ci`). Bildschirmtour: Die System-Abfrage „Passwort sichern?“ verdeckte das Dashboard-Foto; `dismissPasswordPrompt` sucht jetzt in App und Systemoberfläche bis 10 s (**ungebaut, ungeprüft** – erst der nächste CI-Lauf zeigt es). Dashboard-Karte heißt wie im Web „Gesamtvermögen“. Offen: Zeitraum-/Konto-Auswahl sichtbar statt im Menü, alle „ungeprüft“-Seiten in `ios/ERGEBNIS.md`.

**Wie die Schleife läuft**

1. Änderung pushen → Workflow startet: XcodeGen, `xcodebuild build-for-testing` (Simulator), PostgreSQL +
   API mit erfundenen Demodaten (`ios/ci/seed-demo.js`, Passwort pro Lauf zufällig, nie eingecheckt),
   UI-Test `ios/FinanceManagerUITests/ScreenshotTourTests.swift` (Anmelden, alle Reiter und „Mehr“-Seiten,
   hell und dunkel).
2. Der letzte Schritt schreibt Logs und auf 390 px verkleinerte Fotos nach `ios/ci-ergebnisse/` **auf
   denselben Zweig** (Commit „iOS-CI: Ergebnisse …“ mit `[skip ci]`). Vor dem nächsten Push also
   `git pull --rebase`. Abweichung vom Auftrag: nicht in einen Zweig `ci/ios-ergebnisse` – das Schreiben
   in andere Zweige ist dieser Sitzung nicht erlaubt. Das Artefakt `ios-ergebnisse` (inkl. `.xcresult`)
   gibt es zusätzlich, ist aus der Cloud-Sitzung aber nicht herunterladbar (Proxy sperrt den
   Blob-Speicher); Logs der Schritte lassen sich mit `gh api repos/…/actions/jobs/<id>/logs` lesen.
3. Web-Referenz: `ios/ergebnis/web/*.png` (390 pt Breite, @2x, hell/dunkel), erzeugt mit denselben Demodaten
   (`ios/ci/web-shots.js`, lokal gegen die Web-App; lokale PostgreSQL 16 wird nach `pg_ctl … start`
   benötigt). Vergleich Seite für Seite, dann Swift-Views anpassen, pushen, nächster Lauf.
4. Ein Lauf dauert rund 15 Minuten (Simulator-Start, 2 × ~20 Seiten).

**Was kaputt oder offen ist** (Details und Bilder in `ios/ERGEBNIS.md`): siehe dort; Reihenfolge der
Arbeit: grüner Lauf → Dashboard und Buchungen pixelnah → übrige Seiten.

**Regeln, die weiter gelten:** kein Merge auf `main`, kein Deployment, `Core/SyncPolicy.swift` nicht ändern,
keine echten Namen/Zugangsdaten in Repo, Doku und Tests, Antworten und Doku auf Deutsch. Die
Festpasswörter in `docker-compose.yml` Zeile 7 und `docker-compose.mac.yml` Zeile 7 sind weiterhin zu melden
(nicht kopieren).

Stand wird mit jeder Scheibe im selben Commit gepflegt. **Kompiliert wird nur in CI (siehe Fortsetzung), nie lokal in Xcode geprüft** (Entwicklung ohne Xcode); die Schnittstelle wird dagegen gegen eine echte
PostgreSQL-Instanz geprüft (siehe „Schnittstelle“).

## Seiten

| Web-Seite | Status | Anmerkung |
|---|---|---|
| Design/Style-Guide | teilweise | `Design/Theme.swift`; Karten-Zeilen (`themedCards`), Badges, Symbol-Kacheln; Erfassen, Verlauf, Anmeldung, Listen umgestellt. Nicht pixelgenau gegen die Web-Seiten abgeglichen (kein Rendering möglich) |
| Navigation (Reiter + Mehr) | fertig (ungeprüft) | Reiter Übersicht, Buchungen, Erfassen, Verlauf, Mehr; „Mehr“ enthält alle Seiten der Seitenleiste außer Dashboard/Buchungen (Rollen: Updates, Benutzer nur Admin) |
| Dashboard | teilweise | Vermögen, Kennzahlen, Cashflow- und Kategorie-Diagramm, Budget, Prognose, Zahlungen, Insights, Letzte, Konten. Zeitraum (auch eigener), Konto und Währung wählbar (ungeprüft). Monatsbudget festlegen/ändern. Bewusst offen: Widget-Layout (Desktop-Raster, auf dem Handy nicht sinnvoll) |
| Einnahmen / Ausgaben (Listen, Filter, Suche, Detail) | teilweise | Reiter „Buchungen“: Art, Status, Suche, Seiten à 25, Detail. Filter-Blatt: Konto, Kategorie, Zeitraum, Bereich, Status, Duplikate (ungeprüft) |
| Konten, Kategorien | fertig | unter „Mehr“; Konto-Detail = Buchungsliste des Kontos |
| Wiederkehrende Buchungen, Rechnungen, Belege, Steuer | teilweise | Nur Ansicht unter „Mehr“. Belege: Ansehen (Bild/PDF) und Hochladen (Foto/Datei, ohne Zuordnung zu einer Buchung) – ungeprüft. Währung kommt jetzt vom Server (Konto-Währung, sonst Profilwährung). Belege lassen sich einer Buchung (aus den letzten 30) zuordnen oder lösen. Steuer: Einstellungen bearbeiten |
| Import, Protokoll, Benutzer, Updates, Konto, Stammdaten | teilweise | Nur Ansicht. Import: CSV wählen und hochladen (wie die Web-Seite), dazu Liste früherer Importe (Tabelle `imports`, wird nur von der App-Schnittstelle gefüllt). Benutzer und Updates nur für Administratoren (Server prüft Rolle, App blendet sie sonst aus). Updates: Status wird im API-Dienst ermittelt, nicht im Web-Prozess (siehe unten) |
| Anlegen/Bearbeiten | teilweise | Fertig (ungeprüft): Buchung bearbeiten/archivieren, Konto anlegen/archivieren, Kategorie anlegen/bearbeiten/(de)aktivieren, Wiederkehrende anlegen/bearbeiten/pausieren/löschen. Profil ändern, Belege-Upload und CSV-Import sind fertig (ungeprüft). Bewusst nicht umgesetzt (sicherheitskritisch, bleibt in der Web-App): Passwortwechsel, Benutzerverwaltung (anlegen/(de)aktivieren), Update-Prüfung auslösen. Rechnung anlegen und Stammdaten anlegen/löschen sind fertig (ungeprüft); Rechnungen bearbeiten gibt es auch in der Web-App nicht |

## Swift-Dateien, die noch nie kompiliert wurden
- `FinanceManager/Design/Theme.swift`
- `FinanceManager/Views/RootTabs.swift`
- `FinanceManager/Core/DashboardModels.swift`
- `FinanceManager/Views/ReceiptViews.swift` (PhotosPicker, fileImporter, PDFKit)
- `FinanceManager/Core/WriteModels.swift`, `Views/FormScaffold.swift`, `Views/TransactionEditView.swift`, `Views/MasterEditViews.swift`
- `FinanceManager/Core/AdminModels.swift`, `Views/AdminViews.swift`
- `FinanceManager/Core/FinanceListModels.swift`, `Views/FinanceListViews.swift`
- `FinanceManager/Core/ListModels.swift`, `Views/AccountsView.swift`
- `FinanceManager/Core/TransactionModels.swift`, `Views/TransactionsModel.swift`, `Views/TransactionsView.swift`
- `FinanceManager/Views/DashboardModel.swift`, `DashboardView.swift`, `DashboardParts.swift` (Swift Charts)
- geändert, ebenfalls ungeprüft: `Core/APIClient.swift`, `Core/AppModel.swift` (nur `apiClient`), `Views/RootTabs.swift`, `App.swift`, `Views/EntryView.swift`, `Views/HistoryView.swift`, `Views/LoginView.swift`

(Alle übrigen Dateien liefen laut Nutzer bereits auf dem Gerät, bis auf die oben genannten Änderungen.)

## Schnittstelle (`/api/v1`)
Bestehend: `login`, `logout`, `bootstrap`, `POST/DELETE transactions`. Neue Endpunkte siehe unten (je Scheibe).

- `GET /dashboard?period=…&account=…&currency=…&start=…&end=…` – ruft dieselbe `loadDashboard` wie die Web-Seite auf
  (`src/api/read-routes.js`). Test: `tests/api.test.js` (401 ohne Token, Filter-Weitergabe, 422).
  Gegen eine echte PostgreSQL-Instanz (Migrationen, Benutzer, Token per Login, drei Buchungen) geprüft: 200 mit Token,
  401 ohne, 422 bei fremdem Konto. Die Swift-Modelle wurden nur gegen diese JSON-Antwort von Hand abgeglichen.
- `GET /transactions?type&status&scope&account&category&start&end&q&page&sort` und `GET /transactions/:id` – gleiche Filter und
  Datumslogik wie `renderTransactionList` in der Web-App, 25 pro Seite, Suchtext wird für ILIKE maskiert. Tests in `tests/api.test.js`
  (401, Benutzer-ID im ersten Parameter, ungültige Filter ignoriert). Gegen echte PostgreSQL geprüft: Liste, Suche, Detail;
  ein zweiter Benutzer sieht weder Liste noch Detail des ersten (leer bzw. 404).
- `GET /accounts` (gleiche Salden-Abfrage `loadAccountBalances` wie die Web-Seite) und `GET /categories` (mit Anzahl aktiver Buchungen).
  Tests: 401 ohne Token, Benutzer-ID wird durchgereicht, keine fremden Spalten (`user_id`) in der Antwort. Gegen echte PostgreSQL geprüft.
- `GET /recurring`, `/invoices`, `/receipts`, `/tax` – wie die Web-Seiten, alle mit Benutzer-ID. Test: 401 ohne Token, Benutzer-ID in jeder Abfrage.
  Gegen echte PostgreSQL geprüft (Beispieldaten: eine Standardbuchung, eine Rechnung); Belege nur leer geprüft.
- `GET /audit` (eigene Einträge, Administratoren alle, wie die Web-Seite), `/users` und `/updates` (nur ADMIN, sonst 403), `/account`,
  `/master/customers|suppliers|projects` (Tabellenname aus fester Liste), `/imports`. Tests: 401 ohne Token, 403 für Nicht-Administratoren
  ohne Datenbankzugriff, Rollen-Parameter bei `/audit`, kein `user_id` bei Stammdaten. Mit echter PostgreSQL geprüft (Benutzer vs. Administrator).
  **Updates-Einschränkung:** Der Update-Status liegt in der Web-App im Arbeitsspeicher des Web-Prozesses. Die Schnittstelle läuft getrennt und
  fragt GitHub selbst ab (höchstens alle 6 Stunden). „Installiert“ ist dort nur bekannt, wenn `APP_COMMIT` beim API-Dienst gesetzt ist;
  ansonsten zeigt die App „unbekannt“. Hier nicht gegen GitHub getestet (Sandbox ohne Zugriff → Status „Prüfung fehlgeschlagen“).

### Schreibende Endpunkte (`src/api/write-routes.js`)
`PUT /transactions/:id` (mit Duplikatprüfung, 409 + `duplicates`, bestätigbar mit `confirmDuplicate`), `POST /accounts`,
`POST /accounts/:id/archive`, `POST /categories`, `PUT /categories/:id`, `POST /categories/:id/toggle`,
`POST /recurring`, `PUT /recurring/:id`, `POST /recurring/:id/toggle`, `DELETE /recurring/:id`.
Gleiche Regeln wie die Web-App (Validierung, Brutto = Netto + Steuer, Besitzprüfung über `user_id`, Audit-Einträge mit `source: ios`).
Tests: 401 ohne Token, 422 bei ungültiger Eingabe, 404 bei fremdem Datensatz (Mock). Mit echter PostgreSQL geprüft:
Änderung, Duplikat-409, fremder Benutzer bekommt 404, Audit-Zeilen vorhanden.
Noch ohne Endpunkt: Rechnungen, Belege (Upload), Import, Stammdaten, Konto/Passwort, Benutzerverwaltung, Updates auslösen.
- `POST /invoices`, `POST /master/:kind`, `DELETE /master/:kind/:id` (Kunden/Lieferanten werden gelöscht, Projekte archiviert, wie in der Web-App).
  Tests (401, 422, fremder Kunde → 422, fremder Datensatz → 404) und echte PostgreSQL geprüft.
- `POST /receipts` (multipart) und `GET /receipts/:id/file`: Inhalt wird an den ersten Bytes geprüft (PDF/JPEG/PNG, der gemeldete Typ zählt nicht),
  Zufallsname + Endung, Anzeigename ohne Pfad, Größenlimit `UPLOAD_MAX_MB`, Zuordnung nur zu eigenen Buchungen (strenger als die Web-App),
  Download nur eigene Belege mit `nosniff`. Tests mit temporärem Ordner; mit echter PostgreSQL und `curl` geprüft (Upload, falsche Datei, fremde Buchung, fremder Download).
- `POST /import-csv` (Text/CSV, max. 2 MB / 5000 Zeilen): wie die Web-Seite, aber mit Datumsprüfung, Betrag > 0, Trennzeichen aus der Kopfzeile
  (Semikolon erlaubt Dezimalkomma), Eintrag in `imports` und Audit. Test (401, Pflichtspalten, Duplikat, ungültige Zeilen).
- `PUT /dashboard/budget` (Transaktion mit Sperre wie in der Web-App), `PUT /account` (Name, E-Mail, Darstellung, Währung; Rolle nicht änderbar). Tests und echte PostgreSQL.
- `PUT /tax/settings`, `PUT /receipts/:id/transaction` (Beleg zuordnen/lösen, nur eigene Buchungen); `currency` in `/recurring`, `/invoices`, `/tax`.
  Tests und echte PostgreSQL geprüft.
- Optik-Runde 2: gemeinsamer Seitenkopf (`PageHeader`: Eyebrow, Titel, Untertitel wie `.page-header`), Hinweisfeld (`InfoNote`), Pillen (`SummaryChip`),
  Symbol-Kacheln (`IconTile`), Konto-Karten mit Saldo/Anfangssaldo, Kategorie-Karten mit Farbbalken, Standardbuchungs-Karten, Rechnungs-Karten,
  Steuer-Karten, Köpfe mit den Web-Titeln/-Untertiteln auf allen Seiten. Nicht pixelgenau, nicht gerendert.

## Durchsicht (ohne Compiler)
- Swift: `DashboardContent.body` hatte genau 10 Kinder (Limit des ViewBuilder) und wurde in zwei Gruppen geteilt; ungenutzte Hilfs-Views entfernt;
  Klammern aller Dateien per Skript geprüft (`APIClient.swift` meldet einen Fehlalarm durch Zeichenketten mit `\"`). Ein Compiler lief nie.
  Wahrscheinlichste Fehlerquellen beim ersten Bauen: Memberwise-Initialisierer von Views mit `@State`/`@ViewBuilder let`, Chart-Closures mit `enumerated()`,
  `.toolbar`-Inhalte ohne `ToolbarItem`, `Binding`-Hilfen in `TransactionFilterSheet`.
- Endpunkte gegengelesen: alle Abfragen mit `user_id`, feste Tabellenlisten statt Eingaben in SQL, Filterwerte nur als Parameter, Rollenendpunkte
  prüfen vor jeder Abfrage, Upload prüft Inhalt/Größe/Besitz. Hinweis: Wie in der Web-App kann ein angemeldetes Gerät die E-Mail-Adresse ändern
  (ohne Passwortabfrage); die Anmeldung braucht danach weiterhin das Passwort.


## Nachtrag: Erfassen und Verlauf

Beide Seiten sind auf Karten, Seitenkopf und beschriftete Felder umgestellt (CI-Lauf 47059864388, Screenshots hell/dunkel in `ios/ci-ergebnisse/shots/`). Nicht pixelgleich zur Web-App; die Web-Tabellen werden auf dem Handy als Karten gezeigt.

- Dashboard anpassen (PUT /api/v1/dashboard/layout, gegen echte PostgreSQL geprüft), Beleg-Zuordnung beim Upload, Fehleranzeige bei „Jetzt buchen“, Updates mit „Jetzt prüfen“ und Anleitung, „Neu“-Knöpfe unter dem Seitenkopf: umgesetzt (CI-Lauf 47069850760 grün, Screenshots in `ios/ci-ergebnisse/shots/`).
- Bewusst anders: Web-Tabellen als Karten; Buchungsfilter mit Von/Bis statt Monat/„pro Seite“; Layout vom Handy wird einspaltig gespeichert.
- Fehler der Web-App, nicht übernommen: „Invalid Date“ auf der Steuer-Seite, Salden als „10809.70 EUR“.
- Benutzerverwaltung: Benutzer anlegen und Status ändern (POST /api/v1/users, /users/:id/toggle, gegen echte PostgreSQL geprüft); Standardbuchungen ohne Überbreite; Knopf „Rechnung“ unter dem Seitenkopf (CI-Lauf 47075668943 grün).
- Passwort ändern, globale Suche, Export (CSV/XLSX/PDF): umgesetzt (POST /api/v1/account/password, GET /search, GET /export/:format; gegen echte PostgreSQL geprüft; CI-Lauf 47082143110 grün). Nicht übernommen: „Passwort vergessen/Zurücksetzen“ und Ersteinrichtung (E-Mail- bzw. Leer-Datenbank-Abläufe der Web-App).
- Hinweis: Im Buchungen-Screenshot der Tour (Lauf 47082143110) war die Liste noch am Laden; die Tour wartet dort zu kurz.
- Belege löschen (DELETE /api/v1/receipts/:id, gegen echte PostgreSQL geprüft) umgesetzt; Tour wartet bei Buchungen länger, Liste im Screenshot geladen (CI-Lauf 47086657374 grün). Routenabgleich Web gegen API: keine weitere fehlende Funktion außer Passwort-vergessen/Zurücksetzen/Ersteinrichtung.
- Blätter in der Tour fotografiert und geprüft, hell und dunkel (CI-Lauf 47105176963 grün): Dashboard anpassen, Buchungsfilter, Export-Menü, Benutzer erstellen, Passwort ändern, Profil bearbeiten, Suche. Veralteter Profil-Hinweis zum Passwort entfernt.
