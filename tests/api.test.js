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
