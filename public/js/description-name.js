/* Wann sind zwei Bezeichnungen dieselbe? Diese Datei beantwortet das für Browser und
   Server gemeinsam, damit Vorschläge, Angleichen und Vorschlagspool nie auseinanderlaufen. */
(root => {
  'use strict';

  /* Vergleichsschlüssel einer Bezeichnung. Gleicher Schlüssel = dieselbe Bezeichnung.
     Er wird nur zum Vergleichen genutzt und nie angezeigt oder gespeichert.
     Egal sind Groß-/Kleinschreibung, Umlaut-Umschrift, ß/ss, mehrfache Leerzeichen und
     Satzzeichen am Ende. Zahlen, Zusätze und Wörter zählen immer – sonst verschmelzen
     verschiedene Zahlungsempfänger. */
  const TRANSCRIPT = {'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss'};

  function nameKey(value) {
    const name = String(value ?? '')
      .normalize('NFC') // zusammengesetzte Umlaute, wie sie manche Geräte liefern
      .toLowerCase()
      .replace(/[äöüß]/g, letter => TRANSCRIPT[letter])
      .replace(/\s+/g, ' ')
      .trim();
    return name.replace(/[\s.,;:]+$/, '') || name;
  }

  // Die gespeicherte Schreibweise zu einer Eingabe. Eine exakt vorhandene hat Vorrang.
  function canonicalName(names, value) {
    const typed = String(value ?? '').trim();
    const key = nameKey(typed);
    if (!key) return null;
    if (names.includes(typed)) return typed;
    return names.find(name => nameKey(name) === key) ?? null;
  }

  // Treffer zur Eingabe: zuerst Namensanfänge, dann Fundstellen mitten im Namen.
  function rankNames(names, query, limit = 8) {
    const key = nameKey(query);
    // Je Schlüssel nur ein Vorschlag, auch wenn die Liste noch Schreibvarianten enthält.
    const unique = new Map();
    names.forEach(name => { if (!unique.has(nameKey(name))) unique.set(nameKey(name), name); });
    if (!key) return [...unique.values()].slice(0, limit);
    const starts = [], contains = [];
    unique.forEach((name, own) => {
      const at = own.indexOf(key);
      if (at === 0) starts.push(name);
      else if (at > 0) contains.push(name);
    });
    return starts.concat(contains).slice(0, limit);
  }

  const api = {nameKey, canonicalName, rankNames};
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.DescriptionName = api;
})(this);
