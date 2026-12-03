// Bildschirmfotos der Web-App in iPhone-Breite (Referenz für den Vergleich mit der iOS-App).
// Aufruf: WEB_URL=http://127.0.0.1:3010 DEMO_USER=demo DEMO_PASSWORD=… OUT=ios/ergebnis/web node ios/ci/web-shots.js
const {chromium}=require('playwright');
const base=process.env.WEB_URL||'http://127.0.0.1:3010', out=process.env.OUT||'ios/ergebnis/web';
const pages=[['dashboard','/dashboard'],['buchungen','/transactions'],['einnahmen','/income'],['ausgaben','/expenses'],['konten','/accounts'],['kategorien','/categories'],['wiederkehrend','/recurring'],['rechnungen','/invoices'],['belege','/receipts'],['steuer','/tax'],['kunden','/customers'],['lieferanten','/suppliers'],['projekte','/projects'],['import','/import'],['protokoll','/audit'],['updates','/updates'],['benutzer','/users'],['konto','/account']];
(async()=>{
  const browser=await chromium.launch();
  for(const scheme of ['light','dark']){
    const ctx=await browser.newContext({viewport:{width:390,height:844},deviceScaleFactor:2,isMobile:true,colorScheme:scheme,locale:'de-DE'});
    const page=await ctx.newPage();
    await page.goto(base+'/login');
    await page.fill('input[name=identity]',process.env.DEMO_USER||'demo');
    await page.fill('input[name=password]',process.env.DEMO_PASSWORD);
    await Promise.all([page.waitForNavigation(),page.click('button.btn-primary')]);
    for(const [name,url] of pages){
      await page.goto(base+url,{waitUntil:'networkidle'}).catch(()=>{});
      await page.waitForTimeout(600);
      await page.screenshot({path:`${out}/${name}-${scheme}.png`,fullPage:false});
      if(name==='dashboard')await page.screenshot({path:`${out}/dashboard-voll-${scheme}.png`,fullPage:true});
    }
    await ctx.close();
  }
  await browser.close();
})().catch(e=>{console.error(e.message);process.exit(1)});
