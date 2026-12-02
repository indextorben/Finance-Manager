// Fasst Schreibvarianten derselben Bezeichnung zusammen. Die Abfragen dazu stehen in app.js;
// sie liefern je exakter Schreibweise eine Zeile mit der Zahl der Verwendungen.
const {nameKey}=require('../../public/js/description-name');

const time=value=>value?new Date(value).getTime():0;
const newestFirst=(a,b)=>Number(Boolean(b.template))-Number(Boolean(a.template))||time(b.last_used)-time(a.last_used);

function groupByName(rows){
  const groups=new Map();
  for(const row of rows){
    const key=nameKey(row.description);
    if(!key)continue;
    if(!groups.has(key))groups.set(key,[]);
    groups.get(key).push(row);
  }
  return groups;
}

// Die häufigste Schreibweise einer Gruppe, bei Gleichstand alphabetisch die erste.
function mostUsed(group){
  const spellings=new Map();
  for(const row of group)spellings.set(row.description,(spellings.get(row.description)||0)+Number(row.uses));
  return [...spellings].sort((a,b)=>b[1]-a[1]||a[0].localeCompare(b[0],'de'))[0][0];
}

// Vorschlagsliste: eine Preisvorlage hat Vorrang, sonst zählt die zuletzt genutzte Variante.
function mergeSuggestions(rows,limit=300){
  return [...groupByName(rows).values()].map(group=>{
    const ordered=[...group].sort(newestFirst),source=ordered[0];
    return {
      description:mostUsed(group),
      uses:group.reduce((sum,row)=>sum+Number(row.uses),0),
      last_used:Math.max(...group.map(row=>time(row.last_used))),
      category_id:ordered.find(row=>row.category_id)?.category_id??null,
      net:source.net,tax:source.tax,gross:source.gross,
      template:group.some(row=>row.template)
    };
  }).sort((a,b)=>b.uses-a.uses||b.last_used-a.last_used||a.description.localeCompare(b.description,'de')).slice(0,limit);
}

// Schreibweise beim Speichern: eine bereits vorhandene bleibt, sonst gewinnt die häufigste.
function preferredSpelling(rows,description){
  const group=groupByName(rows).get(nameKey(description));
  if(!group||group.some(row=>row.description===description))return description;
  return mostUsed(group);
}

module.exports={mergeSuggestions,preferredSpelling};
