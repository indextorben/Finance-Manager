// Prüfseite für Vorschläge aus dem E-Mail-Import. Gebucht wird erst nach Bestätigung.
const fs=require('fs'),path=require('path');
const express=require('express');
const {auth}=require('../middleware/auth');
const {parseAmount,parseOptionalAmount}=require('../utils/amount');
const {isUuid}=require('../api/validate');
const {validDate}=require('../services/dashboard-finance');
const importer=require('../services/mail/importer');

module.exports=function mailInbox({db=require('../config/db'),audit=require('../utils/audit'),importMail=importer.importMail,config=importer.config,uploadDir=path.join(process.cwd(),'uploads')}={}){
  const router=express.Router();
  const done=(req,res,type,text)=>{req.session.mailNotice={type,text};res.redirect('/mail')};
  // Das Postfach gehört genau einem Benutzer; nur er darf den Abruf auslösen.
  const ownsMailbox=async userId=>{
    const c=config();
    return Boolean(c)&&(await db.query('SELECT 1 FROM users WHERE id=$1 AND username=$2',[userId,c.appUser])).rowCount>0;
  };

  router.get('/mail',auth,async(req,res)=>{
    const id=req.session.user.id;
    const [rows,categories,accounts,canImport]=await Promise.all([
      db.query("SELECT s.*,to_char(s.mail_date,'YYYY-MM-DD') date_input FROM mail_suggestions s WHERE user_id=$1 AND status='pending' ORDER BY mail_date DESC,created_at DESC LIMIT 100",[id]),
      db.query("SELECT id,name FROM categories WHERE user_id=$1 AND NOT archived AND kind IN('expense','both') ORDER BY name",[id]),
      db.query('SELECT id,name FROM accounts WHERE user_id=$1 AND NOT archived ORDER BY name',[id]),
      ownsMailbox(id)]);
    const notice=req.session.mailNotice;delete req.session.mailNotice;
    res.set('Cache-Control','no-store');
    res.render('mail-inbox',{rows:rows.rows,categories:categories.rows,accounts:accounts.rows,canImport,notice,pageTitle:'Posteingang'});
  });

  router.post('/mail/import',auth,async(req,res)=>{
    if(!(await ownsMailbox(req.session.user.id)))return done(req,res,'danger','Für dein Konto ist kein Postfach eingerichtet.');
    try{
      const r=await importMail({db,uploadDir});
      await audit(req,'mail.import','mail_suggestion',null,r);
      done(req,res,r.failed?'warning':'success',`${r.checked} Mails geprüft, ${r.created} neue Vorschläge${r.failed?`, ${r.failed} nicht lesbar`:''}.`);
    }catch(error){
      console.error('mail-import',error.code||error.message);
      done(req,res,'danger','Der Abruf ist fehlgeschlagen. Prüfe die Postfach-Einstellungen und das Server-Protokoll.');
    }
  });

  router.post('/mail/:id/book',auth,async(req,res)=>{
    if(!isUuid(req.params.id))return done(req,res,'danger','Vorschlag nicht gefunden.');
    const userId=req.session.user.id,b=req.body??{};
    const gross=parseAmount(b.gross,{allowNegative:false}),tax=parseOptionalAmount(b.tax,0,{allowNegative:false});
    const description=String(b.description??'').trim(),supplier=String(b.supplier??'').trim().slice(0,160);
    if(!description||description.length>500)return done(req,res,'danger','Bitte eine Bezeichnung angeben.');
    if(!validDate(b.date))return done(req,res,'danger','Bitte ein gültiges Datum angeben.');
    if(!(gross>0&&gross<1e12)||!(tax>=0&&tax<=gross))return done(req,res,'danger','Bitte einen Bruttobetrag angeben; die Steuer darf nicht höher sein.');
    const categoryId=b.category_id||null,accountId=b.account_id||null;
    if([categoryId,accountId].some(v=>v!==null&&!isUuid(v)))return done(req,res,'danger','Ungültige Auswahl.');
    const status=b.status==='open'?'open':'paid';
    const client=await db.connect();let txId,problem;
    try{
      await client.query('BEGIN');
      const s=(await client.query("SELECT * FROM mail_suggestions WHERE id=$1 AND user_id=$2 AND status='pending' FOR UPDATE",[req.params.id,userId])).rows[0];
      const owns=async(table,id)=>id===null||(await client.query(`SELECT 1 FROM ${table} WHERE id=$1 AND user_id=$2`,[id,userId])).rowCount>0;
      if(!s)problem='Vorschlag nicht gefunden.';
      else if(!(await owns('categories',categoryId))||!(await owns('accounts',accountId)))problem='Ungültige Auswahl.';
      else if(b.confirm_duplicate!=='1'&&(await client.query("SELECT 1 FROM transactions WHERE user_id=$1 AND NOT archived AND type='expense' AND tx_date=$2 AND gross_amount=$3 LIMIT 1",[userId,b.date,gross])).rowCount)
        problem=`Am ${b.date.split('-').reverse().join('.')} gibt es schon eine Ausgabe über diesen Betrag. Zum Buchen „Trotzdem buchen“ ankreuzen.`;
      if(problem)await client.query('ROLLBACK');
      else{
        let supplierId=null;
        if(supplier){
          supplierId=(await client.query('SELECT id FROM suppliers WHERE user_id=$1 AND lower(name)=lower($2) LIMIT 1',[userId,supplier])).rows[0]?.id
            ??(await client.query('INSERT INTO suppliers(user_id,name) VALUES($1,$2) RETURNING id',[userId,supplier])).rows[0].id;
        }
        const net=Math.round((gross-tax)*100)/100;
        txId=(await client.query("INSERT INTO transactions(user_id,type,tx_date,description,merchant,net_amount,tax_amount,gross_amount,account_id,category_id,supplier_id,scope,status,payment_date,invoice_number) VALUES($1,'expense',$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14) RETURNING id",
          [userId,b.date,description,supplier||null,net,tax,gross,accountId,categoryId,supplierId,b.scope==='business'?'business':'private',status,status==='paid'?b.date:null,s.invoice_number])).rows[0].id;
        if(s.receipt_id)await client.query('UPDATE receipts SET transaction_id=$1 WHERE id=$2 AND user_id=$3',[txId,s.receipt_id,userId]);
        await client.query("UPDATE mail_suggestions SET status='booked',transaction_id=$1 WHERE id=$2",[txId,s.id]);
        await client.query('COMMIT');
      }
    }catch(error){await client.query('ROLLBACK').catch(()=>{});throw error}
    finally{client.release()}
    if(problem)return done(req,res,'warning',problem);
    await audit(req,'mail.book','transaction',txId,{gross,source:'mail'});
    done(req,res,'success','Ausgabe gebucht.');
  });

  router.post('/mail/:id/dismiss',auth,async(req,res)=>{
    if(!isUuid(req.params.id))return done(req,res,'danger','Vorschlag nicht gefunden.');
    const userId=req.session.user.id;
    const s=(await db.query("UPDATE mail_suggestions SET status='dismissed',sender='',subject='(verworfen)',supplier_name='' WHERE id=$1 AND user_id=$2 AND status='pending' RETURNING receipt_id",[req.params.id,userId])).rows[0];
    if(!s)return done(req,res,'danger','Vorschlag nicht gefunden.');
    // Anhang nur entfernen, wenn er an keiner Buchung hängt.
    if(s.receipt_id){
      const gone=(await db.query('DELETE FROM receipts WHERE id=$1 AND user_id=$2 AND transaction_id IS NULL RETURNING stored_name',[s.receipt_id,userId])).rows[0];
      if(gone)await fs.promises.unlink(path.join(uploadDir,path.basename(gone.stored_name))).catch(()=>{});
    }
    await audit(req,'mail.dismiss','mail_suggestion',req.params.id,null);
    done(req,res,'success','Vorschlag verworfen.');
  });
  return router;
};
