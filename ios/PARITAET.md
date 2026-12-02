# Parität iOS-App ↔ Web-App

Stand wird mit jeder Scheibe im selben Commit gepflegt. **Nichts davon wurde je kompiliert oder in
Xcode geprüft** (Entwicklung ohne Xcode); die Schnittstelle wird dagegen gegen eine echte
PostgreSQL-Instanz geprüft (siehe „Schnittstelle“).

## Seiten

| Web-Seite | Status | Anmerkung |
|---|---|---|
| Design/Style-Guide | teilweise | `Design/Theme.swift`; Erfassen, Verlauf, Anmeldung umgestellt |
| Navigation (Reiter + Mehr) | teilweise | `RootTabs.swift`; „Mehr“ noch leer |
| Dashboard | teilweise | Vermögen, Kennzahlen, Cashflow- und Kategorie-Diagramm, Budget, Prognose, Zahlungen, Insights, Letzte, Konten. Offen: eigener Zeitraum, Kontoauswahl/Währung, Widget-Layout |
| Einnahmen / Ausgaben (Listen, Filter, Suche, Detail) | teilweise | Reiter „Buchungen“: Art, Status, Suche, Seiten à 25, Detail. Offen: Filter nach Konto/Kategorie/Zeitraum/Bereich in der Oberfläche (Endpunkt kann es), Duplikat-Filter |
| Konten, Kategorien | fertig (nur Ansicht) | unter „Mehr“; Konto-Detail mit Buchungen noch offen |
| Wiederkehrende Buchungen, Rechnungen, Belege, Steuer | teilweise | Nur Ansicht unter „Mehr“. Belege: nur Angaben, keine Datei-Vorschau/-Download. Währung bei diesen Listen fest EUR (Server liefert sie nicht mit) |
| Import, Protokoll, Benutzer, Updates, Konto, Stammdaten | offen | |
| Anlegen/Bearbeiten (außer Erfassen einer Buchung) | offen | |

## Swift-Dateien, die noch nie kompiliert wurden
- `FinanceManager/Design/Theme.swift`
- `FinanceManager/Views/RootTabs.swift`
- `FinanceManager/Core/DashboardModels.swift`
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
