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
