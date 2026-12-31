// Tests für die Erkennungsregel (decide.js) und ihre Merkmale (signals.js).
// Ergänzt mail-import.test.js: hier stehen die Grenzfälle, die Kombinationen
// und der Weg von der echten Mail bis zum Vorschlag ohne gestubbte Regel.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('fs'),os=require('os'),path=require('path');
const {decide}=require('../src/services/mail/decide');
const {readMail}=require('../src/services/mail/signals');
const {processMail}=require('../src/services/mail/process');

const KEYS=['subjectMentionsInvoice','bodyMentionsInvoice','attachmentMentionsInvoice','senderMentionsInvoice','hasPdf','hasAmount','knownSupplier','looksLikeAdvertising'];
const signals=(extra={})=>({...Object.fromEntries(KEYS.map(k=>[k,false])),...extra});
const pdf=Buffer.from('%PDF-1.4 test');

// Mail ohne Rechnungs-Wörter in Betreff, Text und Anhangsname: nur der Absender
// (oder ein gesetztes Merkmal) entscheidet.
const quietMail=(extra={})=>({from:{value:[{address:'hallo@example.test',name:'Beispiel'}]},subject:'Ihre Unterlagen',text:'Hallo, anbei.',date:new Date('2026-05-02T10:00:00Z'),attachments:[{filename:'dokument.pdf',content:pdf}],headers:new Map(),...extra});

// --- decide(): die Stufen einzeln -----------------------------------------

test('Regel: jede ausdrückliche Nennung plus PDF ergibt eine Rechnung',()=>{
  for(const named of ['subjectMentionsInvoice','attachmentMentionsInvoice','senderMentionsInvoice']){
    assert.equal(decide(signals({[named]:true,hasPdf:true})),'invoice',named);
  }
});
test('Regel: ausdrückliche Nennung ohne PDF bleibt zur Prüfung',()=>{
  for(const named of ['subjectMentionsInvoice','attachmentMentionsInvoice','senderMentionsInvoice']){
    assert.equal(decide(signals({[named]:true})),'unsure',named);
  }
});
test('Regel: Werbung mit Nennung und PDF wird nicht direkt Rechnung',()=>{
  assert.equal(decide(signals({senderMentionsInvoice:true,hasPdf:true,looksLikeAdvertising:true})),'unsure');
  assert.equal(decide(signals({subjectMentionsInvoice:true,hasPdf:true,looksLikeAdvertising:true})),'unsure');
});
test('Regel: nur Fließtext nennt die Rechnung, dann Prüfung',()=>{
  assert.equal(decide(signals({bodyMentionsInvoice:true})),'unsure');
  assert.equal(decide(signals({bodyMentionsInvoice:true,hasPdf:true})),'unsure');
});
test('Regel: Werbung mit nur Fließtext-Nennung wird verworfen',()=>{
  assert.equal(decide(signals({bodyMentionsInvoice:true,looksLikeAdvertising:true})),'ignore');
});
test('Regel: PDF mit bekanntem Lieferanten oder Betrag wird geprüft',()=>{
  assert.equal(decide(signals({hasPdf:true,knownSupplier:true})),'unsure');
  assert.equal(decide(signals({hasPdf:true,hasAmount:true})),'unsure');
});
test('Regel: PDF allein oder Betrag allein wird verworfen',()=>{
  assert.equal(decide(signals({hasPdf:true})),'ignore');
  assert.equal(decide(signals({hasAmount:true,knownSupplier:true})),'ignore');
});
test('Regel: Werbung mit PDF und bekanntem Lieferanten wird nie Rechnung',()=>{
  assert.equal(decide(signals({hasPdf:true,knownSupplier:true,looksLikeAdvertising:true})),'unsure');
});

// --- decide(): Invarianten über alle 256 Kombinationen -----------------------

test('Regel: alle 256 Merkmalskombinationen halten die Invarianten',()=>{
  const seen=new Set();
  for(let bits=0;bits<1<<KEYS.length;bits++){
    const s=signals(Object.fromEntries(KEYS.map((k,i)=>[k,Boolean(bits&(1<<i))])));
    const named=s.subjectMentionsInvoice||s.attachmentMentionsInvoice||s.senderMentionsInvoice;
    const verdict=decide(s);
    seen.add(verdict);
    assert.ok(['invoice','unsure','ignore'].includes(verdict),JSON.stringify(s));
    // 'invoice' nur mit Nennung, PDF und ohne Werbung.
    if(verdict==='invoice')assert.ok(named&&s.hasPdf&&!s.looksLikeAdvertising,JSON.stringify(s));
    // Werbung wird nie direkt Rechnung.
    if(s.looksLikeAdvertising)assert.notEqual(verdict,'invoice',JSON.stringify(s));
    // Ohne jeden Hinweis wird nichts behalten.
    if(!named&&!s.bodyMentionsInvoice&&!s.hasPdf)assert.equal(verdict,'ignore',JSON.stringify(s));
    // 'ignore' nur, wenn kein Hinweis übrig bleibt.
    if(verdict==='ignore')assert.ok(!named&&!(s.bodyMentionsInvoice&&!s.looksLikeAdvertising)&&!(s.hasPdf&&(s.knownSupplier||s.hasAmount)),JSON.stringify(s));
  }
  // Alle drei Stufen werden tatsächlich erreicht.
  assert.deepEqual([...seen].sort(),['ignore','invoice','unsure']);
});

