// Lesende Endpunkte der iPhone-App. Jede Abfrage ist wie die entsprechende Web-Seite
// auf den angemeldeten Benutzer (req.userId) beschränkt und parametrisiert.
const {PERIODS}=require('../services/dashboard-finance');

module.exports=function readRoutes(router,{db,wrap,fail,loadDashboard}){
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
};
