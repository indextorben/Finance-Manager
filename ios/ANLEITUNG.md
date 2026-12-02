# iPhone-App „Finanzen“

Schnelles Erfassen von Einnahmen und Ausgaben. Die App spricht mit dem Dienst `api`
(Port 8767), der auf dem Raspberry Pi neben der Web-App läuft.

## 1. Raspberry Pi aktualisieren

**Zuerst** die Version prüfen: `docker-compose.override.yml` braucht Docker Compose ab 2.24.4.
Mit einer älteren Version scheitert jeder `docker compose`-Befehl, auch das normale Update der Web-App.

```bash
sudo docker compose version
```

Nachdem die Änderungen committet und gepusht sind, im Projektordner auf dem Pi:

```bash
git pull --ff-only origin main
```

Einmalig festlegen, auf welcher Adresse die Schnittstelle erreichbar ist, am besten die
Tailscale-IP des Pi (ohne diese Zeile ist sie nur auf dem Pi selbst erreichbar):

```bash
echo "API_BIND=$(tailscale ip -4)" >> .env
```

```bash
APP_COMMIT=$(git rev-parse HEAD) sudo docker compose up -d --build app api
```

Prüfen (die Antwort ist `{"ok":true}`):

```bash
curl "http://$(tailscale ip -4):8767/api/v1/health"
```

## 2. App aufs iPhone laden

Auf dem Mac im Ordner `ios`:

```bash
xcodegen generate && open FinanceManager.xcodeproj
```

In Xcode: Target „FinanceManager“ → Signing & Capabilities → eigenes Team wählen,
iPhone anschließen, als Ziel auswählen, ▶ drücken. Beim ersten Mal auf dem iPhone den
Entwicklermodus einschalten und dem Entwicklerprofil vertrauen.
`xcodegen generate` setzt die Team-Auswahl zurück; danach das Team erneut wählen.
Mit kostenlosem Apple-Konto läuft die Signatur nach 7 Tagen ab, dann erneut ▶ drücken.

## 3. Anmelden

Adresse des Pi (IP oder `name.local`), Benutzername und Passwort wie in der Web-App.
Beim ersten Versuch fragt iOS nach dem Zugriff auf das lokale Netzwerk. Erlauben und
noch einmal auf „Anmelden“ tippen.

Danach bleibt die App angemeldet, solange sie mindestens alle 180 Tage genutzt wird.
Ein Passwortwechsel in der Web-App meldet das iPhone ab.

## Unterwegs und Sicherheit

- Ohne Verbindung zum Pi werden Buchungen auf dem iPhone gesammelt und beim nächsten
  Öffnen im Heimnetz übertragen.
- Die Verbindung ist unverschlüsseltes HTTP und nur fürs Heimnetz gedacht.
  **Port 8767 nicht im Router freigeben.** Für Zugriff von unterwegs ein VPN wie
  Tailscale oder WireGuard nutzen. Bei Tailscale die IP des Pi (100.x.y.z) eintragen,
  nicht den `.ts.net`-Namen: den blockiert iOS ohne HTTPS voraussichtlich. Ohne HTTPS
  freigegeben sind nur private Adressbereiche, Tailscale-IPs und lokale Namen.
- Buchungen aus der App gelten als privat, ohne Steueranteil und bezahlt.
  Geschäftliche oder steuerrelevante Buchungen weiter in der Web-App erfassen.

## Hinweise zur erweiterten App (Branch `feature/ios-parity`)
- Der Dienst `api` erbt die Einstellungen von `app` und damit auch das Volume `uploads_data`; Belege, die über die App hochgeladen werden, liegen im selben Ordner wie die der Web-App.
- Für „Updates“ (nur Administratoren) zeigt der API-Dienst „installiert“ nur, wenn dort `APP_COMMIT` gesetzt ist.
- Passwort ändern, Benutzer verwalten und Updates auslösen gibt es bewusst nur in der Web-App.
- `ios/PARITAET.md` listet, was fertig ist und welche Swift-Dateien noch nie kompiliert wurden. Beim ersten Bauen sind Fehler zu erwarten; bitte die Meldungen zurückgeben.
