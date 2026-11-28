CREATE TABLE device_tokens (
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token text NOT NULL,
    platform text NOT NULL DEFAULT 'ios',
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, token)
);

CREATE INDEX device_tokens_token_idx ON device_tokens (token);
