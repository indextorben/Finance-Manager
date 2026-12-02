/* Eigenes Vorschlagsfeld für Bezeichnungen. Die Browser-Liste (<datalist>) sieht auf jedem
   Gerät anders aus und filtert anders; dieses Feld verhält sich überall gleich. Die
   <option>-Elemente bleiben die Datenquelle. Beim Verlassen des Feldes wird eine abweichende
   Schreibweise an die vorhandene angeglichen – mit Weg zurück. */
(() => {
  'use strict';

  const options = () => [...document.querySelectorAll('#descriptionSuggestions option')];
  const names = () => options().map(option => option.value);

  function amountText(name) {
    const data = options().find(option => option.value === name)?.dataset;
    if (!data?.gross || !window.FinanceForms) return '';
    const amount = `${window.FinanceForms.formatAmount(data.gross)} €`;
    return data.template ? `${amount} · Vorlage` : amount;
  }

  function element(tag, attributes = {}, text = '') {
    const node = document.createElement(tag);
    Object.entries(attributes).forEach(([key, value]) => node.setAttribute(key, value));
    node.textContent = text;
    return node;
  }

  function enhance(input, index) {
    const listId = `${input.id || `description${index}`}Suggestions`;
    // Ohne das Attribut zeigt der Browser seine eigene Liste nicht mehr an.
    input.dataset.descriptionInput = 'true';
    input.removeAttribute('list');

    const box = element('div', {class: 'name-box'});
    input.before(box);
    const list = element('ul', {class: 'name-list', id: listId, role: 'listbox', 'aria-label': 'Vorschläge für die Beschreibung'});
    list.hidden = true;
    const count = element('span', {class: 'visually-hidden', role: 'status'});
    const note = element('div', {class: 'name-note', role: 'status'});
    box.append(input, list, count);
    box.after(note);

    Object.entries({role: 'combobox', 'aria-autocomplete': 'list', 'aria-expanded': 'false', 'aria-controls': listId, autocapitalize: 'sentences', spellcheck: 'false'})
      .forEach(([key, value]) => input.setAttribute(key, value));

    let active = -1;
    let typed = false;   // nur selbst Getipptes wird angeglichen
    let kept = null;     // bewusst behaltene Schreibweise
    let choosing = false;

    const items = () => [...list.children];

    // Sagt dem Server, dass diese Schreibweise bewusst gewählt wurde und bleiben soll.
    const keepField = element('input', {type: 'hidden', name: 'keep_spelling', value: ''});
    box.append(keepField);
    const keep = name => { kept = name; keepField.value = name ?? ''; };

    function close() {
      list.hidden = true;
      active = -1;
      input.setAttribute('aria-expanded', 'false');
      input.removeAttribute('aria-activedescendant');
      count.textContent = '';
    }

    function highlight(next) {
      const all = items();
      if (!all.length) return;
      active = (next + all.length) % all.length;
      all.forEach((item, i) => item.setAttribute('aria-selected', String(i === active)));
      input.setAttribute('aria-activedescendant', all[active].id);
      all[active].scrollIntoView({block: 'nearest'});
    }

    function open() {
      const matches = window.DescriptionName.rankNames(names(), input.value);
      // Steht die einzige Fundstelle schon vollständig im Feld, gibt es nichts vorzuschlagen.
      if (!matches.length || (matches.length === 1 && matches[0] === input.value)) return close();
      list.replaceChildren(...matches.map((name, i) => {
        const item = element('li', {class: 'name-option', id: `${listId}${i}`, role: 'option', 'aria-selected': 'false'});
        item.dataset.name = name;
        item.append(element('span', {class: 'name-option-label'}, name), element('span', {class: 'name-option-amount'}, amountText(name)));
        return item;
      }));
      active = -1;
      input.removeAttribute('aria-activedescendant');
      list.hidden = false;
      input.setAttribute('aria-expanded', 'true');
      count.textContent = matches.length === 1 ? '1 Vorschlag' : `${matches.length} Vorschläge`;
    }

    // Meldet den neuen Wert so, dass Kategorie und Betrag nachgezogen werden.
    function announce() {
      choosing = true;
      ['input', 'change'].forEach(type => input.dispatchEvent(new Event(type, {bubbles: true})));
      choosing = false;
    }

    function choose(name) {
      input.value = name;
      typed = false;
      note.replaceChildren();
      close();
      announce();
    }

    function snap() {
      if (!typed) return;
      typed = false;
      const before = input.value.trim();
      if (before === kept) return;
      const name = window.DescriptionName.canonicalName(names(), before);
      if (!name || name === input.value) return;
      input.value = name;
      if (name === before) return; // nur Leerzeichen entfernt
      const undo = element('button', {type: 'button', class: 'name-undo'}, 'Meine Schreibweise behalten');
      undo.addEventListener('click', () => {
        keep(before);
        input.value = before;
        note.replaceChildren();
        announce();
        input.focus();
      });
      note.replaceChildren(element('span', {}, `Angeglichen an „${name}“.`), undo);
    }

    input.addEventListener('input', () => {
      if (choosing) return;
      typed = true;
      note.replaceChildren();
      open();
    });
    input.addEventListener('change', () => { if (!choosing) snap(); });
    input.addEventListener('blur', close);
    input.addEventListener('click', () => { if (list.hidden) open(); });
    input.addEventListener('keydown', event => {
      if (event.isComposing) return;
      if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
        event.preventDefault();
        if (list.hidden) open();
        const down = event.key === 'ArrowDown';
        highlight(active === -1 ? (down ? 0 : -1) : active + (down ? 1 : -1));
      } else if (event.key === 'Enter' && !list.hidden && active >= 0) {
        event.preventDefault();
        choose(items()[active].dataset.name);
      } else if (event.key === 'Escape' && !list.hidden) {
        // Erst die Liste schließen, nicht gleich den ganzen Dialog.
        event.preventDefault();
        event.stopPropagation();
        close();
      }
    });
    // Der Fokus bleibt im Feld, solange in der Liste getippt oder geklickt wird.
    list.addEventListener('mousedown', event => event.preventDefault());
    list.addEventListener('click', event => {
      const item = event.target.closest('[role="option"]');
      if (item) choose(item.dataset.name);
    });
    input.closest('.modal')?.addEventListener('hidden.bs.modal', () => {
      typed = false;
      keep(null);
      note.replaceChildren();
      close();
    });
  }

  document.addEventListener('DOMContentLoaded', () => {
    if (!window.DescriptionName) return;
    document.querySelectorAll('input[list="descriptionSuggestions"]').forEach(enhance);
  });
})();
