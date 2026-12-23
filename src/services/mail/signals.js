// Liest aus einer geparsten Mail die Merkmale, auf denen die Entscheidung beruht. Reine Funktionen.
const {parseAmount}=require('../../utils/amount');
const sniff=require('../../utils/sniff');

const INVOICE_WORDS=/\b(rechnung|rechnungsnummer|invoice|quittung|receipt|zahlungsbeleg|beitragsrechnung)/i;
// Absender mit Abrechnungs-Schlüsselwort (z. B. rechnung@, billing@, Buchhaltung ...), Adresse und Anzeigename.
const SENDER_WORDS=/\b(rechnung|rechnungen|billing|invoices?|buchhaltung|faktura|accounting)\b/i;
const NEGATIVE_WORDS=/\b(newsletter|gewinnspiel|rabattcode|angebot der woche|webinar)/i;
const AMOUNT=/(?:rechnungsbetrag|gesamtbetrag|gesamtsumme|zahlbetrag|zu zahlen|endbetrag|total|summe)[^\d\n]{0,30}(\d{1,3}(?:[.,]\d{3})*[.,]\d{2})(?!\d)/i;
const NUMBER=/(?:rechnungs?[\s-]?(?:nummer|nr\.?)|invoice\s*(?:number|no\.?|#))\s*[:#]?\s*([A-Z0-9][A-Z0-9\/-]{2,39})/i;
const MIN_IMAGE_BYTES=30*1024; // kleinere Bilder sind meist Logos aus der Signatur

const clean=(value,max)=>String(value??'').replace(/[\u0000-\u001f\u007f]+/g,' ').trim().slice(0,max);

// Betrag mit englischer Schreibweise ("1,234.56") vor dem Parsen ins deutsche Format drehen.
const readAmount=text=>{
  const raw=AMOUNT.exec(text)?.[1];
  if(!raw)return null;
  const german=raw.at(-3)==='.'?raw.replace(/,/g,'').replace('.',','):raw;
  const n=parseAmount(german,{allowNegative:false});
  return n>0&&n<1e12?n:null;
};

function usableAttachments(attachments,maxBytes){
  const out=[];
  for(const a of attachments??[]){
    if(!Buffer.isBuffer(a.content)||!a.content.length||a.content.length>maxBytes)continue;
    const kind=sniff(a.content);
    if(!kind)continue;
    if(kind.mime!=='application/pdf'&&(a.related||a.content.length<MIN_IMAGE_BYTES))continue;
    out.push({content:a.content,mime:kind.mime,ext:kind.ext,name:clean(String(a.filename??'').split(/[\\/]/).pop(),200)||'Anhang'+kind.ext});
  }
  return out.slice(0,5);
}

// mailparser fasst alle List-*-Header unter "list" zusammen.
const hasUnsubscribe=headers=>Boolean(headers?.get?.('list')?.unsubscribe||headers?.get?.('list-unsubscribe'));

function readMail(mail,{knownSuppliers=[],maxBytes=10*1024*1024}={}){
  const from=mail.from?.value?.[0]??{};
  const address=clean(from.address,255).toLowerCase();
  const domain=address.split('@')[1]??'';
  const subject=clean(mail.subject,500);
  const text=String(mail.text??'').slice(0,20000);
  const attachments=usableAttachments(mail.attachments,maxBytes);
  const supplier=knownSuppliers.find(s=>(s.email&&s.email.toLowerCase()===address)||(s.name&&clean(from.name,160).toLowerCase()===s.name.toLowerCase()));
  const amount=readAmount(subject+'\n'+text);
  return{
    sender:address,subject,text,attachments,amount,
    invoiceNumber:NUMBER.exec(subject+'\n'+text)?.[1]??null,
    supplierName:clean(supplier?.name||from.name||domain||'Unbekannt',160),
    date:(mail.date instanceof Date&&!Number.isNaN(+mail.date)?mail.date:new Date()).toISOString().slice(0,10),
    // Die Merkmale für decide():
    signals:{
      subjectMentionsInvoice:INVOICE_WORDS.test(subject),
      senderMentionsInvoice:SENDER_WORDS.test(address)||SENDER_WORDS.test(clean(from.name,160)),
      bodyMentionsInvoice:INVOICE_WORDS.test(text),
      attachmentMentionsInvoice:attachments.some(a=>INVOICE_WORDS.test(a.name)),
      hasPdf:attachments.some(a=>a.mime==='application/pdf'),
      hasAmount:amount!==null,
      knownSupplier:Boolean(supplier),
      looksLikeAdvertising:NEGATIVE_WORDS.test(subject)||hasUnsubscribe(mail.headers)
    }
  };
}
module.exports={readMail};
