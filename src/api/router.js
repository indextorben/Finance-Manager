// JSON-Schnittstelle für die iPhone-App. Läuft getrennt von der Web-App und kennt
// keine Cookies: jede Anfrage trägt ein Bearer-Token.
const crypto=require('crypto');
const express=require('express');
const rateLimit=require('express-rate-limit');
const {parseTransaction,isUuid}=require('./validate');
const {mergeSuggestions,preferredSpelling}=require('../services/description-suggestions');

const TOKEN_DAYS=180;
const hashToken=token=>crypto.createHash('sha256').update(token).digest('hex');
const wrap=handler=>(req,res,next)=>handler(req,res).catch(next);
const fail=(res,status,message)=>res.status(status).json({error:message});

module.exports=function createApiRouter({db,verifyPassword,loadDashboard,loadAccountBalances,updateChecker,uploadDir}){
  const router=express.Router();
  router.use(express.json({limit:'20kb'}));
  router.use(rateLimit({windowMs:60_000,limit:240,standardHeaders:true,legacyHeaders:false}));
  const loginLimit=rateLimit({windowMs:15*60_000,limit:10,skipSuccessfulRequests:true,standardHeaders:true,legacyHeaders:false,message:{error:'Zu viele Anmeldeversuche. Bitte später erneut versuchen.'}});

  const audit=(req,userId,action,type,id,changes=null)=>db.query('INSERT INTO audit_logs(user_id,action,entity_type,entity_id,changes,ip) VALUES($1,$2,$3,$4,$5,$6)',[userId,action,type,id,changes,req.ip]).catch(e=>console.error('audit',e.message));

  router.get('/health',(req,res)=>res.json({ok:true}));

  router.post('/login',loginLimit,wrap(async(req,res)=>{
    const login=String(req.body?.login??'').trim(),password=String(req.body?.password??'');
    if(!login||!password||password.length>256)return fail(res,400,'Benutzername und Passwort angeben.');
    const {rows:[user]}=await db.query('SELECT id,name,password_hash,active,to_jsonb(users)->>\'must_change_password\' AS must_change FROM users WHERE lower(username)=lower($1) OR lower(email)=lower($1) LIMIT 1',[login]);
    const valid=await verifyPassword(user?.password_hash,password);
    if(!user||!user.active||!valid)return fail(res,401,'Anmeldung fehlgeschlagen.');
    if(user.must_change==='true')return fail(res,403,'Bitte zuerst in der Web-App das Passwort ändern.');
    const token=crypto.randomBytes(32).toString('base64url');
    const device=String(req.body?.device??'iPhone').slice(0,120);
    await db.query(`INSERT INTO api_tokens(user_id,token_hash,device_name,expires_at,password_stamp) VALUES($1,$2,$3,now()+make_interval(days=>$4),$5)`,[user.id,hashToken(token),device,TOKEN_DAYS,hashToken(user.password_hash)]);
    await audit(req,user.id,'api_login','api_token',null,{device});
    res.json({token,name:user.name});
  }));

  router.use(wrap(async function bearer(req,res){
    const [scheme,token]=String(req.headers.authorization??'').split(' ');
    if(scheme!=='Bearer'||!token)return fail(res,401,'Nicht angemeldet.');
    // Gleitende Laufzeit: Wer die App nutzt, muss sich nicht neu anmelden.
    const {rows:[row]}=await db.query(`UPDATE api_tokens t SET last_used_at=now(),expires_at=now()+make_interval(days=>$2) FROM users u WHERE t.token_hash=$1 AND t.revoked_at IS NULL AND t.expires_at>now() AND u.id=t.user_id AND u.active AND t.password_stamp=encode(sha256(convert_to(u.password_hash,'UTF8')),'hex') RETURNING t.id,t.user_id,u.role,u.currency`,[hashToken(token),TOKEN_DAYS]);
    if(!row)return fail(res,401,'Anmeldung abgelaufen. Bitte neu anmelden.');
    req.userId=row.user_id;req.tokenId=row.id;req.role=row.role;req.currency=row.currency;
    req.next();
  }));

  router.post('/logout',wrap(async(req,res)=>{
    await db.query('UPDATE api_tokens SET revoked_at=now() WHERE id=$1',[req.tokenId]);
    res.status(204).end();
  }));

  // Alles, was die App zum Erfassen braucht, in einem Abruf (auch für den Offline-Betrieb).
  router.get('/bootstrap',wrap(async(req,res)=>{
    const uid=[req.userId];
    const [accounts,categories,used,recent,month]=await Promise.all([
      db.query('SELECT id,name FROM accounts WHERE user_id=$1 AND NOT archived ORDER BY name',uid),
      db.query('SELECT id,name,kind FROM categories WHERE user_id=$1 AND NOT archived ORDER BY name',uid),
      db.query('SELECT type,description,category_id,count(*)::int AS uses,max(created_at) AS last_used,(array_agg(gross_amount ORDER BY created_at DESC))[1] AS gross FROM transactions WHERE user_id=$1 AND NOT archived GROUP BY type,description,category_id',uid),
      db.query(`SELECT t.id,t.type,to_char(t.tx_date,'YYYY-MM-DD') AS date,t.description,t.gross_amount::text AS amount,c.name AS category FROM transactions t LEFT JOIN categories c ON c.id=t.category_id WHERE t.user_id=$1 AND NOT t.archived ORDER BY t.tx_date DESC,t.created_at DESC LIMIT 30`,uid),
      db.query(`SELECT COALESCE(SUM(gross_amount) FILTER(WHERE type='income'),0)::text AS income,COALESCE(SUM(gross_amount) FILTER(WHERE type='expense'),0)::text AS expense FROM transactions WHERE user_id=$1 AND NOT archived AND tx_date>=date_trunc('month',CURRENT_DATE) AND tx_date<date_trunc('month',CURRENT_DATE)+interval '1 month'`,uid)
    ]);
    const suggestions=type=>mergeSuggestions(used.rows.filter(r=>r.type===type),60).map(s=>({description:s.description,categoryId:s.category_id,amount:s.gross==null?null:String(s.gross)}));
    res.json({accounts:accounts.rows,categories:categories.rows,suggestions:{income:suggestions('income'),expense:suggestions('expense')},recent:recent.rows,month:month.rows[0]});
  }));

  router.post('/transactions',wrap(async(req,res)=>{
    const {value:tx,error}=parseTransaction(req.body);
    if(error)return fail(res,422,error);
    // Konto und Kategorie müssen dem angemeldeten Benutzer gehören.
    if(tx.accountId&&!(await db.query('SELECT 1 FROM accounts WHERE id=$1 AND user_id=$2',[tx.accountId,req.userId])).rowCount)return fail(res,422,'Unbekanntes Konto.');
    if(tx.categoryId&&!(await db.query(`SELECT 1 FROM categories WHERE id=$1 AND user_id=$2 AND kind IN($3,'both')`,[tx.categoryId,req.userId,tx.type])).rowCount)return fail(res,422,'Unbekannte Kategorie.');
    const {rows}=await db.query('SELECT description,count(*)::int AS uses FROM transactions WHERE user_id=$1 AND type=$2 GROUP BY description',[req.userId,tx.type]);
    const description=preferredSpelling(rows,tx.description);
    const inserted=await db.query(`INSERT INTO transactions(id,user_id,type,tx_date,description,net_amount,tax_amount,gross_amount,account_id,category_id,status,payment_date) VALUES($1,$2,$3,$4,$5,$6,0,$6,$7,$8,'paid',$4) ON CONFLICT(id) DO NOTHING`,[tx.id,req.userId,tx.type,tx.date,description,tx.amount,tx.accountId,tx.categoryId]);
    if(inserted.rowCount){
      await audit(req,req.userId,'create','transaction',tx.id,{source:'ios'});
      return res.status(201).json({id:tx.id});
    }
    // Die ID gibt es schon: entweder ein wiederholtes Senden (gut) oder eine fremde Buchung.
    const own=await db.query('SELECT 1 FROM transactions WHERE id=$1 AND user_id=$2',[tx.id,req.userId]);
    return own.rowCount?res.status(200).json({id:tx.id}):fail(res,409,'Diese Buchungs-ID ist bereits vergeben.');
  }));

  // „Löschen“ heißt hier archivieren: nichts geht unwiederbringlich verloren.
  router.delete('/transactions/:id',wrap(async(req,res)=>{
    if(!isUuid(req.params.id))return fail(res,404,'Nicht gefunden.');
    const result=await db.query('UPDATE transactions SET archived=true,updated_at=now() WHERE id=$1 AND user_id=$2 AND NOT archived',[req.params.id,req.userId]);
    if(!result.rowCount)return fail(res,404,'Nicht gefunden.');
    await audit(req,req.userId,'archive','transaction',req.params.id,{source:'ios'});
    res.status(204).end();
  }));

  require('./write-routes')(router,{db,wrap,fail,audit,uploadDir});
  require('./read-routes')(router,{db,wrap,fail,loadDashboard,loadAccountBalances,updateChecker,uploadDir});

  router.use((req,res)=>fail(res,404,'Nicht gefunden.'));
  router.use((err,req,res,next)=>{
    if(err.status>=400&&err.status<500)return fail(res,err.status,'Ungültige Anfrage.');
    console.error('api',err.message);
    fail(res,500,'Serverfehler.');
  });
  return router;
};
module.exports.hashToken=hashToken;
