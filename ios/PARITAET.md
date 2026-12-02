# Parität iOS-App ↔ Web-App

Stand wird mit jeder Scheibe im selben Commit gepflegt. **Nichts davon wurde je kompiliert oder in
Xcode geprüft** (Entwicklung ohne Xcode); die Schnittstelle wird dagegen gegen eine echte
PostgreSQL-Instanz geprüft (siehe „Schnittstelle“).

## Seiten

| Web-Seite | Status | Anmerkung |
|---|---|---|
| Design/Style-Guide | teilweise | `Design/Theme.swift`; Erfassen, Verlauf, Anmeldung umgestellt |
| Navigation (Reiter + Mehr) | teilweise | `RootTabs.swift`; „Mehr“ noch leer |
| Dashboard | offen | |
| Einnahmen / Ausgaben (Listen, Filter, Suche, Detail) | offen | |
| Konten, Kategorien | offen | |
| Wiederkehrende Buchungen, Rechnungen, Belege, Steuer | offen | |
| Import, Protokoll, Benutzer, Updates, Konto, Stammdaten | offen | |
| Anlegen/Bearbeiten (außer Erfassen einer Buchung) | offen | |

## Swift-Dateien, die noch nie kompiliert wurden
- `FinanceManager/Design/Theme.swift`
- `FinanceManager/Views/RootTabs.swift`
- geändert, ebenfalls ungeprüft: `App.swift`, `Views/EntryView.swift`, `Views/HistoryView.swift`, `Views/LoginView.swift`

(Alle übrigen Dateien liefen laut Nutzer bereits auf dem Gerät, bis auf die oben genannten Änderungen.)

## Schnittstelle (`/api/v1`)
Bestehend: `login`, `logout`, `bootstrap`, `POST/DELETE transactions`. Neue Endpunkte siehe unten (je Scheibe).
