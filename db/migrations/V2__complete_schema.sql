-- V2: posts (events/skills/resources), photos, impact tags, roles, safe user deletion.

-- 1. Drops and alters on existing tables
ALTER TABLE users DROP COLUMN location;
ALTER TABLE events DROP COLUMN pictures;
ALTER TABLE news DROP COLUMN pictures;

ALTER TABLE events
    ADD COLUMN kind text NOT NULL DEFAULT 'event' CHECK (kind IN ('event', 'skill', 'resource')),
    ADD COLUMN direction text NULL CHECK (direction IN ('offer', 'request')),
    ADD COLUMN capacity int NULL CHECK (capacity > 0),
    ADD CONSTRAINT events_direction_matches_kind CHECK (
        (kind = 'event' AND direction IS NULL) OR (kind <> 'event' AND direction IS NOT NULL)
    );

ALTER TABLE events DROP CONSTRAINT events_status_check;
ALTER TABLE events ADD CONSTRAINT events_status_check
    CHECK (status IN ('planned', 'took_place', 'cancelled', 'open', 'done'));

ALTER TABLE event_participants
    ADD COLUMN status text NOT NULL DEFAULT 'accepted' CHECK (status IN ('pending', 'accepted'));

ALTER TABLE memberships
    ADD COLUMN role text NOT NULL DEFAULT 'member' CHECK (role IN ('member', 'admin'));

ALTER TABLE communities
    ADD CONSTRAINT communities_radius_m_bounds CHECK (radius_m > 0 AND radius_m <= 100000);

ALTER TABLE communities DROP CONSTRAINT communities_created_by_fkey;
ALTER TABLE communities ADD CONSTRAINT communities_created_by_fkey
    FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL;

ALTER TABLE events DROP CONSTRAINT events_created_by_fkey;
ALTER TABLE events ADD CONSTRAINT events_created_by_fkey
    FOREIGN KEY (created_by) REFERENCES users(id) ON DELETE SET NULL;

ALTER TABLE messages ALTER COLUMN user_id DROP NOT NULL;
ALTER TABLE messages DROP CONSTRAINT messages_user_id_fkey;
ALTER TABLE messages ADD CONSTRAINT messages_user_id_fkey
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL;

-- 2. New tables
CREATE TABLE photos (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    event_id uuid NULL REFERENCES events(id) ON DELETE CASCADE,
    news_id uuid NULL REFERENCES news(id) ON DELETE CASCADE,
    uploaded_by uuid NULL REFERENCES users(id) ON DELETE SET NULL,
    storage_key text NOT NULL,
    content_type text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT photos_exactly_one_parent CHECK ((event_id IS NOT NULL)::int + (news_id IS NOT NULL)::int = 1)
);

CREATE TABLE impact_tags (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    slug text UNIQUE NOT NULL,
    name text NOT NULL
);

CREATE TABLE event_impact_tags (
    event_id uuid NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    tag_id uuid NOT NULL REFERENCES impact_tags(id) ON DELETE CASCADE,
    PRIMARY KEY (event_id, tag_id)
);

CREATE TABLE community_impact_tags (
    community_id uuid NOT NULL REFERENCES communities(id) ON DELETE CASCADE,
    tag_id uuid NOT NULL REFERENCES impact_tags(id) ON DELETE CASCADE,
    PRIMARY KEY (community_id, tag_id)
);

-- 3. Seed tags
INSERT INTO impact_tags (slug, name) VALUES
    ('environment', 'Environment'),
    ('accessibility', 'Accessibility'),
    ('social-connection', 'Social connection'),
    ('education', 'Education'),
    ('health', 'Health'),
    ('food-sharing', 'Food sharing'),
    ('culture', 'Culture'),
    ('mobility', 'Mobility');

-- 4. Indexes
CREATE UNIQUE INDEX chats_event_id_key ON chats (event_id) WHERE event_id IS NOT NULL;
CREATE UNIQUE INDEX chats_community_id_key ON chats (community_id) WHERE community_id IS NOT NULL;
CREATE INDEX memberships_user_id_idx ON memberships (user_id);
CREATE INDEX event_participants_user_id_idx ON event_participants (user_id);
CREATE INDEX events_community_id_starts_at_idx ON events (community_id, starts_at);
CREATE INDEX events_kind_idx ON events (kind);
CREATE INDEX events_location_idx ON events USING GIST (location);
CREATE INDEX news_community_id_created_at_idx ON news (community_id, created_at);
CREATE INDEX messages_chat_id_created_at_idx ON messages (chat_id, created_at);
