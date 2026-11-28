-- V8: expiring one-time tokens for email verification and password reset.

ALTER TABLE users
    ADD COLUMN email_verified boolean NOT NULL DEFAULT true;

CREATE TABLE auth_tokens (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind text NOT NULL CHECK (kind IN ('email_verification', 'password_reset')),
    token_hash text NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    used_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX auth_tokens_lookup_idx ON auth_tokens (user_id, kind, expires_at)
    WHERE used_at IS NULL;
