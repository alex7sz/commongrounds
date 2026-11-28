-- Dev-only demo data so the app is not empty. NOT a migration: never run in production.
-- Idempotent: every row has a fixed UUID and is inserted with ON CONFLICT DO NOTHING,
-- so running it twice changes nothing. It never updates or deletes existing rows.
-- Seed users cannot log in (no real Apple token); they only author content.
--
-- Load:  docker compose exec -T db psql -U app -1 -v ON_ERROR_STOP=1 < db/seed/dev.sql

-- Users
INSERT INTO users (id, apple_sub, name) VALUES
    ('5eed0000-0000-4000-8000-000000000001', 'seed-user-1', 'Anna'),
    ('5eed0000-0000-4000-8000-000000000002', 'seed-user-2', 'Markus'),
    ('5eed0000-0000-4000-8000-000000000003', 'seed-user-3', 'Leyla')
ON CONFLICT DO NOTHING;

-- Communities (creators are admins below)
INSERT INTO communities (id, name, description, location, radius_m, created_by) VALUES
    ('5eed0000-0000-4000-8000-000000000101', 'Neubiberg Neighbours',
     'Coffee, chats and a helping hand around Gymnasium Neubiberg. Everyone is welcome, especially if you have not talked to anyone in a while.',
     ST_SetSRID(ST_MakePoint(11.6640, 48.0780), 4326)::geography, 800,
     '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000102', 'Ottobrunn Together',
     'Walks, repair afternoons and neighbourly favours in the heart of Ottobrunn.',
     ST_SetSRID(ST_MakePoint(11.6650, 48.0670), 4326)::geography, 1500,
     '5eed0000-0000-4000-8000-000000000002'),
    ('5eed0000-0000-4000-8000-000000000103', 'Schwabing Social Table',
     'Board games, shared meals and good company for people living in Schwabing.',
     ST_SetSRID(ST_MakePoint(11.5850, 48.1620), 4326)::geography, 1200,
     '5eed0000-0000-4000-8000-000000000003'),
    ('5eed0000-0000-4000-8000-000000000104', 'Maxvorstadt Kiez',
     'Students, families and long-time residents of Maxvorstadt looking out for each other.',
     ST_SetSRID(ST_MakePoint(11.5700, 48.1500), 4326)::geography, 1000,
     '5eed0000-0000-4000-8000-000000000001')
ON CONFLICT DO NOTHING;

-- Memberships
INSERT INTO memberships (community_id, user_id, role) VALUES
    ('5eed0000-0000-4000-8000-000000000101', '5eed0000-0000-4000-8000-000000000001', 'admin'),
    ('5eed0000-0000-4000-8000-000000000101', '5eed0000-0000-4000-8000-000000000002', 'member'),
    ('5eed0000-0000-4000-8000-000000000101', '5eed0000-0000-4000-8000-000000000003', 'member'),
    ('5eed0000-0000-4000-8000-000000000102', '5eed0000-0000-4000-8000-000000000002', 'admin'),
    ('5eed0000-0000-4000-8000-000000000102', '5eed0000-0000-4000-8000-000000000001', 'member'),
    ('5eed0000-0000-4000-8000-000000000103', '5eed0000-0000-4000-8000-000000000003', 'admin'),
    ('5eed0000-0000-4000-8000-000000000103', '5eed0000-0000-4000-8000-000000000002', 'member'),
    ('5eed0000-0000-4000-8000-000000000104', '5eed0000-0000-4000-8000-000000000001', 'admin'),
    ('5eed0000-0000-4000-8000-000000000104', '5eed0000-0000-4000-8000-000000000003', 'member')
ON CONFLICT DO NOTHING;

-- Community impact tags
INSERT INTO community_impact_tags (community_id, tag_id)
SELECT v.community_id::uuid, t.id
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000101', 'social-connection'),
    ('5eed0000-0000-4000-8000-000000000101', 'health'),
    ('5eed0000-0000-4000-8000-000000000102', 'environment'),
    ('5eed0000-0000-4000-8000-000000000102', 'mobility'),
    ('5eed0000-0000-4000-8000-000000000103', 'culture'),
    ('5eed0000-0000-4000-8000-000000000103', 'food-sharing'),
    ('5eed0000-0000-4000-8000-000000000104', 'education'),
    ('5eed0000-0000-4000-8000-000000000104', 'accessibility')
) AS v(community_id, slug)
JOIN impact_tags t ON t.slug = v.slug
ON CONFLICT DO NOTHING;

