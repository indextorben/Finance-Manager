// Einmaliger Importlauf, z. B. per Cron: node scripts/mail-import.js
// .env und uploads/ liegen im Projektordner, auch wenn Cron woanders startet.
process.chdir(require('path').join(__dirname,'..'));
require('dotenv').config();
const db=require('../src/config/db');
const {importMail}=require('../src/services/mail/importer');
importMail({db})
  .then(r=>console.log(`Geprüft: ${r.checked}, neue Vorschläge: ${r.created}, Fehler: ${r.failed}`))
  .catch(error=>{console.error(error.message);process.exitCode=1})
  .finally(()=>db.end());
