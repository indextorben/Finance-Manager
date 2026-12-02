const test=require('node:test'),assert=require('node:assert/strict');
const {nameKey,canonicalName,rankNames}=require('../public/js/description-name');
const {mergeSuggestions,preferredSpelling}=require('../src/services/description-suggestions');

const row=(description,extra={})=>({description,category_id:null,net:'10.00',tax:'0.00',gross:'10.00',uses:'1',template:false,last_used:'2026-01-01',...extra});

test('nameKey ignoriert Groß-/Kleinschreibung und Randleerzeichen',()=>{
  assert.equal(nameKey('  Netflix '),nameKey('netflix'));
  assert.equal(nameKey(null),'');
});
test('nameKey ignoriert Umschrift, Leerzeichen, Unicode-Form und Satzzeichen am Ende',()=>{
  assert.equal(nameKey('Bäckerei'),nameKey('Baeckerei'));
  assert.equal(nameKey('Straße'),nameKey('STRASSE'));
  assert.equal(nameKey('Büro'.normalize('NFD')),nameKey('Büro'));
  assert.equal(nameKey('Miete   Büro.'),nameKey('miete büro'));
  assert.equal(nameKey('...'),'...');
});
test('nameKey hält verschiedene Bezeichnungen auseinander',()=>{
  assert.notEqual(nameKey('Rate 1'),nameKey('Rate 2'));
  assert.notEqual(nameKey('Strom'),nameKey('Strom Garage'));
  assert.notEqual(nameKey('E.ON'),nameKey('EON'));
});
test('rankNames zeigt je Bezeichnung nur eine Schreibweise',()=>{
  assert.deepEqual(rankNames(['Bäckerei','Baeckerei','bäckerei.'],'bä'),['Bäckerei']);
  assert.deepEqual(rankNames(['Miete','miete'],''),['Miete']);
});
test('canonicalName liefert die gespeicherte Schreibweise',()=>{
  assert.equal(canonicalName(['Netflix','Miete'],'netflix '),'Netflix');
  assert.equal(canonicalName(['Netflix','netflix'],'netflix'),'netflix');
  assert.equal(canonicalName(['Netflix'],'Net'),null);
  assert.equal(canonicalName(['Netflix'],''),null);
});
test('rankNames stellt Namensanfänge vor Fundstellen im Namen',()=>{
  assert.deepEqual(rankNames(['Telefon Miete','Miete','Strom'],'mie'),['Miete','Telefon Miete']);
  assert.deepEqual(rankNames(['a','b','c'],'',2),['a','b']);
});
test('mergeSuggestions fasst Schreibvarianten zusammen und wählt die häufigste',()=>{
  const out=mergeSuggestions([row('netflix',{uses:'2',category_id:'neu',last_used:'2026-05-01'}),row('Netflix',{uses:'7',category_id:'alt'})]);
  assert.equal(out.length,1);
  assert.equal(out[0].description,'Netflix');
  assert.equal(out[0].uses,9);
  assert.equal(out[0].category_id,'neu');
});
test('mergeSuggestions gibt der Preisvorlage Vorrang',()=>{
  const [out]=mergeSuggestions([row('Miete',{last_used:'2026-06-01'}),row('Miete',{template:true,gross:'900.00'})]);
  assert.equal(out.gross,'900.00');
  assert.equal(out.template,true);
});
test('mergeSuggestions sortiert nach Häufigkeit und begrenzt erst nach dem Zusammenfassen',()=>{
  const out=mergeSuggestions([row('Strom',{uses:'3'}),row('Büro',{uses:'2'}),row('Buero',{uses:'2'})],1);
  assert.deepEqual(out.map(x=>x.uses),[4]);
});
test('preferredSpelling gleicht nur unbekannte Schreibweisen an',()=>{
  const rows=[row('Bäckerei',{uses:'5'}),row('Baeckerei')];
  assert.equal(preferredSpelling(rows,'bäckerei.'),'Bäckerei');
  assert.equal(preferredSpelling(rows,'Baeckerei'),'Baeckerei');
  assert.equal(preferredSpelling(rows,'Metzgerei'),'Metzgerei');
});
