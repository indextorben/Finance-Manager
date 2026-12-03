const test = require('node:test');
const assert = require('node:assert/strict');
const smtpOptions = require('../src/utils/smtp');

test('lokales Mailpit ohne Anmeldung verlangt kein TLS', () => {
  const options = smtpOptions({});
  assert.equal(options.secure, false);
  assert.equal(options.requireTLS, false);
  assert.equal(options.auth, undefined);
});

test('mit Zugangsdaten wird STARTTLS verlangt, Port 465 nutzt direktes TLS', () => {
  const env = { SMTP_USER: 'user', SMTP_PASS: 'x' };
  assert.equal(smtpOptions({ ...env, SMTP_PORT: '587' }).requireTLS, true);
  assert.equal(smtpOptions({ ...env, SMTP_PORT: '465' }).secure, true);
});

test('die automatische Wahl lässt sich überschreiben', () => {
  assert.equal(smtpOptions({ SMTP_USER: 'user', SMTP_REQUIRE_TLS: 'false' }).requireTLS, false);
  assert.equal(smtpOptions({ SMTP_PORT: '465', SMTP_SECURE: 'false' }).secure, false);
});
