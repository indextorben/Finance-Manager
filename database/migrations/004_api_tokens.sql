-- Zugangs-Token der iPhone-App. Gespeichert wird nur der SHA-256-Hash.
-- password_stamp bindet das Token an das Passwort: nach einem Wechsel gilt es nicht mehr.
CREATE TABLE IF NOT EXISTS api_tokens(id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE, token_hash text NOT NULL UNIQUE, password_stamp text NOT NULL, device_name varchar(120), created_at timestamptz NOT NULL DEFAULT now(), last_used_at timestamptz, expires_at timestamptz NOT NULL, revoked_at timestamptz);
CREATE INDEX IF NOT EXISTS idx_api_tokens_user ON api_tokens(user_id);
