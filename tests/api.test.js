const test=require('node:test'),assert=require('node:assert/strict');
const express=require('express'),request=require('supertest');
const createApiRouter=require('../src/api/router');
const {parseTransaction}=require('../src/api/validate');

const valid={id:'3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b',type:'expense',amount:'12,50',description:' Bäcker ',date:'2026-12-02'};

test('Buchung: deutscher Betrag und getrimmte Bezeichnung',()=>{
  const {value}=parseTransaction(valid);
  assert.equal(value.amount,12.5);
  assert.equal(value.description,'Bäcker');
});

test('Buchung: ungültige Eingaben werden abgelehnt',()=>{
  for(const patch of [{id:'x'},{type:'transfer'},{amount:'0'},{amount:'-3'},{description:'  '},{date:'2026-02-30'},{accountId:'1'}])
    assert.ok(parseTransaction({...valid,...patch}).error,JSON.stringify(patch));
});

test('ohne gültiges Token gibt es keine Daten',async()=>{
  const db={query:async()=>({rows:[],rowCount:0})};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  await request(app).get('/api/v1/bootstrap').expect(401);
  await request(app).get('/api/v1/bootstrap').set('Authorization','Bearer falsch').expect(401);
  await request(app).post('/api/v1/transactions').send(valid).expect(401);
  await request(app).post('/api/v1/login').send({login:'a',password:'b'}).expect(401);
});

test('Dashboard: ohne Token 401, mit Token Weitergabe der Filter und Benutzerdaten',async()=>{
  const none={query:async()=>({rows:[],rowCount:0})};
  const bare=express().use('/api/v1',createApiRouter({db:none,verifyPassword:async()=>false,loadDashboard:async()=>({})}));
  await request(bare).get('/api/v1/dashboard').expect(401);

  const seen=[];
  const db={query:async()=>({rows:[{id:'u1',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1})};
  const loadDashboard=async(user,filters)=>{seen.push({user,filters});if(filters.account==='x'){const e=new Error('Das gewählte Konto ist nicht verfügbar.');e.status=422;throw e}return{balance:1,money:()=>'x'}};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false,loadDashboard}));
  const ok=await request(app).get('/api/v1/dashboard?period=year&evil=1').set('Authorization','Bearer t').expect(200);
  assert.equal(ok.body.balance,1);
  assert.equal(ok.body.money,undefined);
  assert.deepEqual(seen[0],{user:{id:'u1',currency:'EUR'},filters:{period:'year'}});
  const bad=await request(app).get('/api/v1/dashboard?account=x').set('Authorization','Bearer t').expect(422);
  assert.match(bad.body.error,/Konto/);
});

test('Buchungen: ohne Token 401, Liste und Detail nur mit eigener Benutzer-ID abgefragt',async()=>{
  const none={query:async()=>({rows:[],rowCount:0})};
  const bare=express().use('/api/v1',createApiRouter({db:none,verifyPassword:async()=>false}));
  await request(bare).get('/api/v1/transactions').expect(401);
  await request(bare).get('/api/v1/transactions/3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b').expect(401);

  const calls=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    calls.push({sql,params});
    return/count\(\*\)/.test(sql)?{rows:[{n:30}],rowCount:1}:{rows:[],rowCount:0};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  const auth=['Authorization','Bearer t'];
  const list=await request(app).get("/api/v1/transactions?type=income&q=50%25'&page=9&status=nonsense&account=kein-uuid").set(...auth).expect(200);
  assert.deepEqual([list.body.total,list.body.pages,list.body.page],[30,2,2]);
  assert.equal(calls[0].params[0],'u1');
  assert.deepEqual(calls[0].params.slice(1),['income','%50\\%\'%']);
  assert.ok(!calls[0].sql.includes("50%"));
  await request(app).get('/api/v1/transactions/kaputt').set(...auth).expect(404);
  await request(app).get('/api/v1/transactions/3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b').set(...auth).expect(404);
  assert.deepEqual(calls.at(-1).params,['3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b','u1']);
});

