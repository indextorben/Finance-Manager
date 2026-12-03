// Schreibende Endpunkte der iPhone-App. Regeln wie in der Web-App (src/app.js): gleiche
// Prüfungen, Besitzprüfung über user_id, Audit-Einträge, Beträge über utils/amount.
const fs=require('fs'),path=require('path'),crypto=require('crypto');
const express=require('express');
const multer=require('multer');
const {parseAmount,parseOptionalAmount}=require('../utils/amount');
const {isUuid}=require('./validate');
const {validDate,normalizeLayout}=require('../services/dashboard-finance');

const STATUSES=['paid','open','overdue','draft','cancelled'];
const FREQUENCIES=['weekly','monthly','quarterly','yearly'];
const ACCOUNT_TYPES=['bank','savings','credit_card','paypal','cash','clearing'];
const CATEGORY_ICONS=['tag','cart3','basket2','house-door','lightning-charge','car-front','bus-front','fuel-pump','heart-pulse','film','controller','phone','wifi','bag','cup-hot','airplane','book','shield-check','cash-stack','graph-up-arrow','gift','three-dots'];
// Dateityp anhand der ersten Bytes bestimmen; der vom Gerät gemeldete Typ wird nicht geglaubt.
const sniff=buffer=>{
  if(buffer.length>=5&&buffer.subarray(0,5).toString('latin1')==='%PDF-')return{mime:'application/pdf',ext:'.pdf'};
  if(buffer.length>=3&&buffer[0]===0xff&&buffer[1]===0xd8&&buffer[2]===0xff)return{mime:'image/jpeg',ext:'.jpg'};
  if(buffer.length>=8&&buffer.subarray(0,8).equals(Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a])))return{mime:'image/png',ext:'.png'};
  return null;
};
const optUuid=v=>v==null||v===''?null:v;

