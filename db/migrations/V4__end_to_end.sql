-- V4: the 2026-11-28 product decisions (docs/agents/decisions.md).
-- Posts are event / need / offer, the newsfeed is posted events, impact is measured per metric,
-- events have a place text, communities have a kind and an optional slug, reactions are stored,
-- chats are event, community or direct chats with read markers.

-- 1. Post kinds: skill/resource + direction become need (someone is searching) / offer (someone gives)
ALTER TABLE events DROP CONSTRAINT events_direction_matches_kind;
ALTER TABLE events DROP CONSTRAINT events_kind_check;
UPDATE events SET kind = CASE WHEN direction = 'request' THEN 'need' ELSE 'offer' END
WHERE kind IN ('skill', 'resource');
ALTER TABLE events DROP COLUMN direction;
ALTER TABLE events ADD CONSTRAINT events_kind_check CHECK (kind IN ('event', 'need', 'offer'));

-- Events use planned/took_place/cancelled, needs and offers use open/done/cancelled.
UPDATE events SET status = 'open' WHERE kind <> 'event' AND status = 'planned';
ALTER TABLE events ADD CONSTRAINT events_status_matches_kind CHECK (
    (kind = 'event' AND status IN ('planned', 'took_place', 'cancelled'))
    OR (kind <> 'event' AND status IN ('open', 'done', 'cancelled'))
);

-- 2. Place text, and posting a finished event to the newsfeed
ALTER TABLE events
    ADD COLUMN place text NULL,
    ADD COLUMN posted_at timestamptz NULL,
    ADD COLUMN caption text NULL,
    ADD COLUMN story text NULL,
    ADD CONSTRAINT events_posted_only_after_it_took_place CHECK (
        posted_at IS NULL OR (kind = 'event' AND status = 'took_place')
    );
CREATE INDEX events_posted_at_idx ON events (posted_at) WHERE posted_at IS NOT NULL;

-- 3. The news table is replaced by posted events; photos belong to events only
DELETE FROM photos WHERE event_id IS NULL;
ALTER TABLE photos DROP CONSTRAINT photos_exactly_one_parent;
ALTER TABLE photos DROP COLUMN news_id;
ALTER TABLE photos ALTER COLUMN event_id SET NOT NULL;
DROP TABLE news;

-- 4. Impact: a few metrics, each event records an amount per metric. Community impact is the sum.
DROP TABLE community_impact_tags;
DELETE FROM event_impact_tags;
DELETE FROM impact_tags;
ALTER TABLE impact_tags ADD COLUMN unit text NOT NULL;
ALTER TABLE event_impact_tags ADD COLUMN amount numeric NOT NULL CHECK (amount > 0);
INSERT INTO impact_tags (slug, name, unit) VALUES
    ('litter-bags', 'Litter collected', 'bags of litter'),
    ('km-run', 'Distance run', 'km run'),
    ('donations', 'Donations', 'donations');

-- 5. Communities: kind, and a slug that links seeded communities to the outlines hard-coded in the app
ALTER TABLE communities
    ADD COLUMN kind text NOT NULL DEFAULT 'neighborhood' CHECK (kind IN ('city', 'neighborhood', 'interest')),
    ADD COLUMN slug text NULL UNIQUE;

-- 6. Reactions on events (one row per user and reaction)
CREATE TABLE event_reactions (
    event_id uuid NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reaction text NOT NULL CHECK (reaction IN ('party', 'heart', 'wow')),
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (event_id, user_id, reaction)
);

-- 7. Chats: event group chat, community group chat, direct chat between two users
ALTER TABLE chats
    ADD COLUMN kind text NULL,
    ADD COLUMN direct_key text NULL UNIQUE,
    ADD COLUMN created_at timestamptz NOT NULL DEFAULT now();
UPDATE chats SET kind = CASE WHEN event_id IS NOT NULL THEN 'event' ELSE 'community' END;
ALTER TABLE chats ALTER COLUMN kind SET NOT NULL;
ALTER TABLE chats DROP CONSTRAINT chats_check;
ALTER TABLE chats ADD CONSTRAINT chats_kind_check CHECK (kind IN ('event', 'community', 'direct'));
ALTER TABLE chats ADD CONSTRAINT chats_parent_matches_kind CHECK (
    (kind = 'event' AND event_id IS NOT NULL AND community_id IS NULL AND direct_key IS NULL)
    OR (kind = 'community' AND community_id IS NOT NULL AND event_id IS NULL AND direct_key IS NULL)
    OR (kind = 'direct' AND event_id IS NULL AND community_id IS NULL AND direct_key IS NOT NULL)
);

-- Members of direct chats. Event and community chat members come from participants and memberships.
CREATE TABLE chat_members (
    chat_id uuid NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    PRIMARY KEY (chat_id, user_id)
);
CREATE INDEX chat_members_user_id_idx ON chat_members (user_id);

-- Unread counts: messages after last_read_at
CREATE TABLE chat_reads (
    chat_id uuid NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    last_read_at timestamptz NOT NULL,
    PRIMARY KEY (chat_id, user_id)
);

-- Every post and every community has its group chat
INSERT INTO chats (kind, event_id)
SELECT 'event', e.id FROM events e WHERE NOT EXISTS (SELECT 1 FROM chats c WHERE c.event_id = e.id);
INSERT INTO chats (kind, community_id)
SELECT 'community', co.id FROM communities co WHERE NOT EXISTS (SELECT 1 FROM chats c WHERE c.community_id = co.id);
