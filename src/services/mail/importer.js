// Holt Mails per IMAP. Das Postfach wird nur lesend geöffnet: nichts wird verschoben,
// gelöscht oder als gelesen markiert.
const path=require('path');
const {processMail,sha}=require('./process');

function config(env=process.env){
  const c={host:env.MAIL_IMAP_HOST,port:Number(env.MAIL_IMAP_PORT)||993,user:env.MAIL_IMAP_USER,pass:env.MAIL_IMAP_PASSWORD,
    folder:env.MAIL_IMAP_FOLDER||'INBOX',appUser:env.MAIL_IMPORT_USER,days:Math.min(Math.max(Number(env.MAIL_IMPORT_DAYS)||30,1),365),
    maxBytes:(Number(env.UPLOAD_MAX_MB)||10)*1024*1024,
    maxPerRun:100}; // begrenzt Speicher und Modellaufrufe; der Rest folgt beim nächsten Lauf
  return c.host&&c.user&&c.pass&&c.appUser?c:null;
}

let running=false;
// Bibliotheken erst beim Abruf laden; Tests setzen stattdessen eigene ein.
const libraries=()=>({ImapFlow:require('imapflow').ImapFlow,simpleParser:require('mailparser').simpleParser});
async function importMail({db,settings=config(),uploadDir=path.join(process.cwd(),'uploads'),load=libraries,decide}){
  if(!settings)throw new Error('Der E-Mail-Import ist nicht eingerichtet.');
  if(running)throw new Error('Ein Import läuft bereits.');
  running=true;
  try{
    const user=(await db.query('SELECT id FROM users WHERE username=$1 AND active',[settings.appUser])).rows[0];
    if(!user)throw new Error('MAIL_IMPORT_USER passt zu keinem aktiven Benutzer.');
    const knownSuppliers=(await db.query('SELECT name,email FROM suppliers WHERE user_id=$1',[user.id])).rows;
    const {ImapFlow,simpleParser}=load();
    const client=new ImapFlow({host:settings.host,port:settings.port,secure:true,auth:{user:settings.user,pass:settings.pass},logger:false});
    const result={checked:0,created:0,failed:0};
    await client.connect();
    try{
      const lock=await client.getMailboxLock(settings.folder,{readOnly:true});
      try{
        const since=new Date(Date.now()-settings.days*864e5);
        const uids=await client.search({since},{uid:true})||[];
        const envelopes=uids.length?await client.fetchAll(uids,{envelope:true,size:true},{uid:true}):[];
        for(const m of envelopes){
          const messageKey=sha(m.envelope?.messageId||`${settings.folder}:${client.mailbox.uidValidity}:${m.uid}`);
          if((await db.query('SELECT 1 FROM mail_seen WHERE user_id=$1 AND message_key=$2',[user.id,messageKey])).rowCount)continue;
          if(m.size>settings.maxBytes*3)continue;
          if(result.checked+result.failed>=(settings.maxPerRun??100))break;
          const full=await client.fetchOne(m.uid,{source:true},{uid:true});
          try{
            result.created+=await processMail(await simpleParser(full.source),{db,userId:user.id,uploadDir,knownSuppliers,maxBytes:settings.maxBytes,messageKey,decide});
            result.checked++;
          }catch(error){
            if(error.message.includes('decide'))throw error;
            result.failed++;console.error('mail-import',error.code||error.name);
          }
        }
      }finally{lock.release()}
    }finally{await client.logout().catch(()=>{})}
    return result;
  }finally{running=false}
}
module.exports={importMail,config};