module.exports=function writeRoutes(router,{db,wrap,fail,audit,uploadDir=path.join(process.cwd(),'uploads')}){
  const maxBytes=(Number(process.env.UPLOAD_MAX_MB)||10)*1024*1024;
  const upload=multer({storage:multer.memoryStorage(),limits:{fileSize:maxBytes,files:1,fields:5}});
  const owns=async(table,id,userId)=>id==null||(await db.query(`SELECT 1 FROM ${table} WHERE id=$1 AND user_id=$2`,[id,userId])).rowCount>0;

  // --- Buchung ändern (wie POST /transactions/:id/update) ---
  router.put('/transactions/:id',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const b=req.body??{};
    const type=b.type==='income'?'income':b.type==='expense'?'expense':null;
    const description=String(b.description??'').trim();
    const net=parseAmount(b.net,{allowNegative:false}),tax=parseOptionalAmount(b.tax,0,{allowNegative:false});
    if(!type)return fail(res,422,'Art muss Einnahme oder Ausgabe sein.');
    if(!description||description.length>500)return fail(res,422,'Bitte eine Bezeichnung angeben.');
    if(!validDate(b.date))return fail(res,422,'Ungültiges Datum.');
    if(!(net>=0&&net<1e12)||!Number.isFinite(tax)||!(net+tax>0))return fail(res,422,'Bitte einen gültigen Betrag angeben.');
    const scope=['private','business'].includes(b.scope)?b.scope:'private';
    const status=STATUSES.includes(b.status)?b.status:'paid';
    const accountId=optUuid(b.accountId),categoryId=optUuid(b.categoryId);
    for(const v of [accountId,categoryId])if(v!==null&&!isUuid(v))return fail(res,422,'Ungültige Auswahl.');
    const gross=Math.round((net+tax)*100)/100;
    if(!b.confirmDuplicate){
      const dup=await db.query(`SELECT id,to_char(tx_date,'YYYY-MM-DD') AS date,description,gross_amount::float8 AS gross FROM transactions WHERE user_id=$1 AND NOT archived AND id<>$2 AND type=$3 AND tx_date=$4 AND lower(btrim(description))=lower(btrim($5)) AND gross_amount=$6 LIMIT 5`,[req.userId,req.params.id,type,b.date,description,gross]);
      if(dup.rowCount)return res.status(409).json({error:'Es gibt bereits eine gleiche Buchung.',duplicates:dup.rows});
    }
    const r=await db.query(`UPDATE transactions SET type=$1,tx_date=$2,description=$3,net_amount=$4,tax_amount=$5,gross_amount=$6,account_id=$7::uuid,category_id=$8::uuid,scope=$9,tax_relevant=$10,status=$11,updated_at=now() WHERE id=$12 AND user_id=$13 AND NOT archived AND ($7::uuid IS NULL OR EXISTS(SELECT 1 FROM accounts WHERE id=$7::uuid AND user_id=$13)) AND ($8::uuid IS NULL OR EXISTS(SELECT 1 FROM categories WHERE id=$8::uuid AND user_id=$13 AND kind IN($1,'both'))) RETURNING id`,[type,b.date,description,net,tax,gross,accountId,categoryId,scope,!!b.taxRelevant,status,req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'transaction.update','transaction',req.params.id,{type,gross,source:'ios'});
    res.json({id:req.params.id});
  }));

  // --- Konten ---
  router.post('/accounts',wrap(async(req,res)=>{
    const b=req.body??{},opening=parseOptionalAmount(b.openingBalance,0),name=String(b.name??'').trim();
    if(!name||name.length>120)return fail(res,422,'Bitte einen Kontonamen angeben.');
    if(!ACCOUNT_TYPES.includes(b.type))return fail(res,422,'Bitte einen Kontotyp auswählen.');
    if(!Number.isFinite(opening)||Math.abs(opening)>=1e12)return fail(res,422,'Ungültiger Anfangssaldo.');
    const currency=b.currency==null?'EUR':String(b.currency);
    if(!/^[A-Z]{3}$/.test(currency))return fail(res,422,'Ungültige Währung.');
    const r=await db.query('INSERT INTO accounts(user_id,name,type,description,opening_balance,currency) VALUES($1,$2,$3,$4,$5,$6) RETURNING id',[req.userId,name,b.type,b.description?String(b.description).slice(0,500):null,opening,currency]);
    await audit(req,req.userId,'accounts.create','accounts',r.rows[0].id,{opening_balance:opening,source:'ios'});
    res.status(201).json({id:r.rows[0].id});
  }));
  router.post('/accounts/:id/archive',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const r=await db.query('UPDATE accounts SET archived=true,updated_at=now() WHERE id=$1 AND user_id=$2 RETURNING id',[req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'accounts.archive','accounts',req.params.id,{source:'ios'});
    res.status(204).end();
  }));

  // --- Kategorien ---
  const readCategory=b=>{
    const name=String(b?.name??'').trim();
    const kind=['income','expense','both'].includes(b?.kind)?b.kind:null;
    const color=/^#[0-9a-f]{6}$/i.test(b?.color??'')?b.color.toLowerCase():null;
    const icon=CATEGORY_ICONS.includes(b?.icon)?b.icon:null;
    return name&&name.length<=120&&kind&&color&&icon?{name,kind,color,icon}:null;
  };
  router.post('/categories',wrap(async(req,res)=>{
    const c=readCategory(req.body);
    if(!c)return fail(res,422,'Bitte Name, Verwendung, Farbe und Symbol angeben.');
    const r=await db.query('INSERT INTO categories(user_id,name,kind,color,icon) VALUES($1,$2,$3,$4,$5) RETURNING id',[req.userId,c.name,c.kind,c.color,c.icon]);
    await audit(req,req.userId,'categories.create','category',r.rows[0].id,{...c,source:'ios'});
    res.status(201).json({id:r.rows[0].id});
  }));
  router.put('/categories/:id',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const c=readCategory(req.body);
    if(!c)return fail(res,422,'Bitte Name, Verwendung, Farbe und Symbol angeben.');
    const r=await db.query('UPDATE categories SET name=$1,kind=$2,color=$3,icon=$4,updated_at=now() WHERE id=$5 AND user_id=$6 RETURNING id',[c.name,c.kind,c.color,c.icon,req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'categories.update','category',req.params.id,{...c,source:'ios'});
    res.json({id:req.params.id});
  }));
  router.post('/categories/:id/toggle',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const r=await db.query('UPDATE categories SET archived=NOT archived,updated_at=now() WHERE id=$1 AND user_id=$2 RETURNING archived',[req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'categories.toggle','category',req.params.id,{archived:r.rows[0].archived,source:'ios'});
    res.json({archived:r.rows[0].archived});
  }));

  // --- Wiederkehrende Buchungen ---
  const readRecurring=b=>{
    const amount=parseAmount(b?.amount,{allowNegative:false}),description=String(b?.description??'').trim();
    if(!description||description.length>500)return {error:'Bitte eine Beschreibung angeben.'};
    if(!(amount>0&&amount<1e12))return {error:'Der Betrag muss größer als 0,00 sein.'};
    if(!validDate(b?.nextDate))return {error:'Bitte ein Datum auswählen.'};
    const accountId=optUuid(b.accountId),categoryId=optUuid(b.categoryId);
    for(const v of [accountId,categoryId])if(v!==null&&!isUuid(v))return {error:'Ungültige Auswahl.'};
    return {value:{type:b.type==='income'?'income':'expense',amount,description,frequency:FREQUENCIES.includes(b.frequency)?b.frequency:'monthly',nextDate:b.nextDate,accountId,categoryId,priceTemplate:!!b.priceTemplate}};
  };
  router.post('/recurring',wrap(async(req,res)=>{
    const {value:v,error}=readRecurring(req.body);
    if(error)return fail(res,422,error);
    if(!(await owns('accounts',v.accountId,req.userId)))return fail(res,422,'Unbekanntes Konto.');
    if(!(await owns('categories',v.categoryId,req.userId)))return fail(res,422,'Unbekannte Kategorie.');
    const r=await db.query('INSERT INTO recurring_transactions(user_id,type,description,amount,frequency,next_date,account_id,category_id,price_template) VALUES($1,$2,$3,$4,$5,$6,$7::uuid,$8::uuid,$9) RETURNING id',[req.userId,v.type,v.description,v.amount,v.frequency,v.nextDate,v.accountId,v.categoryId,v.priceTemplate]);
    await audit(req,req.userId,'recurring.create','recurring_transaction',r.rows[0].id,{type:v.type,amount:v.amount,frequency:v.frequency,source:'ios'});
    res.status(201).json({id:r.rows[0].id});
  }));
  router.put('/recurring/:id',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const {value:v,error}=readRecurring(req.body);
    if(error)return fail(res,422,error);
    const r=await db.query(`UPDATE recurring_transactions SET type=$1,description=$2,amount=$3,frequency=$4,next_date=$5,account_id=$6::uuid,category_id=$7::uuid,price_template=$8 WHERE id=$9 AND user_id=$10 AND ($6::uuid IS NULL OR EXISTS(SELECT 1 FROM accounts WHERE id=$6::uuid AND user_id=$10)) AND ($7::uuid IS NULL OR EXISTS(SELECT 1 FROM categories WHERE id=$7::uuid AND user_id=$10)) RETURNING id`,[v.type,v.description,v.amount,v.frequency,v.nextDate,v.accountId,v.categoryId,v.priceTemplate,req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'recurring.update','recurring_transaction',req.params.id,{type:v.type,amount:v.amount,frequency:v.frequency,source:'ios'});
    res.json({id:req.params.id});
  }));
  router.post('/recurring/:id/toggle',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const r=await db.query('UPDATE recurring_transactions SET active=NOT active WHERE id=$1 AND user_id=$2 RETURNING active',[req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'recurring.toggle','recurring_transaction',req.params.id,{active:r.rows[0].active,source:'ios'});
    res.json({active:r.rows[0].active});
  }));
  // Standardbuchung jetzt buchen (wie POST /recurring/:id/book): erzeugt die Buchung und rückt den Termin vor.
  router.post('/recurring/:id/book',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const client=await db.connect();let tx;
    try{
      await client.query('BEGIN');
      const t=(await client.query("SELECT *,to_char(next_date,'YYYY-MM-DD') next_date_input FROM recurring_transactions WHERE id=$1 AND user_id=$2 FOR UPDATE",[req.params.id,req.userId])).rows[0];
      if(!t){await client.query('ROLLBACK');return fail(res,404,'Nicht gefunden.')}
      if(!t.active){await client.query('ROLLBACK');return fail(res,409,'Pausierte Standardbuchungen können nicht gebucht werden.')}
      if(!req.body?.confirmDuplicate){
        const dup=await client.query(`SELECT id,to_char(tx_date,'YYYY-MM-DD') AS date,description,gross_amount::float8 AS gross FROM transactions WHERE user_id=$1 AND NOT archived AND type=$2 AND tx_date=$3 AND lower(btrim(description))=lower(btrim($4)) AND gross_amount=$5 LIMIT 5`,[req.userId,t.type,t.next_date_input,t.description,Number(t.amount)]);
        if(dup.rowCount){await client.query('ROLLBACK');return res.status(409).json({error:'Es gibt bereits eine gleiche Buchung.',duplicates:dup.rows})}
      }
      tx=(await client.query(`INSERT INTO transactions(user_id,type,tx_date,description,net_amount,tax_amount,gross_amount,account_id,category_id,scope,tax_relevant,status,payment_date) VALUES($1,$2,$3,$4,$5,0,$5,$6,$7,'private',false,'paid',$3) RETURNING id`,[req.userId,t.type,t.next_date,t.description,t.amount,t.account_id,t.category_id])).rows[0];
      await client.query(`UPDATE recurring_transactions SET next_date=CASE frequency WHEN 'weekly' THEN next_date+7 WHEN 'quarterly' THEN (next_date+interval '3 months')::date WHEN 'yearly' THEN (next_date+interval '1 year')::date ELSE (next_date+interval '1 month')::date END WHERE id=$1`,[t.id]);
      await client.query('COMMIT');
    }catch(error){await client.query('ROLLBACK').catch(()=>{});throw error}
    finally{client.release()}
    await audit(req,req.userId,'recurring.book','transaction',tx.id,{recurring_id:req.params.id,source:'ios'});
    res.status(201).json({id:tx.id});
  }));
  router.delete('/recurring/:id',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const r=await db.query('DELETE FROM recurring_transactions WHERE id=$1 AND user_id=$2 RETURNING id',[req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'recurring.delete','recurring_transaction',req.params.id,{source:'ios'});
    res.status(204).end();
  }));

  // --- Rechnungen (wie POST /invoices) ---
  router.post('/invoices',wrap(async(req,res)=>{
    const b=req.body??{},net=parseAmount(b.net,{allowNegative:false}),tax=parseOptionalAmount(b.tax,0,{allowNegative:false});
    const number=String(b.invoiceNumber??'').trim();
    if(!number||number.length>100)return fail(res,422,'Bitte eine Rechnungsnummer angeben.');
    if(!validDate(b.invoiceDate))return fail(res,422,'Bitte ein Rechnungsdatum angeben.');
    if(b.dueDate&&!validDate(b.dueDate))return fail(res,422,'Ungültiges Fälligkeitsdatum.');
    if(!(net>=0&&net<1e12)||!Number.isFinite(tax))return fail(res,422,'Bitte gültige Beträge angeben.');
    const status=['draft','open','paid','overdue','cancelled'].includes(b.status)?b.status:'draft';
    const customerId=optUuid(b.customerId);
    if(customerId!==null&&!isUuid(customerId))return fail(res,422,'Ungültige Auswahl.');
    if(!(await owns('customers',customerId,req.userId)))return fail(res,422,'Unbekannter Kunde.');
    const gross=Math.round((net+tax)*100)/100;
    const r=await db.query('INSERT INTO invoices(user_id,invoice_number,customer_id,invoice_date,due_date,status,net_amount,tax_amount,gross_amount,notes) VALUES($1,$2,$3::uuid,$4,$5,$6,$7,$8,$9,$10) RETURNING id',[req.userId,number,customerId,b.invoiceDate,b.dueDate||null,status,net,tax,gross,b.notes?String(b.notes).slice(0,2000):null]);
    await audit(req,req.userId,'invoice.create','invoice',r.rows[0].id,{source:'ios'});
    res.status(201).json({id:r.rows[0].id});
  }));

  // --- Stammdaten (wie POST /customers|/suppliers|/projects und deren archive) ---
  const MASTER={
    customers:{table:'customers',fields:['name','company','email','phone','address','tax_info','notes'],remove:'delete'},
    suppliers:{table:'suppliers',fields:['name','company','email','phone','address','tax_info','notes'],remove:'delete'},
    projects:{table:'projects',fields:['name','description'],remove:'archive'}
  };
  router.post('/master/:kind',wrap(async(req,res)=>{
    const def=Object.hasOwn(MASTER,req.params.kind)?MASTER[req.params.kind]:null;
    if(!def)return fail(res,404,'Nicht gefunden.');
    const b=req.body??{};
    const name=String(b.name??'').trim();
    if(!name||name.length>160)return fail(res,422,'Bitte einen Namen angeben.');
    const values=def.fields.map(f=>f==='name'?name:(b[f]==null||String(b[f]).trim()===''?null:String(b[f]).slice(0,2000)));
    const params=values.map((_,i)=>'$'+(i+2));
    const r=await db.query(`INSERT INTO ${def.table}(user_id,${def.fields.join(',')}) VALUES($1,${params.join(',')}) RETURNING id`,[req.userId,...values]);
    await audit(req,req.userId,req.params.kind+'.create',def.table,r.rows[0].id,{source:'ios'});
    res.status(201).json({id:r.rows[0].id});
  }));
  router.delete('/master/:kind/:id',wrap(async(req,res)=>{
    const def=Object.hasOwn(MASTER,req.params.kind)?MASTER[req.params.kind]:null;
    if(!def||!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const sql=def.remove==='archive'?`UPDATE ${def.table} SET archived=true WHERE id=$1 AND user_id=$2 RETURNING id`:`DELETE FROM ${def.table} WHERE id=$1 AND user_id=$2 RETURNING id`;
    const r=await db.query(sql,[req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,req.params.kind+'.archive',def.table,req.params.id,{source:'ios'});
    res.status(204).end();
  }));

  // --- Eigenes Profil (wie POST /account/profile; Passwortwechsel bewusst nicht in der App) ---
  router.put('/account',wrap(async(req,res)=>{
    const b=req.body??{},name=String(b.name??'').trim(),email=String(b.email??'').trim();
    if(!name||name.length>160)return fail(res,422,'Bitte einen Namen angeben.');
    if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||email.length>255)return fail(res,422,'Bitte eine gültige E-Mail-Adresse angeben.');
    if(!['system','light','dark'].includes(b.theme))return fail(res,422,'Ungültige Darstellung.');
    if(!/^[A-Z]{3}$/.test(b.currency??''))return fail(res,422,'Ungültige Währung.');
    try{
      await db.query('UPDATE users SET name=$1,email=$2,theme=$3,currency=$4,updated_at=now() WHERE id=$5',[name,email,b.theme,b.currency,req.userId]);
    }catch(error){
      if(error.code==='23505')return fail(res,409,'Diese E-Mail-Adresse wird bereits verwendet.');
      throw error;
    }
    await audit(req,req.userId,'account.profile','user',req.userId,{source:'ios'});
    res.status(204).end();
  }));

  // --- Beleg hochladen (wie POST /receipts, strenger: Inhaltsprüfung, Besitzprüfung der Buchung) ---
  router.post('/receipts',(req,res,next)=>upload.single('file')(req,res,err=>{
    if(!err)return next();
    if(err.code==='LIMIT_FILE_SIZE')return fail(res,413,'Die Datei ist zu groß.');
    return fail(res,422,'Ungültiger Upload.');
  }),wrap(async(req,res)=>{
    if(!req.file||!req.file.buffer.length)return fail(res,422,'Keine Datei ausgewählt.');
    const kind=sniff(req.file.buffer);
    if(!kind)return fail(res,422,'Nur PDF-, JPEG- und PNG-Dateien sind erlaubt.');
    const transactionId=optUuid(req.body?.transactionId);
    if(transactionId!==null&&!isUuid(transactionId))return fail(res,422,'Ungültige Auswahl.');
    if(transactionId!==null&&!(await db.query('SELECT 1 FROM transactions WHERE id=$1 AND user_id=$2 AND NOT archived',[transactionId,req.userId])).rowCount)return fail(res,422,'Unbekannte Buchung.');
    const stored=crypto.randomUUID()+kind.ext;
    // Anzeigename: nur der Dateiname, ohne Pfad und Steuerzeichen.
    const original=path.basename(String(req.file.originalname||'Beleg')).replace(/[\u0000-\u001f\u007f]/g,'').slice(0,200)||'Beleg';
    await fs.promises.mkdir(uploadDir,{recursive:true});
    const target=path.join(uploadDir,stored);
    await fs.promises.writeFile(target,req.file.buffer,{flag:'wx',mode:0o640});
    try{
      const r=await db.query('INSERT INTO receipts(user_id,transaction_id,original_name,stored_name,mime_type,size_bytes) VALUES($1,$2::uuid,$3,$4,$5,$6) RETURNING id',[req.userId,transactionId,original,stored,kind.mime,req.file.size]);
      await audit(req,req.userId,'receipt.upload','receipt',r.rows[0].id,{source:'ios'});
      res.status(201).json({id:r.rows[0].id});
    }catch(error){
      await fs.promises.unlink(target).catch(()=>{});
      throw error;
    }
  }));

  // --- CSV-Import (wie POST /import-csv: Spalten date,type,description,gross_amount, optional scope; Duplikate werden übersprungen) ---
  router.post('/import-csv',express.text({type:'text/csv',limit:'2mb'}),wrap(async(req,res)=>{
    if(typeof req.body!=='string'||!req.body.trim())return fail(res,422,'Keine Datei.');
    const lines=req.body.split(/\r?\n/).filter(Boolean);
    const headLine=lines.shift()??'',delimiter=headLine.includes(';')?';':',';   // Semikolon erlaubt Kommas als Dezimaltrenner
    const head=headLine.split(delimiter).map(x=>x.trim().toLowerCase());
    if(!['date','type','description','gross_amount'].every(x=>head.includes(x)))return fail(res,422,'Erforderliche Spalten: date,type,description,gross_amount');
    if(lines.length>5000)return fail(res,422,'Höchstens 5000 Zeilen pro Import.');
    let imported=0,duplicates=0;const errors=[];
    for(const [i,line] of lines.entries()){
      const values=line.split(delimiter),o=Object.fromEntries(head.map((h,j)=>[h,values[j]?.trim()]));
      const gross=parseAmount(o.gross_amount,{allowNegative:false});
      if(!validDate(o.date)||!['income','expense'].includes(o.type)||!o.description||o.description.length>500){errors.push({row:i+2,error:'Ungültige Zeile'});continue}
      if(!(gross>0&&gross<1e12)){errors.push({row:i+2,error:'Betrag nicht lesbar: '+(o.gross_amount||'leer')});continue}
      const dup=await db.query('SELECT 1 FROM transactions WHERE user_id=$1 AND tx_date=$2 AND gross_amount=$3 AND description=$4 AND NOT archived LIMIT 1',[req.userId,o.date,gross,o.description]);
      if(dup.rowCount){duplicates++;continue}
      await db.query('INSERT INTO transactions(user_id,type,tx_date,description,net_amount,tax_amount,gross_amount,scope) VALUES($1,$2,$3,$4,$5,0,$5,$6)',[req.userId,o.type,o.date,o.description,gross,o.scope==='business'?'business':'private']);
      imported++;
    }
    const report={imported,duplicates,errors:errors.slice(0,50),errorCount:errors.length};
    const name=String(req.get('x-filename')??'import.csv').replace(/[\u0000-\u001f\u007f]/g,'').slice(0,200)||'import.csv';
    await db.query('INSERT INTO imports(user_id,filename,status,report) VALUES($1,$2,$3,$4)',[req.userId,name,errors.length?'with_errors':'done',JSON.stringify(report)]);
    await audit(req,req.userId,'import.csv','import',null,{imported,duplicates,errors:errors.length,source:'ios'});
    res.json(report);
  }));

  // --- Monatsbudget (wie POST /dashboard/budget, gleiche Sperre gegen doppelte Budgets) ---
  router.put('/dashboard/budget',wrap(async(req,res)=>{
    const amount=parseAmount(req.body?.amount,{allowNegative:false});
    if(!Number.isFinite(amount)||amount<=0||amount>999999999999.99)return fail(res,422,'Bitte ein Monatsbudget größer als 0,00 eingeben.');
    const client=await db.connect();
    try{
      await client.query('BEGIN');
      await client.query('SELECT id FROM users WHERE id=$1 FOR UPDATE',[req.userId]);
      const existing=(await client.query("SELECT id FROM budgets WHERE user_id=$1 AND category_id IS NULL AND period='monthly' ORDER BY created_at DESC LIMIT 1",[req.userId])).rows[0];
      if(existing)await client.query('UPDATE budgets SET amount=$1,active=true WHERE id=$2',[amount,existing.id]);
      else await client.query("INSERT INTO budgets(user_id,amount,period) VALUES($1,$2,'monthly')",[req.userId,amount]);
      await client.query("UPDATE budgets SET active=false WHERE user_id=$1 AND category_id IS NULL AND period='monthly' AND id<>(SELECT id FROM budgets WHERE user_id=$1 AND category_id IS NULL AND period='monthly' ORDER BY created_at DESC LIMIT 1)",[req.userId]);
      await client.query('COMMIT');
    }catch(error){await client.query('ROLLBACK').catch(()=>{});throw error}
    finally{client.release()}
    await audit(req,req.userId,'dashboard.budget','budget',null,{amount,source:'ios'});
    res.status(204).end();
  }));

  // --- Steuer-Einstellungen (wie POST /tax/settings) ---
  router.put('/tax/settings',wrap(async(req,res)=>{
    const reserve=parseAmount(req.body?.reservePercent,{allowNegative:false}),rate=parseAmount(req.body?.defaultTaxRate,{allowNegative:false});
    if(!(reserve>=0&&reserve<=100))return fail(res,422,'Rücklage: bitte einen Wert zwischen 0 und 100 angeben.');
    if(!(rate>=0&&rate<=100))return fail(res,422,'Standard-Steuersatz: bitte einen Wert zwischen 0 und 100 angeben.');
    await db.query('INSERT INTO tax_settings(user_id,reserve_percent,default_tax_rate) VALUES($1,$2,$3) ON CONFLICT(user_id) DO UPDATE SET reserve_percent=EXCLUDED.reserve_percent,default_tax_rate=EXCLUDED.default_tax_rate,updated_at=now()',[req.userId,reserve,rate]);
    await audit(req,req.userId,'tax.settings','tax_settings',null,{source:'ios'});
    res.status(204).end();
  }));

  // --- Passwort ändern (wie POST /account/password der Web-App; das aktuelle Passwort ist Pflicht) ---
  const passwordLimit=require('express-rate-limit')({windowMs:15*60_000,limit:10,standardHeaders:true,legacyHeaders:false,message:{error:'Zu viele Versuche. Bitte später erneut versuchen.'}});
  router.post('/account/password',passwordLimit,wrap(async(req,res)=>{
    const b=req.body??{},current=String(b.currentPassword??''),next=String(b.newPassword??'');
    if(next.length<12||next.length>256)return fail(res,422,'Neues Passwort: mindestens 12 Zeichen.');
    const argon2=require('argon2');
    const row=(await db.query('SELECT password_hash FROM users WHERE id=$1',[req.userId])).rows[0];
    let ok=false;
    try{ok=Boolean(row)&&current.length>0&&current.length<=256&&await argon2.verify(row.password_hash,current)}catch{ok=false}
    if(!ok)return fail(res,422,'Aktuelles Passwort ist falsch.');
    await db.query('UPDATE users SET password_hash=$1,updated_at=now() WHERE id=$2',[await argon2.hash(next,{type:argon2.argon2id}),req.userId]);
    await audit(req,req.userId,'account.password','user',req.userId,{source:'ios'});
    res.status(204).end();
  }));

  // --- Benutzerverwaltung (nur Administratoren, wie POST /users und /users/:id/toggle der Web-App) ---
  const adminOnly=(req,res,next)=>req.role==='ADMIN'?next():fail(res,403,'Keine Berechtigung.');
  router.post('/users',adminOnly,wrap(async(req,res)=>{
    const b=req.body??{};
    // Administratoren entstehen nur in der Web-App: ein gestohlenes App-Token soll keine bleibenden Admin-Konten anlegen können.
    if(b.role!=null&&b.role!=='USER')return fail(res,403,'Administratoren kannst du nur in der Web-App anlegen.');
    const name=String(b.name??'').trim(),username=String(b.username??'').trim(),email=String(b.email??'').trim().toLowerCase(),password=String(b.password??'');
    if(!name||name.length>120||!username||username.length>60||/\s/.test(username))return fail(res,422,'Name und Benutzername angeben (Benutzername ohne Leerzeichen).');
    if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||email.length>255)return fail(res,422,'Bitte eine gültige E-Mail-Adresse angeben.');
    if(password.length<12||password.length>256)return fail(res,422,'Das Initialpasswort braucht mindestens 12 Zeichen.');
    const argon2=require('argon2');
    const hash=await argon2.hash(password,{type:argon2.argon2id});
    try{
      const r=await db.query("INSERT INTO users(name,username,email,password_hash,role) VALUES($1,$2,$3,$4,'USER') RETURNING id",[name,username,email,hash]);
      await audit(req,req.userId,'user.create','user',r.rows[0].id,{source:'ios'});
    }catch(error){
      if(error.code==='23505')return fail(res,409,'Benutzername oder E-Mail-Adresse wird bereits verwendet.');
      throw error;
    }
    res.status(201).json({ok:true});
  }));
  router.post('/users/:id/toggle',adminOnly,wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    // PostgreSQL vergleicht UUIDs ohne Groß-/Kleinschreibung, JavaScript nicht.
    const id=req.params.id.toLowerCase();
    if(id===req.userId)return fail(res,409,'Eigenes Administratorkonto kann hier nicht deaktiviert werden.');
    const r=await db.query('UPDATE users SET active=NOT active WHERE id=$1 RETURNING id',[id]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'user.toggle','user',id,{source:'ios'});
    res.status(204).end();
  }));

  // --- Dashboard-Layout speichern (wie POST /api/dashboard/layout der Web-App); leere Liste = Standard ---
  router.put('/dashboard/layout',wrap(async(req,res)=>{
    const layout=normalizeLayout(req.body?.layout);
    if(!layout)return fail(res,422,'Das Dashboard-Layout ist ungültig.');
    await db.query('INSERT INTO dashboard_layouts(user_id,layout) VALUES($1,$2) ON CONFLICT(user_id) DO UPDATE SET layout=EXCLUDED.layout,updated_at=now()',[req.userId,JSON.stringify(layout)]);
    res.json({ok:true,layout});
  }));

  // --- Beleg löschen (wie POST /receipts/:id/delete der Web-App; nur eigene, Datei wird mit entfernt) ---
  router.delete('/receipts/:id',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const r=(await db.query('DELETE FROM receipts WHERE id=$1 AND user_id=$2 RETURNING stored_name',[req.params.id,req.userId])).rows[0];
    if(!r)return fail(res,404,'Nicht gefunden.');
    if(/^[0-9a-f-]{36}\.(pdf|jpg|png)$/i.test(r.stored_name||''))await fs.promises.rm(path.join(uploadDir,r.stored_name),{force:true}).catch(()=>{});
    await audit(req,req.userId,'receipt.delete','receipt',req.params.id,{source:'ios'});
    res.status(204).end();
  }));

  // --- Beleg einer eigenen Buchung zuordnen (oder lösen mit transactionId: null) ---
  router.put('/receipts/:id/transaction',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const transactionId=optUuid(req.body?.transactionId);
    if(transactionId!==null&&!isUuid(transactionId))return fail(res,422,'Ungültige Auswahl.');
    const r=await db.query('UPDATE receipts SET transaction_id=$1::uuid WHERE id=$2 AND user_id=$3 AND ($1::uuid IS NULL OR EXISTS(SELECT 1 FROM transactions WHERE id=$1::uuid AND user_id=$3 AND NOT archived)) RETURNING id',[transactionId,req.params.id,req.userId]);
    if(!r.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'receipt.assign','receipt',req.params.id,{source:'ios'});
    res.status(204).end();
  }));
};
