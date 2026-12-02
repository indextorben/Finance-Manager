require('dotenv').config();
const fs=require('fs'),path=require('path');
const express=require('express');
const helmet=require('helmet');
const argon2=require('argon2');
const db=require('../config/db');
const createApiRouter=require('./router');

// Vergleichswert für unbekannte Benutzer, damit die Antwortzeit nichts verrät.
const dummyHash=argon2.hash('kein-benutzer');
const verifyPassword=async(hash,password)=>{
  try{return await argon2.verify(hash??await dummyHash,password)&&Boolean(hash)}catch{return false}
};

const app=express();
app.disable('x-powered-by');
app.use(helmet());
app.use('/api/v1',createApiRouter({db,verifyPassword,...(({loadDashboard,loadAccountBalances})=>({loadDashboard,loadAccountBalances}))(require('../services/dashboard-data'))}));

// Wartet, bis die Web-App die Grundtabellen angelegt hat, und ergänzt die Token-Tabelle.
async function prepare(attempt=1){
  try{
    await db.query(fs.readFileSync(path.join(__dirname,'../../database/migrations/004_api_tokens.sql'),'utf8'));
  }catch(e){
    if(attempt>=30)throw e;
    console.log(`Datenbank noch nicht bereit (${e.message}), neuer Versuch …`);
    await new Promise(resolve=>setTimeout(resolve,2000));
    return prepare(attempt+1);
  }
}

const port=Number(process.env.API_PORT)||3001;
prepare().then(()=>app.listen(port,()=>console.log(`API bereit auf Port ${port}`))).catch(e=>{console.error(e.message);process.exit(1)});
