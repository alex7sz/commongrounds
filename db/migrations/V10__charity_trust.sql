-- V10: anti-scam checks for charities: ownership proof, uniqueness, community reports.

ALTER TABLE charities
    ADD COLUMN website_host text,
    ADD COLUMN name_key text,
    ADD COLUMN proof_token text,
    ADD COLUMN email_confirmed_at timestamptz,
    ADD COLUMN website_proven_at timestamptz;

UPDATE charities SET
    website_host = lower(regexp_replace(regexp_replace(website_url, '^https?://(www\.)?', ''), '[/:?#].*$', '')),
    name_key = regexp_replace(lower(legal_name), '[^a-z0-9]', '', 'g'),
    proof_token = encode(gen_random_bytes(16), 'hex');

ALTER TABLE charities
    ALTER COLUMN website_host SET NOT NULL,
    ALTER COLUMN name_key SET NOT NULL,
    ALTER COLUMN proof_token SET NOT NULL;

CREATE UNIQUE INDEX charities_website_host_key ON charities (website_host) WHERE verification_status <> 'rejected';
CREATE UNIQUE INDEX charities_name_key_key ON charities (name_key) WHERE verification_status <> 'rejected';

ALTER TABLE charities DROP CONSTRAINT charities_verification_status_check;
ALTER TABLE charities ADD CONSTRAINT charities_verification_status_check
    CHECK (verification_status IN ('pending', 'verified', 'rejected', 'suspended'));

CREATE TABLE charity_reports (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    charity_id uuid NOT NULL REFERENCES charities(id) ON DELETE CASCADE,
    reporter_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reason text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (charity_id, reporter_id)
);
