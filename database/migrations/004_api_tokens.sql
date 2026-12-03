-- Zugangs-Token der iPhone-App. Gespeichert wird nur der SHA-256-Hash.
-- password_stamp bindet das Token an das Passwort: nach einem Wechsel gilt es nicht mehr.
CREATE TABLE IF NOT EXISTS api_tokens(id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE, token_hash text NOT NULL UNIQUE, password_stamp text NOT NULL, device_name varchar(120), created_at timestamptz NOT NULL DEFAULT now(), last_used_at timestamptz, expires_at timestamptz NOT NULL, revoked_at timestamptz);
CREATE INDEX IF NOT EXISTS idx_api_tokens_user ON api_tokens(user_id);
-- Wird ein Konto deaktiviert (egal ob in der Web-App oder der iPhone-App), werden seine Token
-- dauerhaft widerrufen und leben beim Reaktivieren nicht wieder auf.
CREATE OR REPLACE FUNCTION revoke_api_tokens_on_deactivate() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  UPDATE api_tokens SET revoked_at=now() WHERE user_id=NEW.id AND revoked_at IS NULL;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_users_revoke_api_tokens ON users;
CREATE TRIGGER trg_users_revoke_api_tokens AFTER UPDATE OF active ON users
  FOR EACH ROW WHEN (OLD.active AND NOT NEW.active) EXECUTE FUNCTION revoke_api_tokens_on_deactivate();
-- Bereits deaktivierte Konten nachziehen.
UPDATE api_tokens SET revoked_at=now() WHERE revoked_at IS NULL AND user_id IN (SELECT id FROM users WHERE NOT active);
