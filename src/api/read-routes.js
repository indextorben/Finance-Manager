// Lesende Endpunkte der iPhone-App. Jede Abfrage ist wie die entsprechende Web-Seite
// auf den angemeldeten Benutzer (req.userId) beschränkt und parametrisiert.
const {PERIODS,validDate}=require('../services/dashboard-finance');
const fs=require('fs'),path=require('path');
const {isUuid}=require('./validate');

const PAGE_SIZE=25;
const TX_COLUMNS=`t.id,t.type,to_char(t.tx_date,'YYYY-MM-DD') AS date,to_char(t.payment_date,'YYYY-MM-DD') AS payment_date,t.description,t.merchant,t.reference,t.notes,t.invoice_number,t.payment_method,t.net_amount::float8 AS net,t.tax_amount::float8 AS tax,t.gross_amount::float8 AS gross,t.status,t.scope,t.tax_relevant,t.account_id,a.name AS account,a.currency,t.category_id,c.name AS category`;
const TX_FROM='FROM transactions t LEFT JOIN accounts a ON a.id=t.account_id AND a.user_id=t.user_id LEFT JOIN categories c ON c.id=t.category_id AND c.user_id=t.user_id';

module.exports=function readRoutes(router,{db,wrap,fail,loadDashboard,loadAccountBalances,updateChecker,uploadDir=path.join(process.cwd(),'uploads')}){
  const admin=(req,res,next)=>req.role==='ADMIN'?next():fail(res,403,'Keine Berechtigung.');
  const MASTER={customers:'customers',suppliers:'suppliers',projects:'projects'};
  // Gleiche Zahlenlogik wie die Web-Seite „Finanzübersicht“ (loadDashboard); Funktionen
  // und Links des Web-Modells fallen beim Serialisieren weg.
  router.get('/dashboard',wrap(async(req,res)=>{
    const filters={};
    for(const key of ['period','start','end','account','currency'])if(typeof req.query[key]==='string')filters[key]=req.query[key];
    try{
      const dashboard=await loadDashboard({id:req.userId,currency:req.currency},filters);
      res.set('Cache-Control','no-store').json({...dashboard,periods:PERIODS});
    }catch(error){
      if(error.status===422)return fail(res,422,error.message);
      throw error;
    }
  }));

  // Buchungsliste wie /income, /expenses und /transactions der Web-App (gleiche Filter, 25 pro Seite).
  router.get('/transactions',wrap(async(req,res)=>{
    const q=req.query,params=[req.userId],where=['t.user_id=$1','NOT t.archived'];
    const add=(sql,value)=>{params.push(value);where.push(sql.replaceAll('?',`$${params.length}`))};
    if(['income','expense'].includes(q.type))add('t.type=?',q.type);
    if(['private','business'].includes(q.scope))add('t.scope=?',q.scope);
    if(['paid','open','overdue','draft','cancelled'].includes(q.status))add('t.status=?',q.status);
    if(isUuid(q.account))add('t.account_id=?',q.account);
    if(q.category==='none')where.push('t.category_id IS NULL');else if(isUuid(q.category))add('t.category_id=?',q.category);
    const day="(CASE WHEN t.status='paid' THEN COALESCE(t.payment_date,t.tx_date) ELSE t.tx_date END)";
    if(validDate(q.start))add(`${day}>=?::date`,q.start);
    if(validDate(q.end))add(`${day}<=?::date`,q.end);
    if(typeof q.q==='string'&&q.q.trim()){
      const like='%'+q.q.trim().slice(0,100).replace(/[\\%_]/g,m=>'\\'+m)+'%';
      params.push(like);const n=params.length;
      where.push(`(t.description ILIKE $${n} OR COALESCE(t.merchant,'') ILIKE $${n} OR COALESCE(t.reference,'') ILIKE $${n})`);
    }
    if(q.duplicates==='1')where.push("EXISTS(SELECT 1 FROM transactions d WHERE d.user_id=t.user_id AND NOT d.archived AND d.id<>t.id AND d.type=t.type AND d.tx_date=t.tx_date AND d.gross_amount=t.gross_amount AND lower(btrim(d.description))=lower(btrim(t.description)))");
    const filter=where.join(' AND ');
    const total=(await db.query(`SELECT count(*)::int AS n FROM transactions t WHERE ${filter}`,params)).rows[0].n;
    const pages=Math.max(1,Math.ceil(total/PAGE_SIZE));
    const page=Math.min(pages,Math.max(1,parseInt(q.page,10)||1));
    const dir=q.sort==='asc'?'ASC':'DESC';
    const rows=(await db.query(`SELECT ${TX_COLUMNS} ${TX_FROM} WHERE ${filter} ORDER BY t.tx_date ${dir},t.created_at ${dir},t.id LIMIT ${PAGE_SIZE} OFFSET ${(page-1)*PAGE_SIZE}`,params)).rows;
    res.set('Cache-Control','no-store').json({rows,total,page,pages});
  }));

  router.get('/transactions/:id',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const {rows:[row]}=await db.query(`SELECT ${TX_COLUMNS} ${TX_FROM} WHERE t.id=$1 AND t.user_id=$2 AND NOT t.archived`,[req.params.id,req.userId]);
    if(!row)return fail(res,404,'Nicht gefunden.');
    res.set('Cache-Control','no-store').json(row);
  }));

  // Konten mit Salden wie /accounts der Web-App (gleiche Salden-Abfrage).
  router.get('/accounts',wrap(async(req,res)=>{
    const rows=await loadAccountBalances(db,req.userId);
    res.set('Cache-Control','no-store').json(rows.map(a=>({id:a.id,name:a.name,type:a.type,description:a.description,currency:a.currency,archived:a.archived,openingBalance:Number(a.opening_balance),balance:Number(a.balance)})));
  }));

  // Kategorien wie /categories der Web-App, mit Anzahl aktiver Buchungen.
  router.get('/categories',wrap(async(req,res)=>{
    const {rows}=await db.query(`SELECT c.id,c.name,c.kind,c.color,c.icon,c.archived,(SELECT count(*)::int FROM transactions t WHERE t.category_id=c.id AND t.user_id=c.user_id AND NOT t.archived) AS uses FROM categories c WHERE c.user_id=$1 ORDER BY c.archived,c.name`,[req.userId]);
    res.set('Cache-Control','no-store').json(rows.map(r=>({...r,color:/^#[0-9a-f]{6}$/i.test(r.color||'')?r.color:'#64748b'})));
  }));

  // Wiederkehrende Buchungen wie /recurring.
  router.get('/recurring',wrap(async(req,res)=>{
    const {rows}=await db.query(`SELECT r.id,r.type,r.description,r.amount::float8 AS amount,r.frequency,to_char(r.next_date,'YYYY-MM-DD') AS next_date,r.active,r.account_id,r.category_id,r.price_template,COALESCE(a.currency,$2) AS currency,a.name AS account,c.name AS category FROM recurring_transactions r LEFT JOIN accounts a ON a.id=r.account_id AND a.user_id=r.user_id LEFT JOIN categories c ON c.id=r.category_id AND c.user_id=r.user_id WHERE r.user_id=$1 ORDER BY r.active DESC,r.next_date,r.created_at DESC`,[req.userId,req.currency]);
    res.set('Cache-Control','no-store').json(rows);
  }));

  // Rechnungen wie /invoices.
  router.get('/invoices',wrap(async(req,res)=>{
    const {rows}=await db.query(`SELECT i.id,i.invoice_number,to_char(i.invoice_date,'YYYY-MM-DD') AS invoice_date,to_char(i.due_date,'YYYY-MM-DD') AS due_date,i.status,i.net_amount::float8 AS net,i.tax_amount::float8 AS tax,i.gross_amount::float8 AS gross,to_char(i.payment_date,'YYYY-MM-DD') AS payment_date,i.notes,cu.name AS customer FROM invoices i LEFT JOIN customers cu ON cu.id=i.customer_id AND cu.user_id=i.user_id WHERE i.user_id=$1 ORDER BY i.invoice_date DESC,i.created_at DESC`,[req.userId]);
    res.set('Cache-Control','no-store').json(rows.map(r=>({...r,currency:req.currency})));
  }));

  // Belege wie /receipts (nur Angaben, die Dateien selbst liefert die Schnittstelle nicht).
  router.get('/receipts',wrap(async(req,res)=>{
    const {rows}=await db.query(`SELECT r.id,r.original_name,r.mime_type,r.size_bytes::float8 AS size_bytes,to_char(r.created_at,'YYYY-MM-DD') AS created,t.description AS transaction_description FROM receipts r LEFT JOIN transactions t ON t.id=r.transaction_id AND t.user_id=r.user_id WHERE r.user_id=$1 ORDER BY r.created_at DESC`,[req.userId]);
    res.set('Cache-Control','no-store').json(rows);
  }));

  // Steuerübersicht wie /tax (Ansicht vw_tax_overview plus Einstellungen).
  router.get('/tax',wrap(async(req,res)=>{
    const [months,settings]=await Promise.all([
      db.query(`SELECT to_char(period_month,'YYYY-MM') AS month,output_tax::float8 AS output_tax,input_tax::float8 AS input_tax FROM vw_tax_overview WHERE user_id=$1 ORDER BY period_month DESC`,[req.userId]),
      db.query('SELECT reserve_percent::float8 AS reserve_percent,default_tax_rate::float8 AS default_tax_rate FROM tax_settings WHERE user_id=$1',[req.userId])
    ]);
    res.set('Cache-Control','no-store').json({months:months.rows,settings:settings.rows[0]??null,currency:req.currency});
  }));

  // Protokoll wie /audit: eigene Einträge, Administratoren sehen alle (die letzten 300).
  router.get('/audit',wrap(async(req,res)=>{
    const {rows}=await db.query(`SELECT a.id,to_char(a.created_at,'YYYY-MM-DD"T"HH24:MI:SS') AS created,u.name AS user_name,a.action,a.entity_type,a.ip FROM audit_logs a LEFT JOIN users u ON u.id=a.user_id WHERE a.user_id=$1 OR $2=true ORDER BY a.created_at DESC LIMIT 300`,[req.userId,req.role==='ADMIN']);
    res.set('Cache-Control','no-store').json(rows);
  }));

  // Nur für Administratoren, wie /users in der Web-App. Kein Passwort-Hash in der Antwort.
  router.get('/users',admin,wrap(async(req,res)=>{
    const {rows}=await db.query(`SELECT id,name,username,email,role,active,to_char(created_at,'YYYY-MM-DD') AS created FROM users ORDER BY created_at`);
    res.set('Cache-Control','no-store').json(rows);
  }));

  // Nur für Administratoren, wie /updates. Der Status wird hier im API-Dienst ermittelt (siehe PARITAET.md).
  router.get('/updates',admin,wrap(async(req,res)=>{
    const checker=updateChecker??require('../services/update-checker');
    let status=checker.getStatus();
    if(req.query.refresh==='1'||status.status==='idle'||!status.checkedAt||Date.now()-Date.parse(status.checkedAt)>6*3600_000)status=await checker.checkForUpdates();
    res.set('Cache-Control','no-store').json(status);
  }));

  // Globale Suche wie /search der Web-App (nur eigene Daten, höchstens 20 Treffer je Art).
  router.get('/search',wrap(async(req,res)=>{
    const raw=typeof req.query.q==='string'?req.query.q.trim().slice(0,100):'';
    if(!raw)return res.set('Cache-Control','no-store').json([]);
    const q='%'+raw.replace(/[\\%_]/g,m=>'\\'+m)+'%',id=req.userId;
    const [tx,inv,cus,sup,pro]=await Promise.all([
      db.query("SELECT id,'Transaktion' AS type,description AS label FROM transactions WHERE user_id=$1 AND NOT archived AND description ILIKE $2 LIMIT 20",[id,q]),
      db.query("SELECT id,'Rechnung' AS type,invoice_number AS label FROM invoices WHERE user_id=$1 AND invoice_number ILIKE $2 LIMIT 20",[id,q]),
      db.query("SELECT id,'Kunde' AS type,name AS label FROM customers WHERE user_id=$1 AND (name ILIKE $2 OR company ILIKE $2) LIMIT 20",[id,q]),
      db.query("SELECT id,'Lieferant' AS type,name AS label FROM suppliers WHERE user_id=$1 AND (name ILIKE $2 OR company ILIKE $2) LIMIT 20",[id,q]),
      db.query("SELECT id,'Projekt' AS type,name AS label FROM projects WHERE user_id=$1 AND name ILIKE $2 LIMIT 20",[id,q])]);
    res.set('Cache-Control','no-store').json([...tx.rows,...inv.rows,...cus.rows,...sup.rows,...pro.rows]);
  }));

  // Export der eigenen Buchungen wie /export/:format der Web-App (CSV, XLSX, PDF).
  router.get('/export/:format',wrap(async(req,res)=>{
    const fmt=req.params.format;
    if(!['csv','xlsx','pdf'].includes(fmt))return fail(res,404,'Exportformat unbekannt.');
    const {rows}=await db.query("SELECT to_char(tx_date,'YYYY-MM-DD') AS tx_date,type,description,merchant,net_amount::text,tax_amount::text,gross_amount::text,scope,tax_relevant,status FROM transactions WHERE user_id=$1 AND NOT archived ORDER BY transactions.tx_date",[req.userId]);
    res.set('Cache-Control','no-store');
    if(fmt==='csv'){
      const esc=v=>{let t=String(v??'');if(/^[=+\-@\t\r]/.test(t))t="'"+t;return '"'+t.replaceAll('"','""')+'"'};
      res.attachment('finanzen.csv').type('text/csv');
      return res.send(['Datum;Typ;Beschreibung;Händler;Netto;Steuer;Brutto;Bereich;Steuerrelevant;Status',...rows.map(r=>Object.values(r).map(esc).join(';'))].join('\n'));
    }
    if(fmt==='xlsx'){
      const ExcelJS=require('exceljs'),wb=new ExcelJS.Workbook(),ws=wb.addWorksheet('Finanzen');
      ws.columns=Object.keys(rows[0]||{tx_date:'',type:'',description:'',gross_amount:''}).map(k=>({header:k,key:k,width:20}));
      ws.addRows(rows.map(r=>Object.fromEntries(Object.entries(r).map(([k,v])=>[k,typeof v==='string'&&/^[=+\-@]/.test(v)?"'"+v:v]))));
      res.attachment('finanzen.xlsx');
      await wb.xlsx.write(res);
      return res.end();
    }
    const PDFDocument=require('pdfkit'),doc=new PDFDocument({margin:40});
    res.attachment('finanzen.pdf');
    doc.pipe(res);
    doc.fontSize(18).text('Finance Manager – Export');
    doc.moveDown();
    for(const r of rows)doc.fontSize(9).text(`${r.tx_date} | ${r.type} | ${r.description} | ${r.gross_amount} EUR`);
    doc.end();
  }));

  // Eigenes Profil wie /account (ohne Passwort-Daten).
  router.get('/account',wrap(async(req,res)=>{
    const {rows:[row]}=await db.query('SELECT id,username,email,name,role,theme,currency FROM users WHERE id=$1',[req.userId]);
    row?res.set('Cache-Control','no-store').json(row):fail(res,404,'Nicht gefunden.');
  }));

  // Stammdaten wie /customers, /suppliers und /projects; der Tabellenname kommt nur aus einer festen Liste.
  router.get('/master/:kind',wrap(async(req,res)=>{
    const table=Object.hasOwn(MASTER,req.params.kind)?MASTER[req.params.kind]:null;
    if(!table)return fail(res,404,'Nicht gefunden.');
    const {rows}=await db.query(`SELECT * FROM ${table} WHERE user_id=$1 ORDER BY created_at DESC`,[req.userId]);
    res.set('Cache-Control','no-store').json(rows.map(({user_id,created_at,updated_at,...rest})=>rest));
  }));

  // Importe des Benutzers (die Web-Seite zeigt nur das Upload-Formular).
  router.get('/imports',wrap(async(req,res)=>{
    const {rows}=await db.query(`SELECT id,filename,status,to_char(created_at,'YYYY-MM-DD') AS created FROM imports WHERE user_id=$1 ORDER BY created_at DESC LIMIT 100`,[req.userId]);
    res.set('Cache-Control','no-store').json(rows);
  }));

  // Beleg-Datei wie GET /receipts/:id/file; nur eigene Belege, Dateiname muss UUID + bekannte Endung sein.
  router.get('/receipts/:id/file',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const {rows:[r]}=await db.query('SELECT stored_name,mime_type,original_name FROM receipts WHERE id=$1 AND user_id=$2',[req.params.id,req.userId]);
    if(!r||!/^[0-9a-f-]{36}\.(pdf|jpg|png)$/i.test(r.stored_name||''))return fail(res,404,'Nicht gefunden.');
    const file=path.join(uploadDir,r.stored_name);
    if(!fs.existsSync(file))return fail(res,404,'Die Datei ist nicht mehr vorhanden.');
    res.type(r.mime_type).set({'Content-Disposition':`inline; filename*=UTF-8''${encodeURIComponent(r.original_name)}`,'Cache-Control':'private, no-store','X-Content-Type-Options':'nosniff'});
    res.sendFile(file);
  }));
};
