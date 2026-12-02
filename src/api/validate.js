const {parseAmount}=require('../utils/amount');

const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const isUuid=value=>typeof value==='string'&&UUID.test(value);

const isDate=value=>{
  if(!/^\d{4}-\d{2}-\d{2}$/.test(value??''))return false;
  const date=new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(date.getTime())&&date.toISOString().startsWith(value);
};

function parseTransaction(body){
  const input=body??{};
  if(!isUuid(input.id))return {error:'Buchungs-ID fehlt.'};
  if(!['income','expense'].includes(input.type))return {error:'Art muss Einnahme oder Ausgabe sein.'};
  const amount=parseAmount(input.amount,{allowNegative:false});
  if(!(amount>0&&amount<1e12))return {error:'Bitte einen Betrag größer 0 angeben.'};
  const description=String(input.description??'').trim();
  if(!description||description.length>500)return {error:'Bitte eine Bezeichnung angeben.'};
  if(!isDate(input.date))return {error:'Ungültiges Datum.'};
  for(const key of ['accountId','categoryId'])if(input[key]!=null&&!isUuid(input[key]))return {error:'Ungültige Auswahl.'};
  return {value:{id:input.id.toLowerCase(),type:input.type,amount,description,date:input.date,accountId:input.accountId??null,categoryId:input.categoryId??null}};
}

module.exports={parseTransaction,isUuid};