test('Konten und Kategorien: ohne Token 401, Abfrage nur mit eigener Benutzer-ID',async()=>{
  const none={query:async()=>({rows:[],rowCount:0})};
  const bare=express().use('/api/v1',createApiRouter({db:none,verifyPassword:async()=>false}));
  await request(bare).get('/api/v1/accounts').expect(401);
  await request(bare).get('/api/v1/categories').expect(401);

  const seen=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    seen.push(params);return{rows:[{id:'c',name:'Miete',kind:'expense',color:'javascript:x',icon:null,archived:false,uses:2}],rowCount:1};
  }};
  const loadAccountBalances=async(client,userId)=>{seen.push(['konten',userId]);return[{id:'a',name:'Giro',type:'bank',description:null,currency:'EUR',archived:false,opening_balance:'10.00',balance:'5.50',user_id:'u1'}]};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false,loadAccountBalances}));
  const accounts=await request(app).get('/api/v1/accounts').set('Authorization','Bearer t').expect(200);
  assert.equal(accounts.body[0].balance,5.5);
  assert.equal(accounts.body[0].user_id,undefined);
  const categories=await request(app).get('/api/v1/categories').set('Authorization','Bearer t').expect(200);
  assert.equal(categories.body[0].color,'#64748b');
  assert.deepEqual(seen.filter(p=>p.includes('u1')).length,2);
});

test('Wiederkehrend, Rechnungen, Belege, Steuer: 401 ohne Token, alle Abfragen mit Benutzer-ID',async()=>{
  const none={query:async()=>({rows:[],rowCount:0})};
  const bare=express().use('/api/v1',createApiRouter({db:none,verifyPassword:async()=>false}));
  const seen=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    seen.push(params);return{rows:[],rowCount:0};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  for(const path of ['recurring','invoices','receipts','tax']){
    await request(bare).get(`/api/v1/${path}`).expect(401);
    await request(app).get(`/api/v1/${path}`).set('Authorization','Bearer t').expect(200);
  }
  assert.equal(seen.length,5);
  assert.ok(seen.every(p=>p[0]==='u1'));
});

test('Protokoll, Benutzer, Updates, Konto, Stammdaten: Token- und Rollenprüfung',async()=>{
  const none={query:async()=>({rows:[],rowCount:0})};
  const bare=express().use('/api/v1',createApiRouter({db:none,verifyPassword:async()=>false}));
  for(const path of ['audit','users','updates','account','master/customers','imports'])await request(bare).get(`/api/v1/${path}`).expect(401);

  const make=role=>{
    const seen=[];
    const db={query:async(sql,params)=>{
      if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role,currency:'EUR'}],rowCount:1};
      seen.push({sql,params});return{rows:[{id:'x',user_id:'u1',name:'N',created_at:'t'}],rowCount:1};
    }};
    const updateChecker={getStatus:()=>({status:'current',checkedAt:new Date().toISOString()}),checkForUpdates:async()=>({status:'current'})};
    return{seen,app:express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false,updateChecker}))};
  };
  const user=make('USER'),admin=make('ADMIN'),h=['Authorization','Bearer t'];
  await request(user.app).get('/api/v1/users').set(...h).expect(403);
  await request(user.app).get('/api/v1/updates').set(...h).expect(403);
  assert.equal(user.seen.length,0,'Benutzer ohne Adminrolle löst keine Abfrage aus');
  await request(admin.app).get('/api/v1/users').set(...h).expect(200);
  await request(admin.app).get('/api/v1/updates').set(...h).expect(200);

  await request(user.app).get('/api/v1/audit').set(...h).expect(200);
  assert.deepEqual(user.seen[0].params,['u1',false]);
  await request(admin.app).get('/api/v1/audit').set(...h).expect(200);
  assert.deepEqual(admin.seen.at(-1).params,['u1',true]);

  const master=await request(user.app).get('/api/v1/master/customers').set(...h).expect(200);
  assert.equal(master.body[0].user_id,undefined);
  await request(user.app).get('/api/v1/master/users').set(...h).expect(404);
  await request(user.app).get('/api/v1/master/customers;drop').set(...h).expect(404);
});