-- Posts: events (no direction), skills and resources (offer or request)
INSERT INTO events (id, community_id, name, description, starts_at, location, status, kind, direction, capacity, created_by) VALUES
    -- Neubiberg
    ('5eed0000-0000-4000-8000-000000000201', '5eed0000-0000-4000-8000-000000000101',
     'Sunday coffee morning',
     'Cake, coffee and no agenda. Come for ten minutes or stay for the whole morning.',
     now() + interval '5 days', ST_SetSRID(ST_MakePoint(11.6645, 48.0783), 4326)::geography,
     'planned', 'event', NULL, 20, '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000202', '5eed0000-0000-4000-8000-000000000101',
     'Help setting up video calls',
     'I would love to see my grandchildren on a video call but cannot manage the tablet. Could someone show me, patiently?',
     NULL, ST_SetSRID(ST_MakePoint(11.6638, 48.0776), 4326)::geography,
     'open', 'skill', 'request', 2, '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000203', '5eed0000-0000-4000-8000-000000000101',
     'Vegetables from my garden',
     'Too many courgettes and tomatoes this year. Take what you need, and stay for a chat if you like.',
     NULL, ST_SetSRID(ST_MakePoint(11.6652, 48.0788), 4326)::geography,
     'open', 'resource', 'offer', NULL, '5eed0000-0000-4000-8000-000000000002'),
    -- Ottobrunn
    ('5eed0000-0000-4000-8000-000000000204', '5eed0000-0000-4000-8000-000000000102',
     'Gentle walk through Ottobrunn',
     'An easy one-hour stroll at a relaxed pace, ending with tea. Benches along the way.',
     now() + interval '3 days', ST_SetSRID(ST_MakePoint(11.6655, 48.0672), 4326)::geography,
     'planned', 'event', NULL, 12, '5eed0000-0000-4000-8000-000000000002'),
    ('5eed0000-0000-4000-8000-000000000205', '5eed0000-0000-4000-8000-000000000102',
     'Bike repair help',
     'I can fix punctures, brakes and gears. Bring your bike and we will do it together.',
     NULL, ST_SetSRID(ST_MakePoint(11.6641, 48.0665), 4326)::geography,
     'open', 'skill', 'offer', NULL, '5eed0000-0000-4000-8000-000000000002'),
    ('5eed0000-0000-4000-8000-000000000206', '5eed0000-0000-4000-8000-000000000102',
     'Looking for a warm winter coat',
     'A neighbour who recently arrived needs a winter coat, size M. Any warm coat would be a wonderful welcome.',
     NULL, ST_SetSRID(ST_MakePoint(11.6660, 48.0679), 4326)::geography,
     'open', 'resource', 'request', NULL, '5eed0000-0000-4000-8000-000000000001'),
    -- Schwabing
    ('5eed0000-0000-4000-8000-000000000207', '5eed0000-0000-4000-8000-000000000103',
     'Board game evening',
     'Easy games, snacks and friendly faces. Newcomers and beginners welcome.',
     now() + interval '8 days', ST_SetSRID(ST_MakePoint(11.5855, 48.1624), 4326)::geography,
     'planned', 'event', NULL, 16, '5eed0000-0000-4000-8000-000000000003'),
    ('5eed0000-0000-4000-8000-000000000208', '5eed0000-0000-4000-8000-000000000103',
     'Free piano lessons for beginners',
     'Retired music teacher offering an hour of piano a week to anyone who wants to start, at any age.',
     NULL, ST_SetSRID(ST_MakePoint(11.5843, 48.1617), 4326)::geography,
     'open', 'skill', 'offer', 3, '5eed0000-0000-4000-8000-000000000003'),
    ('5eed0000-0000-4000-8000-000000000209', '5eed0000-0000-4000-8000-000000000103',
     'Books to give away',
     'Two boxes of novels in English and German, free to a good home. Pick up from my doorstep.',
     NULL, ST_SetSRID(ST_MakePoint(11.5861, 48.1630), 4326)::geography,
     'open', 'resource', 'offer', NULL, '5eed0000-0000-4000-8000-000000000002'),
    -- Maxvorstadt
    ('5eed0000-0000-4000-8000-000000000210', '5eed0000-0000-4000-8000-000000000104',
     'Reading circle',
     'We read a short story aloud and talk about it over tea. No preparation needed.',
     now() + interval '10 days', ST_SetSRID(ST_MakePoint(11.5705, 48.1503), 4326)::geography,
     'planned', 'event', NULL, 10, '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000211', '5eed0000-0000-4000-8000-000000000104',
     'Help with German forms',
     'I am new to Munich and the paperwork is overwhelming. Would someone sit with me and explain the letters?',
     NULL, ST_SetSRID(ST_MakePoint(11.5694, 48.1497), 4326)::geography,
     'open', 'skill', 'request', 1, '5eed0000-0000-4000-8000-000000000003'),
    ('5eed0000-0000-4000-8000-000000000212', '5eed0000-0000-4000-8000-000000000104',
     'Folding tables for a street party',
     'We are organising a courtyard get-together and need two folding tables for an afternoon.',
     NULL, ST_SetSRID(ST_MakePoint(11.5712, 48.1508), 4326)::geography,
     'open', 'resource', 'request', NULL, '5eed0000-0000-4000-8000-000000000001')
