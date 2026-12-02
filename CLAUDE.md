# Projektregeln – Finance-Manager

## Second Brain (Obsidian)
Alle Markdown-Notizen, die über die aktuelle Aufgabe hinaus Bestand haben sollen
(Recherche, Entscheidungen, Projektstand, Lessons Learned – nicht die Code-Doku wie
README), gehören ins Second-Brain-Vault unter `~/Wiki`, **nicht** in dieses
Projektverzeichnis.

- Schema, Ordnerstruktur, Frontmatter, Ingest/Query/Lint-Workflow: siehe `~/Wiki/CLAUDE.md`
  (diese Datei lesen, bevor dort geschrieben wird – sie ist die verbindliche, lebende Quelle).
- Projektseite liegt unter `wiki/projekte/finance-manager.md`.
- **Strukturiert ablegen**: in den passenden Themenordner (`wiki/projekte/`,
  `wiki/entitaeten/`, `wiki/konzepte/`, `wiki/quellen/`, …), nie alles flach oder in einen
  Sammeltopf.
- **Gezielt verlinken**: `[[wikilinks]]` dort setzen, wo eine echte inhaltliche Beziehung
  besteht (z. B. dieses Projekt mit verwandten Projekten, Kunden, Tools, Konzepten) –
  nicht wahllos alles mit allem verknüpfen.

Gilt für jeden Agenten (Claude Code, Codex, OpenCode o. a.), unabhängig vom Tool.

## Skills & Anonymisierung
Vor jeder Aufgabe passende Skills per Skill-Tool laden (siehe globale `~/.claude/CLAUDE.md`).
In jeder Ausgabe (auch Second-Brain-Notizen zu diesem Projekt) werden echte Namen/Kontakt-
/Adressdaten von Personen und Firmen durch Rollenbezeichnungen ersetzt, nie im Klartext
übernommen — Details siehe globale `~/.claude/CLAUDE.md` und `~/Wiki/CLAUDE.md`.