// --- readMail(): Absender-Merkmal -------------------------------------------

test('Absender: gängige Abrechnungsadressen werden erkannt',()=>{
  for(const address of ['rechnungen@example.test','billing@example.test','billing-team@example.test','invoices@example.test','invoice@example.test','faktura@example.test','accounting@example.test','buchhaltung@example.test']){
    assert.equal(readMail(quietMail({from:{value:[{address,name:'Beispiel'}]}})).signals.senderMentionsInvoice,true,address);
  }
});
test('Absender: Groß-/Kleinschreibung spielt keine Rolle',()=>{
  assert.equal(readMail(quietMail({from:{value:[{address:'BILLING@Example.test',name:'Beispiel'}]}})).signals.senderMentionsInvoice,true);
  assert.equal(readMail(quietMail({from:{value:[{address:'x@example.test',name:'BUCHHALTUNG'}]}})).signals.senderMentionsInvoice,true);
});
test('Absender: fehlender Anzeigename oder fehlender Absender stürzt nicht ab',()=>{
  assert.equal(readMail(quietMail({from:{value:[{address:'rechnung@example.test'}]}})).signals.senderMentionsInvoice,true);
  const none=readMail(quietMail({from:undefined}));
  assert.equal(none.sender,'');
  assert.equal(none.signals.senderMentionsInvoice,false);
  assert.equal(none.supplierName,'Unbekannt');
});
test('Absender: Nennung zählt auch ohne Betreff und Anhangsnamen',()=>{
  const info=readMail(quietMail({from:{value:[{address:'billing@example.test',name:'Beispiel'}]}}));
  assert.equal(info.signals.subjectMentionsInvoice,false);
  assert.equal(info.signals.attachmentMentionsInvoice,false);
  assert.equal(info.signals.bodyMentionsInvoice,false);
  assert.equal(info.signals.senderMentionsInvoice,true);
  assert.equal(decide(info.signals),'invoice');
});
test('Absender: ohne Nennung bleibt die Regel bei PDF ohne Betrag verworfen',()=>{
  const info=readMail(quietMail({from:{value:[{address:'hallo@example.test',name:'Beispiel'}]}}));
  assert.equal(info.signals.senderMentionsInvoice,false);
  assert.equal(decide(info.signals),'ignore');
});

// --- processMail(): echte Regel, ohne gestubbtes decide -----------------------

const fakeDb=()=>{
  const log=[];
  const query=async(sql,params)=>{log.push({sql,params});return sql.startsWith('SELECT')?{rows:[],rowCount:0}:{rows:[{id:'r1'}],rowCount:1}};
  return{log,query,connect:async()=>({query,release(){}})};
};
const run=async(m,options={})=>{
  const db=fakeDb(),uploadDir=fs.mkdtempSync(path.join(os.tmpdir(),'rule-'));
  const asked=[];
  const askModel=async info=>{asked.push(info.sender);return options.answer===undefined?null:options.answer};
  const created=await processMail(m,{db,userId:'u1',uploadDir,knownSuppliers:[],messageKey:'k'.repeat(64),askModel});
  const suggestion=db.log.find(q=>q.sql.startsWith('INSERT INTO mail_suggestions'));
  return{created,asked,certainty:suggestion?.params[8],db};
};

test('processMail: Absender mit Abrechnungs-Wort plus PDF wird als Rechnung abgelegt, ohne Modell',async()=>{
  const r=await run(quietMail({from:{value:[{address:'billing@example.test',name:'Beispiel'}]}}));
  assert.equal(r.created,1);
  assert.equal(r.certainty,'invoice');
  assert.deepEqual(r.asked,[]);
});
// mailparser legt alle List-*-Header unter dem Schlüssel "list" ab (siehe unten).
const unsubscribeHeaders=()=>new Map([['list',{unsubscribe:{mail:'x@example.test'}}]]);

test('processMail: Werbung desselben Absenders geht zur Prüfung ans Modell',async()=>{
  const headers=unsubscribeHeaders();
  const r=await run(quietMail({from:{value:[{address:'billing@example.test',name:'Beispiel'}]},headers}),{answer:true});
  assert.deepEqual(r.asked,['billing@example.test']);
  assert.equal(r.certainty,'model');
});
test('processMail: Modell sagt Nein, dann entsteht kein Vorschlag',async()=>{
  const headers=unsubscribeHeaders();
  const r=await run(quietMail({from:{value:[{address:'billing@example.test',name:'Beispiel'}]},headers}),{answer:false});
  assert.equal(r.created,0);
  assert.equal(r.certainty,undefined);
  assert.deepEqual(r.db.log.map(q=>q.sql.split('(')[0]),['INSERT INTO mail_seen']);
});
test('processMail: unauffälliger Absender mit PDF wird verworfen, ohne Modell',async()=>{
  const r=await run(quietMail());
  assert.equal(r.created,0);
  assert.deepEqual(r.asked,[]);
  assert.equal(r.certainty,undefined);
});
test('processMail: Absender-Nennung ohne PDF geht zur Prüfung',async()=>{
  const r=await run(quietMail({from:{value:[{address:'buchhaltung@example.test',name:'Beispiel'}]},attachments:[]}),{answer:null});
  assert.deepEqual(r.asked,['buchhaltung@example.test']);
  assert.equal(r.certainty,'unsure');
});
