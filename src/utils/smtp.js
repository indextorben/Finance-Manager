// Transport-Einstellungen für ausgehende Mails.
// Sobald Zugangsdaten gesetzt sind, wird TLS verlangt, damit sie nie im Klartext über das Netz gehen.
module.exports = function smtpOptions(env = process.env) {
  const port = Number(env.SMTP_PORT || 1025);
  const secure = env.SMTP_SECURE ? env.SMTP_SECURE === 'true' : port === 465;
  const requireTLS = !secure && (env.SMTP_REQUIRE_TLS ? env.SMTP_REQUIRE_TLS === 'true' : Boolean(env.SMTP_USER));
  return {
    host: env.SMTP_HOST || 'mailpit',
    port,
    secure,
    requireTLS,
    auth: env.SMTP_USER ? { user: env.SMTP_USER, pass: env.SMTP_PASS } : undefined,
  };
};