test('Schreib-Endpunkte: 401 ohne Token, 422 bei ungültiger Eingabe, 404 bei fremdem Datensatz',async()=>{
  const ID='3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b';
  const none={query:async()=>({rows:[],rowCount:0})};
  const bare=express().use('/api/v1',createApiRouter({db:none,verifyPassword:async()=>false}));
  const calls=[['put',`transactions/${ID}`],['post','accounts'],['post',`accounts/${ID}/archive`],['post','categories'],['put',`categories/${ID}`],['post',`categories/${ID}/toggle`],['post','recurring'],['put',`recurring/${ID}`],['post',`recurring/${ID}/toggle`],['post',`recurring/${ID}/book`],['delete',`recurring/${ID}`],['put','dashboard/layout'],['post','users'],['post',`users/${ID}/toggle`],['post','account/password'],['delete',`receipts/${ID}`]];
  for(const [m,p] of calls)await request(bare)[m](`/api/v1/${p}`).send({}).expect(401);
  for(const p of ['search?q=a','export/csv'])await request(bare).get(`/api/v1/${p}`).expect(401);

  const seen=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    seen.push({sql,params});return{rows:[],rowCount:0}; // nichts gefunden / nichts geändert
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  const h=['Authorization','Bearer t'];
  const tx={type:'expense',date:'2026-12-02',description:'Test',net:'10,00',tax:'1,90'};
  await request(app).put(`/api/v1/transactions/${ID}`).set(...h).send({...tx,type:'x'}).expect(422);
  await request(app).put(`/api/v1/transactions/${ID}`).set(...h).send({...tx,net:'-1'}).expect(422);
  await request(app).put(`/api/v1/transactions/${ID}`).set(...h).send({...tx,accountId:'kein'}).expect(422);
  await request(app).put('/api/v1/transactions/kaputt').set(...h).send(tx).expect(404);
  await request(app).put(`/api/v1/transactions/${ID}`).set(...h).send({...tx,confirmDuplicate:true}).expect(404);
  const update=seen.at(-1);
  assert.equal(update.params[5],11.9);          // Brutto = Netto + Steuer
  assert.equal(update.params[12],'u1');         // nur eigene Buchungen
  await request(app).post('/api/v1/accounts').set(...h).send({name:'',type:'bank'}).expect(422);
  await request(app).post('/api/v1/accounts').set(...h).send({name:'A',type:'bitcoin'}).expect(422);
  await request(app).post('/api/v1/categories').set(...h).send({name:'A',kind:'expense',color:'rot',icon:'tag'}).expect(422);
  await request(app).post('/api/v1/recurring').set(...h).send({description:'Miete',amount:'0',nextDate:'2026-12-15'}).expect(422);
  await request(app).post('/api/v1/recurring').set(...h).send({description:'Miete',amount:'5',nextDate:'2026-12-15',accountId:ID}).expect(422);
  for(const [m,p] of [['post',`accounts/${ID}/archive`],['put',`categories/${ID}`],['post',`categories/${ID}/toggle`],['put',`recurring/${ID}`],['post',`recurring/${ID}/toggle`],['delete',`recurring/${ID}`]]){
    const body=p.startsWith('categories/')&&m==='put'?{name:'A',kind:'both',color:'#112233',icon:'tag'}:{description:'M',amount:'5',nextDate:'2026-12-15'};
    await request(app)[m](`/api/v1/${p}`).set(...h).send(body).expect(404);
  }
});

test('Rechnungen und Stammdaten schreiben: 401, 422, 404 und feste Tabellenliste',async()=>{
  const ID='3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b';
  const none={query:async()=>({rows:[],rowCount:0})};
  const bare=express().use('/api/v1',createApiRouter({db:none,verifyPassword:async()=>false}));
  await request(bare).post('/api/v1/invoices').send({}).expect(401);
  await request(bare).post('/api/v1/master/customers').send({}).expect(401);
  await request(bare).delete(`/api/v1/master/customers/${ID}`).expect(401);

  const seen=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    seen.push({sql,params});return/INSERT/.test(sql)?{rows:[{id:'n1'}],rowCount:1}:{rows:[],rowCount:0};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  const h=['Authorization','Bearer t'];
  const inv={invoiceNumber:'R-9',invoiceDate:'2026-12-01',net:'100',tax:'19'};
  await request(app).post('/api/v1/invoices').set(...h).send({...inv,invoiceNumber:' '}).expect(422);
  await request(app).post('/api/v1/invoices').set(...h).send({...inv,invoiceDate:'2026-13-01'}).expect(422);
  await request(app).post('/api/v1/invoices').set(...h).send({...inv,customerId:ID}).expect(422); // Kunde gehört nicht dem Benutzer
  await request(app).post('/api/v1/invoices').set(...h).send(inv).expect(201);
  assert.equal(seen.find(c=>/INSERT INTO invoices/.test(c.sql)).params[8],119);
  await request(app).post('/api/v1/master/users').set(...h).send({name:'x'}).expect(404);
  await request(app).post('/api/v1/master/customers').set(...h).send({name:' '}).expect(422);
  await request(app).post('/api/v1/master/projects').set(...h).send({name:'P',description:'d'}).expect(201);
  await request(app).delete(`/api/v1/master/customers/${ID}`).set(...h).expect(404);
  assert.deepEqual(seen.filter(c=>/DELETE FROM customers/.test(c.sql)).at(-1).params,[ID,'u1']);
});

