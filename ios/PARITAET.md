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
| Einnahmen / Ausgaben (Listen, Filter, Suche, Detail) | offen | |
| Konten, Kategorien | offen | |
| Wiederkehrende Buchungen, Rechnungen, Belege, Steuer | offen | |
| Import, Protokoll, Benutzer, Updates, Konto, Stammdaten | offen | |
| Anlegen/Bearbeiten (außer Erfassen einer Buchung) | offen | |

## Swift-Dateien, die noch nie kompiliert wurden
- `FinanceManager/Design/Theme.swift`
- `FinanceManager/Views/RootTabs.swift`
- `FinanceManager/Core/DashboardModels.swift`
- `FinanceManager/Views/DashboardModel.swift`, `DashboardView.swift`, `DashboardParts.swift` (Swift Charts)
- geändert, ebenfalls ungeprüft: `Core/APIClient.swift`, `Core/AppModel.swift` (nur `apiClient`), `App.swift`, `Views/EntryView.swift`, `Views/HistoryView.swift`, `Views/LoginView.swift`

(Alle übrigen Dateien liefen laut Nutzer bereits auf dem Gerät, bis auf die oben genannten Änderungen.)

## Schnittstelle (`/api/v1`)
Bestehend: `login`, `logout`, `bootstrap`, `POST/DELETE transactions`. Neue Endpunkte siehe unten (je Scheibe).

- `GET /dashboard?period=…&account=…&currency=…&start=…&end=…` – ruft dieselbe `loadDashboard` wie die Web-Seite auf
  (`src/api/read-routes.js`). Test: `tests/api.test.js` (401 ohne Token, Filter-Weitergabe, 422).
  Gegen eine echte PostgreSQL-Instanz (Migrationen, Benutzer, Token per Login, drei Buchungen) geprüft: 200 mit Token,
  401 ohne, 422 bei fremdem Konto. Die Swift-Modelle wurden nur gegen diese JSON-Antwort von Hand abgeglichen.
