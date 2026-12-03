// Verarbeitet eine Mail: Merkmale lesen, entscheiden, Anhang als Beleg und Vorschlag ablegen.
const fs=require('fs'),path=require('path'),crypto=require('crypto');
const {readMail}=require('./signals');
const rules=require('./decide');
const ollama=require('./ollama');

const sha=value=>crypto.createHash('sha256').update(value).digest('hex');

async function processMail(mail,{db,userId,uploadDir,knownSuppliers,maxBytes,decide=rules.decide,askModel=ollama.askModel,messageKey}){
  const info=readMail(mail,{knownSuppliers,maxBytes});
  let verdict=decide(info.signals);
  if(!['invoice','unsure','ignore'].includes(verdict))throw new Error('decide() muss invoice, unsure oder ignore liefern.');
  if(verdict==='unsure'){
    const answer=await askModel(info);
    if(answer!==null)verdict=answer?'model':'ignore'; // Modell-Treffer bleiben als solche erkennbar
  }
  let created=0;
  if(verdict!=='ignore'){
    for(const file of info.attachments.length?info.attachments:[null]){
      const key=sha(file?file.content:messageKey);
      if((await db.query('SELECT 1 FROM mail_suggestions WHERE user_id=$1 AND dedupe_key=$2',[userId,key])).rowCount)continue;
      await store(db,{userId,uploadDir,key,file,info,verdict});
      created++;
    }
  }
  await db.query('INSERT INTO mail_seen(user_id,message_key) VALUES($1,$2) ON CONFLICT DO NOTHING',[userId,messageKey]);
  return created;
}

async function store(db,{userId,uploadDir,key,file,info,verdict}){
  let target,receiptId=null;
  const client=await db.connect();
  try{
    await client.query('BEGIN');
    if(file){
      const stored=crypto.randomUUID()+file.ext;
      await fs.promises.mkdir(uploadDir,{recursive:true});
      target=path.join(uploadDir,stored);
      await fs.promises.writeFile(target,file.content,{flag:'wx',mode:0o640});
      receiptId=(await client.query('INSERT INTO receipts(user_id,original_name,stored_name,mime_type,size_bytes) VALUES($1,$2,$3,$4,$5) RETURNING id',[userId,file.name,stored,file.mime,file.content.length])).rows[0].id;
    }
    await client.query('INSERT INTO mail_suggestions(user_id,dedupe_key,mail_date,sender,subject,supplier_name,amount,invoice_number,certainty,receipt_id) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',[userId,key,info.date,info.sender,info.subject||'(ohne Betreff)',info.supplierName,info.amount,info.invoiceNumber,verdict,receiptId]);
    await client.query('COMMIT');
  }catch(error){
    await client.query('ROLLBACK').catch(()=>{});
    if(target)await fs.promises.unlink(target).catch(()=>{});
    throw error;
  }finally{client.release()}
}
module.exports={processMail,sha};
