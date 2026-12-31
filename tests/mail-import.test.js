const test=require('node:test'),assert=require('node:assert/strict'),fs=require('fs'),os=require('os'),path=require('path');
const {readMail}=require('../src/services/mail/signals');
const {askModel}=require('../src/services/mail/ollama');
const {processMail}=require('../src/services/mail/process');
const {decide}=require('../src/services/mail/decide');

const pdf=Buffer.from('%PDF-1.4 test');
const mail=(extra={})=>({from:{value:[{address:'billing@example.test',name:'Beispiel Strom'}]},subject:'Ihre Rechnung',text:'Rechnungsnummer: RE-2026-001\nGesamtbetrag: 1.234,56 EUR',date:new Date('2026-05-02T10:00:00Z'),attachments:[{filename:'../../rechnung.pdf',content:pdf}],headers:new Map(),...extra});

const fakeDb=()=>{
  const log=[];
  const query=async(sql,params)=>{log.push({sql,params});return sql.startsWith('SELECT')?{rows:[],rowCount:0}:{rows:[{id:'r1'}],rowCount:1}};
  return{log,query,connect:async()=>({query,release(){}})};
};
const run=async(options,m=mail())=>{
  const db=fakeDb(),uploadDir=fs.mkdtempSync(path.join(os.tmpdir(),'mail-'));
  const created=await processMail(m,{db,userId:'u1',uploadDir,knownSuppliers:[],messageKey:'k'.repeat(64),...options});
  return{db,created,files:fs.readdirSync(uploadDir)};
};

test('readMail liest Betrag, Nummer, Datum und säubert den Dateinamen',()=>{
  const r=readMail(mail());
  assert.equal(r.amount,1234.56);
  assert.equal(r.invoiceNumber,'RE-2026-001');
  assert.equal(r.date,'2026-05-02');
  assert.equal(r.attachments[0].name,'rechnung.pdf');
  assert.equal(r.signals.hasPdf,true);
});
test('readMail versteht englische Beträge',()=>{
  assert.equal(readMail(mail({text:'Total: EUR 1,234.56'})).amount,1234.56);
});
test('readMail verwirft falsche Dateitypen und kleine Bilder',()=>{
  const png=Buffer.concat([Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]),Buffer.alloc(100)]);
  const r=readMail(mail({attachments:[{filename:'x.pdf',content:Buffer.from('MZ kein pdf')},{filename:'logo.png',content:png}]}));
  assert.equal(r.attachments.length,0);
});
test('askModel liefert ohne Konfiguration oder bei Fehlern null',async()=>{
  assert.equal(await askModel(readMail(mail()),{url:'',model:''}),null);
  assert.equal(await askModel(readMail(mail()),{url:'http://127.0.0.1:1',model:'m',fetchImpl:async()=>{throw new Error('aus')}}),null);
});
test('processMail legt Beleg und Vorschlag an',async()=>{
  const r=await run({decide:()=>'invoice'});
  assert.equal(r.created,1);
  assert.equal(r.files.length,1);
  assert.ok(r.db.log.some(q=>q.sql.startsWith('INSERT INTO mail_suggestions')));
});
test('processMail speichert bei Nein nur die Prüfsumme',async()=>{
  const r=await run({decide:()=>'unsure',askModel:async()=>false});
  assert.equal(r.created,0);
  assert.equal(r.files.length,0);
  assert.deepEqual(r.db.log.map(q=>q.sql.split('(')[0]),['INSERT INTO mail_seen']);
});
test('processMail behält unsichere Mails, wenn kein Modell antwortet',async()=>{
  const r=await run({decide:()=>'unsure',askModel:async()=>null});
  assert.equal(r.db.log.find(q=>q.sql.startsWith('INSERT INTO mail_suggestions')).params[8],'unsure');
});

// Mindestanforderungen an deine Regeln in decide.js
const signals=(extra={})=>({subjectMentionsInvoice:false,bodyMentionsInvoice:false,attachmentMentionsInvoice:false,hasPdf:false,hasAmount:false,knownSupplier:false,looksLikeAdvertising:false,...extra});
test('decide: eindeutige Rechnung wird erkannt',()=>{
  assert.equal(decide(signals({subjectMentionsInvoice:true,attachmentMentionsInvoice:true,hasPdf:true,hasAmount:true,knownSupplier:true})),'invoice');
});
test('decide: Mail ohne jeden Hinweis wird verworfen',()=>{
  assert.equal(decide(signals()),'ignore');
});
test('decide: Absender mit Abrechnungs-Wort plus PDF ist eine Rechnung',()=>{
  assert.equal(decide(signals({senderMentionsInvoice:true,hasPdf:true})),'invoice');
  assert.equal(decide(signals({senderMentionsInvoice:true})),'unsure');
});
test('readMail erkennt Abrechnungs-Absender an Adresse und Anzeigename',()=>{
  assert.equal(readMail(mail({from:{value:[{address:'billing@example.test',name:'Beispiel'}]}})).signals.senderMentionsInvoice,true);
  assert.equal(readMail(mail({from:{value:[{address:'info@example.test',name:'Buchhaltung Beispiel'}]}})).signals.senderMentionsInvoice,true);
  assert.equal(readMail(mail({from:{value:[{address:'hallo@example.test',name:'Beispiel'}]}})).signals.senderMentionsInvoice,false);
});
test('decide: Werbung gilt nie sofort als Rechnung',()=>{
  assert.notEqual(decide(signals({bodyMentionsInvoice:true,looksLikeAdvertising:true})),'invoice');
});

