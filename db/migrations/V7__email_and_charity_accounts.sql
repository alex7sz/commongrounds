-- V7: independent email accounts and verified charity profiles.

ALTER TABLE users
    ALTER COLUMN apple_sub DROP NOT NULL,
    ADD COLUMN email text,
    ADD COLUMN password_hash text,
    ADD COLUMN account_type text NOT NULL DEFAULT 'member'
        CHECK (account_type IN ('member', 'charity'));

CREATE UNIQUE INDEX users_email_lower_key ON users (lower(email)) WHERE email IS NOT NULL;

CREATE TABLE charities (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    legal_name text NOT NULL,
    website_url text NOT NULL,
    donation_url text NOT NULL,
    city text NOT NULL,
    verification_status text NOT NULL DEFAULT 'pending'
        CHECK (verification_status IN ('pending', 'verified', 'rejected')),
    verified_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX charities_city_idx ON charities (lower(city));