test('Profil ändern: 401, 422 bei ungültigen Angaben, Update nur für die eigene ID',async()=>{
  const bare=express().use('/api/v1',createApiRouter({db:{query:async()=>({rows:[],rowCount:0})},verifyPassword:async()=>false}));
  await request(bare).put('/api/v1/account').send({}).expect(401);
  const seen=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    seen.push({sql,params});return{rows:[],rowCount:1};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  const h=['Authorization','Bearer t'],ok={name:'Ada',email:'ada@example.invalid',theme:'dark',currency:'EUR'};
  for(const patch of [{name:' '},{email:'kaputt'},{theme:'bunt'},{currency:'eur'},{role:'ADMIN',name:''}])
    await request(app).put('/api/v1/account').set(...h).send({...ok,...patch}).expect(422);
  await request(app).put('/api/v1/account').set(...h).send({...ok,role:'ADMIN'}).expect(204);
  const update=seen.find(c=>/UPDATE users/.test(c.sql));
  assert.equal(update.params[4],'u1');
  assert.ok(!/role/.test(update.sql),'Rolle ist über die App nicht änderbar');
});

test('Buchungsliste: Duplikat-Filter und Zeitraum bleiben parametrisiert',async()=>{
  const calls=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    calls.push({sql,params});return/count\(\*\)/.test(sql)?{rows:[{n:0}],rowCount:1}:{rows:[],rowCount:0};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  await request(app).get("/api/v1/transactions?duplicates=1&start=2026-01-01&end=2026-12-31&category=none&scope=business").set('Authorization','Bearer t').expect(200);
  assert.match(calls[0].sql,/EXISTS\(SELECT 1 FROM transactions d/);
  assert.deepEqual(calls[0].params,['u1','business','2026-01-01','2026-12-31']);
  assert.ok(!calls[0].sql.includes('2026-01-01'));
});

test('Belege: Upload prüft Inhalt und Besitz, Download nur eigene Belege',async()=>{
  const fs=require('fs'),os=require('os'),path=require('path');
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'belege-'));
  const ID='3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b';
  const bare=express().use('/api/v1',createApiRouter({db:{query:async()=>({rows:[],rowCount:0})},verifyPassword:async()=>false,uploadDir:dir}));
  await request(bare).post('/api/v1/receipts').attach('file',Buffer.from('%PDF-1.4'),'a.pdf').expect(401);
  await request(bare).get(`/api/v1/receipts/${ID}/file`).expect(401);

  let ownsTransaction=true,stored=null;
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    if(/FROM transactions WHERE id/.test(sql))return{rows:[],rowCount:ownsTransaction?1:0};
    if(/INSERT INTO receipts/.test(sql)){stored=params;return{rows:[{id:'r1'}],rowCount:1}}
    if(/FROM receipts WHERE id/.test(sql))return params[1]==='u1'&&stored?{rows:[{stored_name:stored[3],mime_type:stored[4],original_name:stored[2]}],rowCount:1}:{rows:[],rowCount:0};
    return{rows:[],rowCount:1};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false,uploadDir:dir}));
  const h=['Authorization','Bearer t'];
  await request(app).post('/api/v1/receipts').set(...h).expect(422);
  await request(app).post('/api/v1/receipts').set(...h).attach('file',Buffer.from('<?php echo 1;'),{filename:'x.pdf',contentType:'application/pdf'}).expect(422);
  assert.deepEqual(fs.readdirSync(dir),[]);
  ownsTransaction=false;
  await request(app).post('/api/v1/receipts').set(...h).field('transactionId',ID).attach('file',Buffer.from('%PDF-1.4 test'),'a.pdf').expect(422);
  await request(app).post('/api/v1/receipts').set(...h).field('transactionId','kaputt').attach('file',Buffer.from('%PDF-1.4 test'),'a.pdf').expect(422);
  assert.deepEqual(fs.readdirSync(dir),[]);
  ownsTransaction=true;
  await request(app).post('/api/v1/receipts').set(...h).field('transactionId',ID).attach('file',Buffer.from('%PDF-1.4 test'),'../../etc/passwd.pdf').expect(201);
  assert.equal(fs.readdirSync(dir).length,1);
  assert.match(stored[3],/^[0-9a-f-]{36}\.pdf$/);
  assert.equal(stored[2],'passwd.pdf');          // kein Pfad im Anzeigenamen
  const file=await request(app).get(`/api/v1/receipts/${ID}/file`).set(...h).expect(200);
  assert.equal(file.headers['content-type'].split(';')[0],'application/pdf');
  assert.equal(file.headers['x-content-type-options'],'nosniff');
  const other=express().use('/api/v1',createApiRouter({db:{query:async(sql)=>/UPDATE api_tokens/.test(sql)?{rows:[{id:'k',user_id:'u2',role:'USER',currency:'EUR'}],rowCount:1}:{rows:[],rowCount:0}},verifyPassword:async()=>false,uploadDir:dir}));
  await request(other).get(`/api/v1/receipts/${ID}/file`).set(...h).expect(404);
  fs.rmSync(dir,{recursive:true,force:true});
});

