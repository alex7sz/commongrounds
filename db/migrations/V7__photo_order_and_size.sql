-- V7: photo uploads (docs/agents/decisions.md, 2026-11-28 photos).
-- Files live in object storage (Cloud Storage bucket in the cloud, a local folder in development);
-- photos.storage_key is the object name. Photos belong to a post (event, need or offer).
ALTER TABLE photos
    ADD COLUMN position int NOT NULL DEFAULT 0,
    ADD COLUMN width int NULL CHECK (width > 0),
    ADD COLUMN height int NULL CHECK (height > 0);
CREATE INDEX photos_event_id_position_idx ON photos (event_id, position);
ALTER TABLE photos ADD CONSTRAINT photos_storage_key_key UNIQUE (storage_key);