test('Prüfseite rendert, bucht nur gültige Eingaben und schützt fremde Postfächer',async()=>{
  const express=require('express'),request=require('supertest');
  const mailInbox=require('../src/routes/mail-inbox');
  const row={id:'11111111-1111-4111-8111-111111111111',subject:'<script>x</script>',sender:'a@example.test',date_input:'2026-05-02',certainty:'unsure',receipt_id:null,supplier_name:'Beispiel',invoice_number:null,amount:'12.50'};
  let imported=0;
  const db={query:async sql=>sql.startsWith('SELECT s.*')?{rows:[row],rowCount:1}:{rows:[],rowCount:0},connect:async()=>{throw new Error('darf nicht gebucht werden')}};
  const app=express(),session={user:{id:'u1',name:'Test',role:'USER'}};
  app.set('views',path.join(__dirname,'../src/views'));app.set('view engine','ejs');
  app.use(express.urlencoded({extended:false}),(req,res,next)=>{req.session=session;Object.assign(res.locals,{user:session.user,csrf:'t',path:req.path,updateStatus:null});next()});
  app.use(mailInbox({db,audit:async()=>{},importMail:async()=>{imported++},config:()=>({appUser:'jemand-anderes'})}));
  const page=await request(app).get('/mail').expect(200);
  assert.ok(page.text.includes('&lt;script&gt;x&lt;/script&gt;'));
  assert.ok(page.text.includes('value="12,50"'));
  assert.ok(!page.text.includes('Postfach prüfen</button>'));
  await request(app).post('/mail/import').expect(302);
  assert.equal(imported,0);
  await request(app).post(`/mail/${row.id}/book`).type('form').send({description:'x',date:'2026-05-02',gross:'abc'}).expect(302);
  assert.equal(session.mailNotice.type,'danger');
});

test('importMail liest nur, überspringt Geprüftes und räumt auch nach Fehlern auf',async()=>{
  const {importMail}=require('../src/services/mail/importer');
  const {sha}=require('../src/services/mail/process');
  const calls={lock:null,released:0,logout:0,fetched:[]};
  class ImapFlow{
    mailbox={uidValidity:1n};
    async connect(){}
    async getMailboxLock(folder,options){calls.lock=options;return{release(){calls.released++}}}
    async search(){return[1,2]}
    async fetchAll(){return[1,2].map(uid=>({uid,size:100,envelope:{messageId:'<m'+uid+'>'}}))}
    async fetchOne(uid){calls.fetched.push(uid);return{source:Buffer.from('x')}}
    async logout(){calls.logout++}
  }
  const base=fakeDb();
  const db={...base,query:async(sql,params)=>{
    if(sql.startsWith('SELECT id FROM users'))return{rows:[{id:'u1'}],rowCount:1};
    if(sql.startsWith('SELECT 1 FROM mail_seen'))return{rows:[],rowCount:params[1]===sha('<m1>')?1:0};
    return base.query(sql,params);
  }};
  const options={db,settings:{appUser:'a',folder:'INBOX',days:1,maxBytes:1000},uploadDir:os.tmpdir(),load:()=>({ImapFlow,simpleParser:async()=>mail({attachments:[]})})};
  assert.deepEqual(await importMail({...options,decide:()=>'ignore'}),{checked:1,created:0,failed:0});
  assert.deepEqual(calls.fetched,[2]);
  assert.deepEqual(calls.lock,{readOnly:true});
  await assert.rejects(importMail({...options,decide:()=>{throw new Error('decide fehlt')}}),/decide/);
  assert.equal(calls.released,2);
  assert.equal(calls.logout,2);
  await importMail({...options,decide:()=>'ignore'}); // Sperre ist wieder frei
});

test('Abmelde-Link wird bei einer echt geparsten Mail erkannt',async()=>{
  const {simpleParser}=require('mailparser');
  const parsed=await simpleParser('Subject: Rechnung\r\nList-Unsubscribe: <mailto:x@example.test>\r\n\r\nHallo');
  assert.equal(readMail(parsed).signals.looksLikeAdvertising,true);
  assert.equal(readMail(await simpleParser('Subject: Rechnung\r\n\r\nHallo')).signals.looksLikeAdvertising,false);
});

test('Abmelde-Link: gängige Schreibweisen echter Mails werden erkannt',async()=>{
  const {simpleParser}=require('mailparser');
  const yes=[
    'List-Unsubscribe: <https://example.test/u>',
    'list-unsubscribe: <https://example.test/u?a=1>',
    'List-Id: <liste.example.test>\r\nList-Unsubscribe: <https://example.test/u>',
    'List-Unsubscribe: <mailto:x@example.test>,\r\n <https://example.test/u>',
    'List-Unsubscribe: <https://example.test/u>\r\nList-Unsubscribe-Post: List-Unsubscribe=One-Click',
    'List-Unsubscribe:<https://example.test/u>',
  ];
  for(const header of yes){
    const parsed=await simpleParser(`From: billing@example.test\r\nSubject: Rechnung\r\n${header}\r\n\r\nHallo`);
    assert.equal(readMail(parsed).signals.looksLikeAdvertising,true,header);
  }
});

test('Abmelde-Link: List-Id allein ist kein Abmelde-Link',async()=>{
  const {simpleParser}=require('mailparser');
  const parsed=await simpleParser('Subject: Rechnung\r\nList-Id: <liste.example.test>\r\n\r\nHallo');
  assert.equal(readMail(parsed).signals.looksLikeAdvertising,false);
});