test('CSV-Import: 401, Pflichtspalten, ungültige Zeilen, Duplikate',async()=>{
  const bare=express().use('/api/v1',createApiRouter({db:{query:async()=>({rows:[],rowCount:0})},verifyPassword:async()=>false}));
  await request(bare).post('/api/v1/import-csv').set('Content-Type','text/csv').send('a').expect(401);
  const inserted=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    if(/SELECT 1 FROM transactions/.test(sql))return{rows:[],rowCount:params[3]==='Doppelt'?1:0};
    if(/INSERT INTO transactions/.test(sql))inserted.push(params);
    return{rows:[],rowCount:1};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  const post=body=>request(app).post('/api/v1/import-csv').set('Authorization','Bearer t').set('Content-Type','text/csv').send(body);
  await post('date;type\n2026-01-01;income').expect(422);
  const res=await post('date;type;description;gross_amount\n2026-01-02;income;Gehalt;1.000,50\n2026-01-03;expense;Doppelt;5\n2026-13-01;expense;Kaputt;5\n2026-01-04;expense;Minus;-5\n2026-01-05;transfer;Falsch;5').expect(200);
  assert.deepEqual([res.body.imported,res.body.duplicates,res.body.errorCount],[1,1,3]);
  assert.deepEqual(inserted[0],['u1','income','2026-01-02','Gehalt',1000.5,'private']);
});

test('Monatsbudget: 401, 422, Transaktion mit Benutzer-ID',async()=>{
  const bare=express().use('/api/v1',createApiRouter({db:{query:async()=>({rows:[],rowCount:0})},verifyPassword:async()=>false}));
  await request(bare).put('/api/v1/dashboard/budget').send({amount:'5'}).expect(401);
  const log=[];
  const client={query:async(sql,params)=>{log.push({sql,params});return{rows:[],rowCount:0}},release(){log.push('release')}};
  const db={query:async(sql)=>/UPDATE api_tokens/.test(sql)?{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1}:{rows:[],rowCount:1},connect:async()=>client};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  const put=amount=>request(app).put('/api/v1/dashboard/budget').set('Authorization','Bearer t').send({amount});
  await put('0').expect(422);
  await put('abc').expect(422);
  await put('1.500,00').expect(204);
  assert.equal(log[0].sql,'BEGIN');
  assert.ok(log.some(c=>c.sql?.startsWith('INSERT INTO budgets')&&c.params[0]==='u1'&&c.params[1]===1500));
  assert.ok(log.some(c=>c.sql==='COMMIT')&&log.includes('release'));
});

