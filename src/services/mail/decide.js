// Entscheidet anhand der Merkmale aus signals.js, was mit einer Mail passiert:
//   'invoice' -> wird direkt als Vorschlag abgelegt
//   'unsure'  -> das lokale Modell (Ollama) wird gefragt
//   'ignore'  -> wird verworfen
// Merkmale (alle true/false): subjectMentionsInvoice, bodyMentionsInvoice,
// attachmentMentionsInvoice, senderMentionsInvoice, hasPdf, hasAmount, knownSupplier, looksLikeAdvertising
function decide(signals){
  // Vorsichtig ausgelegt: 'ignore' ist praktisch endgültig, im Zweifel also 'unsure'.
  // Betreff, Anhangsname oder Absender nennen die Rechnung ausdrücklich.
  const named=signals.subjectMentionsInvoice||signals.attachmentMentionsInvoice||signals.senderMentionsInvoice;
  if(named&&signals.hasPdf&&!signals.looksLikeAdvertising)return'invoice';
  if(named)return'unsure';
  if(signals.bodyMentionsInvoice&&!signals.looksLikeAdvertising)return'unsure';
  if(signals.hasPdf&&(signals.knownSupplier||signals.hasAmount))return'unsure';
  return'ignore';
}
module.exports={decide};
