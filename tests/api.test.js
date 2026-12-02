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