test('Steuer-Einstellungen und Beleg-Zuordnung: 401, 422, 404 bei fremden Daten',async()=>{
  const ID='3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b';
  const bare=express().use('/api/v1',createApiRouter({db:{query:async()=>({rows:[],rowCount:0})},verifyPassword:async()=>false}));
  await request(bare).put('/api/v1/tax/settings').send({}).expect(401);
  await request(bare).put(`/api/v1/receipts/${ID}/transaction`).send({}).expect(401);
  const seen=[];
  const db={query:async(sql,params)=>{
    if(/UPDATE api_tokens/.test(sql))return{rows:[{id:'k',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1};
    seen.push({sql,params});return{rows:[],rowCount:/UPDATE receipts/.test(sql)?0:1};
  }};
  const app=express().use('/api/v1',createApiRouter({db,verifyPassword:async()=>false}));
  const h=['Authorization','Bearer t'];
  for(const body of [{reservePercent:'101',defaultTaxRate:'19'},{reservePercent:'20',defaultTaxRate:'-1'},{reservePercent:'x',defaultTaxRate:'19'}])
    await request(app).put('/api/v1/tax/settings').set(...h).send(body).expect(422);
  await request(app).put('/api/v1/tax/settings').set(...h).send({reservePercent:'20,5',defaultTaxRate:'19'}).expect(204);
  assert.deepEqual(seen.find(c=>/INSERT INTO tax_settings/.test(c.sql)).params,['u1',20.5,19]);
  await request(app).put(`/api/v1/receipts/${ID}/transaction`).set(...h).send({transactionId:'kaputt'}).expect(422);
  await request(app).put(`/api/v1/receipts/${ID}/transaction`).set(...h).send({transactionId:ID}).expect(404);
  assert.deepEqual(seen.at(-1).params,[ID,ID,'u1']);
});

test('Dashboard-Layout: ungültig wird abgelehnt, gültig wird für den Benutzer gespeichert',async()=>{
  const calls=[];
  const db={query:async(sql,params)=>{calls.push({sql,params});return{rows:[{id:'u1',user_id:'u1',role:'USER',currency:'EUR'}],rowCount:1}}};
  const app=express().use(express.json()).use('/api/v1',createApiRouter({db,verifyPassword:async()=>false,loadDashboard:async()=>({})}));
  await request(app).put('/api/v1/dashboard/layout').set('Authorization','Bearer t').send({layout:[{id:'nope'}]}).expect(422);
  const ok=await request(app).put('/api/v1/dashboard/layout').set('Authorization','Bearer t').send({layout:[{id:'recent',x:0,y:0,visible:false}]}).expect(200);
  assert.equal(ok.body.layout.find(w=>w.id==='recent').visible,false);
  assert.ok(ok.body.layout.length>1);
  assert.ok(calls.some(c=>/dashboard_layouts/.test(c.sql)&&c.params[0]==='u1'));
});

test('Benutzerverwaltung: nur Administratoren, eigenes Konto nicht deaktivierbar, Eingaben geprüft',async()=>{
  const make=role=>{
    const db={query:async()=>({rows:[{id:'3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b',user_id:'3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b',role,currency:'EUR'}],rowCount:1})};
    return express().use(express.json()).use('/api/v1',createApiRouter({db,verifyPassword:async()=>false,loadDashboard:async()=>({})}));
  };
  const user=make('USER'),admin=make('ADMIN');
  await request(user).post('/api/v1/users').set('Authorization','Bearer t').send({}).expect(403);
  await request(user).post('/api/v1/users/3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b/toggle').set('Authorization','Bearer t').expect(403);
  await request(admin).post('/api/v1/users').set('Authorization','Bearer t').send({name:'A',username:'a b',email:'a@example.invalid',password:'x'.repeat(12)}).expect(422);
  await request(admin).post('/api/v1/users').set('Authorization','Bearer t').send({name:'A',username:'ab',email:'kaputt',password:'x'.repeat(12)}).expect(422);
  await request(admin).post('/api/v1/users').set('Authorization','Bearer t').send({name:'A',username:'ab',email:'a@example.invalid',password:'kurz'}).expect(422);
  await request(admin).post('/api/v1/users/3f2b8c1e-5a4d-4e7f-9b21-0c8d6e5f4a3b/toggle').set('Authorization','Bearer t').expect(409);
  await request(admin).post('/api/v1/users/3F2B8C1E-5A4D-4E7F-9B21-0C8D6E5F4A3B/toggle').set('Authorization','Bearer t').expect(409);
  await request(admin).post('/api/v1/users').set('Authorization','Bearer t').send({role:'ADMIN'}).expect(403);
});
