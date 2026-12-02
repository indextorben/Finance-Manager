// Rein erfundene Demodaten für die automatische Bildschirmprüfung (CI und lokal).
// Aufruf: DATABASE_URL=… DEMO_PASSWORD=… node ios/ci/seed-demo.js
// Das Passwort wird nie eingecheckt, sondern pro Lauf erzeugt.
const {Pool}=require('pg');
const argon2=require('argon2');
const pool=new Pool({connectionString:process.env.DATABASE_URL});
const password=process.env.DEMO_PASSWORD;
if(!password||password.length<12){console.error('DEMO_PASSWORD (mind. 12 Zeichen) fehlt.');process.exit(1)}

(async()=>{
  const hash=await argon2.hash(password,{type:argon2.argon2id});
  const q=(sql,p)=>pool.query(sql,p);
  const {rows:[user]}=await q(`INSERT INTO users(username,email,name,password_hash,role) VALUES('demo','demo@example.invalid','Dana Demo',$1,'ADMIN')
    ON CONFLICT(username) DO UPDATE SET password_hash=EXCLUDED.password_hash RETURNING id`,[hash]);
  const uid=user.id;
  for(const t of ['recurring_transactions','invoices','transactions','budgets','customers','suppliers','projects'])await q(`DELETE FROM ${t} WHERE user_id=$1`,[uid]);
  await q('DELETE FROM accounts WHERE user_id=$1',[uid]);
  await q('DELETE FROM categories WHERE user_id=$1',[uid]);
  const account=async(name,type,opening)=>(await q('INSERT INTO accounts(user_id,name,type,opening_balance,description) VALUES($1,$2,$3,$4,$5) RETURNING id',[uid,name,type,opening,name==='Girokonto'?'Hauptkonto für den Alltag':null])).rows[0].id;
  const giro=await account('Girokonto','bank',2500), spar=await account('Rücklagen','savings',8000), bar=await account('Haushaltskasse','cash',120);
  const category=async(name,kind,color,icon)=>(await q('INSERT INTO categories(user_id,name,kind,color,icon) VALUES($1,$2,$3,$4,$5) RETURNING id',[uid,name,kind,color,icon])).rows[0].id;
  const c={
    gehalt:await category('Gehalt','income','#16a34a','cash-stack'),
    miete:await category('Miete','expense','#2563eb','house-door'),
    essen:await category('Lebensmittel','expense','#ea580c','basket2'),
    auto:await category('Auto','expense','#7c3aed','car-front'),
    freizeit:await category('Freizeit','expense','#db2777','film'),
    energie:await category('Energie','expense','#ca8a04','lightning-charge'),
    projekt:await category('Beratung','income','#0891b2','graph-up-arrow')
  };
  const tx=async(daysAgo,type,desc,amount,acc,cat,extra={})=>q(`INSERT INTO transactions(user_id,type,tx_date,payment_date,description,net_amount,tax_amount,gross_amount,account_id,category_id,status,scope,tax_relevant)
    VALUES($1,$2,CURRENT_DATE-$3::int,CURRENT_DATE-$3::int,$4,$5,$6,$7,$8,$9,$10,$11,$12)`,[uid,type,daysAgo,desc,extra.net??amount,extra.tax??0,amount,acc,cat,extra.status??'paid',extra.scope??'private',!!extra.taxRelevant]);
  for(const m of [0,1,2,3]){
    const d=m*30;
    await tx(d+1,'income','Gehalt',2850,giro,c.gehalt);
    await tx(d+2,'expense','Miete',920,giro,c.miete);
    await tx(d+4,'expense','Supermarkt',63.4+m*3,bar,c.essen);
    await tx(d+9,'expense','Supermarkt',48.75,bar,c.essen);
    await tx(d+12,'expense','Tankstelle',71.2,giro,c.auto);
    await tx(d+15,'expense','Strom Abschlag',64,giro,c.energie);
    await tx(d+18,'expense','Kino und Essen',38.5,bar,c.freizeit);
  }
  await tx(6,'income','Beratung Projekt Nord',1190,giro,c.projekt,{net:1000,tax:190,scope:'business',taxRelevant:true});
  await tx(3,'expense','Büromaterial',59.5,giro,c.freizeit,{net:50,tax:9.5,scope:'business',taxRelevant:true});
  await tx(-5,'income','Beratung Projekt Süd',595,giro,c.projekt,{net:500,tax:95,status:'open',scope:'business',taxRelevant:true});
  const rec=(desc,type,amount,freq,days,acc,cat)=>q('INSERT INTO recurring_transactions(user_id,type,description,amount,frequency,next_date,account_id,category_id) VALUES($1,$2,$3,$4,$5,CURRENT_DATE+$6::int,$7,$8)',[uid,type,desc,amount,freq,days,acc,cat]);
  await rec('Miete','expense',920,'monthly',9,giro,c.miete);
  await rec('Gehalt','income',2850,'monthly',20,giro,c.gehalt);
  await rec('Streaming-Abo','expense',12.99,'monthly',5,giro,c.freizeit);
  const customer=(await q("INSERT INTO customers(user_id,name,company,email,phone) VALUES($1,'Erika Beispiel','Beispiel GmbH','kontakt@example.invalid','+49 000 000000') RETURNING id",[uid])).rows[0].id;
  await q("INSERT INTO customers(user_id,name,company) VALUES($1,'Max Muster','Muster AG')",[uid]);
  await q("INSERT INTO suppliers(user_id,name,company) VALUES($1,'Lieferant Eins','Eins KG')",[uid]);
  await q("INSERT INTO projects(user_id,name,description) VALUES($1,'Umbau Büro','Beispielprojekt')",[uid]);
  const inv=(no,days,due,status,net)=>q('INSERT INTO invoices(user_id,invoice_number,customer_id,invoice_date,due_date,status,net_amount,tax_amount,gross_amount) VALUES($1,$2,$3,CURRENT_DATE-$4::int,CURRENT_DATE+$5::int,$6,$7,$8,$9)',[uid,no,customer,days,due,status,net,net*0.19,net*1.19]);
  await inv('R-2026-001',40,-26,'paid',1000);
  await inv('R-2026-002',12,2,'open',500);
  await inv('R-2026-003',60,-30,'overdue',250);
  await q("INSERT INTO budgets(user_id,amount,period) VALUES($1,1800,'monthly')",[uid]);
  await q('INSERT INTO tax_settings(user_id,reserve_percent,default_tax_rate) VALUES($1,25,19) ON CONFLICT(user_id) DO UPDATE SET reserve_percent=25',[uid]);
  console.log('Demodaten angelegt.');
  await pool.end();
})().catch(e=>{console.error(e.message);process.exit(1)});