ON CONFLICT DO NOTHING;

-- Post impact tags
INSERT INTO event_impact_tags (event_id, tag_id)
SELECT v.event_id::uuid, t.id
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000201', 'social-connection'),
    ('5eed0000-0000-4000-8000-000000000201', 'food-sharing'),
    ('5eed0000-0000-4000-8000-000000000202', 'education'),
    ('5eed0000-0000-4000-8000-000000000202', 'social-connection'),
    ('5eed0000-0000-4000-8000-000000000203', 'food-sharing'),
    ('5eed0000-0000-4000-8000-000000000203', 'environment'),
    ('5eed0000-0000-4000-8000-000000000204', 'health'),
    ('5eed0000-0000-4000-8000-000000000204', 'social-connection'),
    ('5eed0000-0000-4000-8000-000000000205', 'mobility'),
    ('5eed0000-0000-4000-8000-000000000205', 'environment'),
    ('5eed0000-0000-4000-8000-000000000206', 'social-connection'),
    ('5eed0000-0000-4000-8000-000000000207', 'culture'),
    ('5eed0000-0000-4000-8000-000000000207', 'social-connection'),
    ('5eed0000-0000-4000-8000-000000000208', 'culture'),
    ('5eed0000-0000-4000-8000-000000000208', 'education'),
    ('5eed0000-0000-4000-8000-000000000209', 'education'),
    ('5eed0000-0000-4000-8000-000000000209', 'environment'),
    ('5eed0000-0000-4000-8000-000000000210', 'culture'),
    ('5eed0000-0000-4000-8000-000000000210', 'education'),
    ('5eed0000-0000-4000-8000-000000000211', 'education'),
    ('5eed0000-0000-4000-8000-000000000211', 'accessibility'),
    ('5eed0000-0000-4000-8000-000000000212', 'social-connection'),
    ('5eed0000-0000-4000-8000-000000000212', 'environment')
) AS v(event_id, slug)
JOIN impact_tags t ON t.slug = v.slug
ON CONFLICT DO NOTHING;

-- Participants: every post has its author as accepted organizer (as the API does);
-- the Neubiberg skill request also has one accepted and one pending helper
INSERT INTO event_participants (event_id, user_id, role, status) VALUES
    ('5eed0000-0000-4000-8000-000000000201', '5eed0000-0000-4000-8000-000000000001', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000202', '5eed0000-0000-4000-8000-000000000001', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000203', '5eed0000-0000-4000-8000-000000000002', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000204', '5eed0000-0000-4000-8000-000000000002', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000205', '5eed0000-0000-4000-8000-000000000002', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000206', '5eed0000-0000-4000-8000-000000000001', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000207', '5eed0000-0000-4000-8000-000000000003', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000208', '5eed0000-0000-4000-8000-000000000003', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000209', '5eed0000-0000-4000-8000-000000000002', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000210', '5eed0000-0000-4000-8000-000000000001', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000211', '5eed0000-0000-4000-8000-000000000003', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000212', '5eed0000-0000-4000-8000-000000000001', 'organizer', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000201', '5eed0000-0000-4000-8000-000000000003', 'participant', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000202', '5eed0000-0000-4000-8000-000000000002', 'participant', 'accepted'),
    ('5eed0000-0000-4000-8000-000000000202', '5eed0000-0000-4000-8000-000000000003', 'participant', 'pending')
ON CONFLICT DO NOTHING;

-- News
INSERT INTO news (id, community_id, name, topic) VALUES
    ('5eed0000-0000-4000-8000-000000000301', '5eed0000-0000-4000-8000-000000000101',
     'Welcome to Neubiberg Neighbours',
     'We are a small, friendly group. Say hello, join the Sunday coffee morning, and tell us what you could use a hand with.'),
    ('5eed0000-0000-4000-8000-000000000302', '5eed0000-0000-4000-8000-000000000103',
     'Schwabing Social Table is open',
     'Our first board game evening is coming up. Bring a friend or come alone, we will save you a seat.')
ON CONFLICT DO NOTHING;
