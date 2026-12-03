# E-Mail-Import

Die App liest neue Mails per IMAP, erkennt Rechnungen und zeigt sie unter **Posteingang** an.
Anhänge (PDF, JPEG, PNG) werden als Beleg gespeichert. Eine Ausgabe entsteht erst nach deiner Bestätigung.
Das Postfach wird nur lesend geöffnet.

## Einrichten

In die `.env` eintragen (Datei nie einchecken):

| Variable | Bedeutung |
|---|---|
| `MAIL_IMAP_HOST` | IMAP-Server deines Anbieters |
| `MAIL_IMAP_PORT` | Standard 993 (immer TLS) |
| `MAIL_IMAP_USER` | Postfach-Anmeldename |
| `MAIL_IMAP_PASSWORD` | App-Passwort des Anbieters, nicht dein Hauptpasswort |
| `MAIL_IMAP_FOLDER` | Standard `INBOX` |
| `MAIL_IMPORT_USER` | Benutzername in der App, dem die Vorschläge gehören |
| `MAIL_IMPORT_DAYS` | Wie weit zurück gesucht wird, Standard 30 |
| `OLLAMA_URL` | Adresse deines Ollama-Dienstes, Form `http://<rechner>:11434` (optional) |
| `OLLAMA_MODEL` | Name eines installierten Modells (optional) |

Ohne Ollama landen unsichere Mails zur Prüfung im Posteingang.
`OLLAMA_URL` muss auf einen eigenen Rechner zeigen: Mailtext wird dorthin unverschlüsselt gesendet.
Ollama hat keine Anmeldung. Läuft es auf dem Host, binde es für Docker nur an die Adresse der
Docker-Bridge (`OLLAMA_HOST=<bridge-adresse>`), nicht an alle Netzwerkschnittstellen.
Sagt das Modell „keine Rechnung“, erscheint die Mail nicht im Posteingang.

Pro Lauf werden höchstens 100 neue Mails geprüft; den Rest holt der nächste Lauf.

## Starten

    npm install
    npm run migrate

Danach in der App **Posteingang → Postfach prüfen**, oder per Cron:

    node scripts/mail-import.js

## Erneut prüfen

Bereits geprüfte Mails werden übersprungen. Nach geänderten Regeln:

    DELETE FROM mail_seen;

Schon angelegte oder verworfene Vorschläge entstehen dabei nicht doppelt.
