-- Demo data so the app is not empty. NOT a migration. Loaded locally and, for the hackathon demo, once into
-- the cloud database (docs/agents/decisions.md). Remove its rows (ids 5eed0000-...) before a real launch.
-- It mirrors the iOS prototype's mock data (ios/CommonGrounds/Mock/MockData.swift): community slugs equal the
-- keys of the outlines hard-coded in the app, post types equal the Swift enum case names.
-- Idempotent: every row has a fixed UUID (prefix 5eed0000-) and is inserted with ON CONFLICT DO NOTHING,
-- so running it twice changes nothing. Its two UPDATEs only fill empty columns of its own rows;
-- it never touches other data.
-- Seed users cannot log in (no real Apple token); they only author content. Log in with your own account
-- (or POST /auth/dev locally) and join communities to see it.
--
-- Load:  docker compose exec -T db psql -U app -1 -v ON_ERROR_STOP=1 < db/seed/dev.sql
-- Fresh: scripts/dev-reset.sh (drops the local database, migrates, loads this file)

-- Users
INSERT INTO users (id, apple_sub, name) VALUES
    ('5eed0000-0000-4000-8000-000000000001', 'seed-user-1', 'Anna Keller'),
    ('5eed0000-0000-4000-8000-000000000002', 'seed-user-2', 'Tobias Maier'),
    ('5eed0000-0000-4000-8000-000000000003', 'seed-user-3', 'Lena Schmid'),
    ('5eed0000-0000-4000-8000-000000000004', 'seed-user-4', 'Murat Yilmaz'),
    ('5eed0000-0000-4000-8000-000000000005', 'seed-user-5', 'Sofia Bauer'),
    ('5eed0000-0000-4000-8000-000000000006', 'seed-user-6', 'Jonas Weber'),
    ('5eed0000-0000-4000-8000-000000000007', 'seed-user-7', 'Mira Hofer'),
    ('5eed0000-0000-4000-8000-000000000008', 'seed-user-8', 'David Lang'),
    ('5eed0000-0000-4000-8000-000000000009', 'seed-user-9', 'Emma Pauli'),
    ('5eed0000-0000-4000-8000-000000000010', 'seed-user-10', 'Hannes Frank')
ON CONFLICT DO NOTHING;

-- Communities (ids ...0101 to ...0135, generated from MockData.communities)
INSERT INTO communities (id, slug, name, kind, description, location, radius_m) VALUES
    ('5eed0000-0000-4000-8000-000000000101', 'munich', 'Munich', 'city', 'All of Munich: citywide events, swaps and neighbors helping neighbors.',
     ST_SetSRID(ST_MakePoint(11.575, 48.137), 4326)::geography, 9000),
    ('5eed0000-0000-4000-8000-000000000102', 'garching', 'Garching', 'city', 'Campus town north of Munich: research, students and a lot of bike paths.',
     ST_SetSRID(ST_MakePoint(11.6513, 48.2497), 4326)::geography, 4500),
    ('5eed0000-0000-4000-8000-000000000103', 'dachau', 'Dachau', 'city', 'Old town, artists'' colony and the Amper meadows.',
     ST_SetSRID(ST_MakePoint(11.4342, 48.2599), 4326)::geography, 6000),
    ('5eed0000-0000-4000-8000-000000000104', 'freising', 'Freising', 'city', 'Cathedral hill, university campus Weihenstephan and the Isar.',
     ST_SetSRID(ST_MakePoint(11.7489, 48.4028), 4326)::geography, 7000),
    ('5eed0000-0000-4000-8000-000000000105', 'freimann', 'Freimann', 'neighborhood', 'Our corner of the north: Fröttmaninger Heide, Ackermannbogen and everything in between.',
     ST_SetSRID(ST_MakePoint(11.610, 48.196), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000106', 'running', 'Running Club Munich', 'interest', 'Weekly runs along the Isar, all paces welcome. Coffee afterwards, always.',
     ST_SetSRID(ST_MakePoint(11.590, 48.150), 4326)::geography, 7000),
    ('5eed0000-0000-4000-8000-000000000107', 'altstadt', 'Altstadt-Lehel', 'neighborhood', 'Stadtbezirk 1 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5828, 48.1410), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000108', 'isarvorstadt', 'Ludwigsvorstadt-Isarvorstadt', 'neighborhood', 'Stadtbezirk 2 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5642, 48.1328), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000109', 'maxvorstadt', 'Maxvorstadt', 'neighborhood', 'Stadtbezirk 3 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5683, 48.1487), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000110', 'schwabing', 'Schwabing-West', 'neighborhood', 'Stadtbezirk 4 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5692, 48.1656), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000111', 'haidhausen', 'Au-Haidhausen', 'neighborhood', 'Stadtbezirk 5 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5968, 48.1333), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000112', 'sendling', 'Sendling', 'neighborhood', 'Stadtbezirk 6 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5491, 48.1107), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000113', 'westpark', 'Sendling-Westpark', 'neighborhood', 'Stadtbezirk 7 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5211, 48.1112), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000114', 'schwanthalerhoehe', 'Schwanthalerhöhe', 'neighborhood', 'Stadtbezirk 8 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5398, 48.1361), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000115', 'neuhausen', 'Neuhausen-Nymphenburg', 'neighborhood', 'Stadtbezirk 9 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5204, 48.1603), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000116', 'moosach', 'Moosach', 'neighborhood', 'Stadtbezirk 10 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5031, 48.1789), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000117', 'milbertshofen', 'Milbertshofen-Am Hart', 'neighborhood', 'Stadtbezirk 11 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5662, 48.1955), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000118', 'schwabingfreimann', 'Schwabing-Freimann', 'neighborhood', 'Stadtbezirk 12 of Munich.',
     ST_SetSRID(ST_MakePoint(11.6075, 48.1975), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000119', 'bogenhausen', 'Bogenhausen', 'neighborhood', 'Stadtbezirk 13 of Munich.',
     ST_SetSRID(ST_MakePoint(11.6467, 48.1594), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000120', 'bergamlaim', 'Berg am Laim', 'neighborhood', 'Stadtbezirk 14 of Munich.',
     ST_SetSRID(ST_MakePoint(11.6313, 48.1270), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000121', 'trudering', 'Trudering-Riem', 'neighborhood', 'Stadtbezirk 15 of Munich.',
     ST_SetSRID(ST_MakePoint(11.6897, 48.1234), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000122', 'perlach', 'Ramersdorf-Perlach', 'neighborhood', 'Stadtbezirk 16 of Munich.',
     ST_SetSRID(ST_MakePoint(11.6474, 48.0979), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000123', 'obergiesing', 'Obergiesing-Fasangarten', 'neighborhood', 'Stadtbezirk 17 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5938, 48.0990), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000124', 'untergiesing', 'Untergiesing-Harlaching', 'neighborhood', 'Stadtbezirk 18 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5618, 48.0941), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000125', 'thalkirchen', 'Thalkirchen-Obersendling-Forstenried-Fürstenried-Solln', 'neighborhood', 'Stadtbezirk 19 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5135, 48.0870), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000126', 'hadern', 'Hadern', 'neighborhood', 'Stadtbezirk 20 of Munich.',
     ST_SetSRID(ST_MakePoint(11.4787, 48.1133), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000127', 'pasing', 'Pasing-Obermenzing', 'neighborhood', 'Stadtbezirk 21 of Munich.',
     ST_SetSRID(ST_MakePoint(11.4647, 48.1527), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000128', 'aubing', 'Aubing-Lochhausen-Langwied', 'neighborhood', 'Stadtbezirk 22 of Munich.',
     ST_SetSRID(ST_MakePoint(11.4049, 48.1648), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000129', 'allach', 'Allach-Untermenzing', 'neighborhood', 'Stadtbezirk 23 of Munich.',
     ST_SetSRID(ST_MakePoint(11.4640, 48.1932), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000130', 'feldmoching', 'Feldmoching-Hasenbergl', 'neighborhood', 'Stadtbezirk 24 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5178, 48.2226), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000131', 'laim', 'Laim', 'neighborhood', 'Stadtbezirk 25 of Munich.',
     ST_SetSRID(ST_MakePoint(11.5047, 48.1373), 4326)::geography, 1800),
    ('5eed0000-0000-4000-8000-000000000132', 'bikes', 'Bike Repair Munich', 'interest', 'Learn to fix your bike and help others do the same.',
     ST_SetSRID(ST_MakePoint(11.560, 48.140), 4326)::geography, 6000),
    ('5eed0000-0000-4000-8000-000000000133', 'garden', 'Urban Gardening', 'interest', 'Community gardens, seed swaps and balcony tips.',
     ST_SetSRID(ST_MakePoint(11.600, 48.145), 4326)::geography, 6500),
    ('5eed0000-0000-4000-8000-000000000134', 'plasticfree', 'Plastic-Free Munich', 'interest', 'Tips, refill stations and clean-ups across the city.',
     ST_SetSRID(ST_MakePoint(11.580, 48.135), 4326)::geography, 8000),
    ('5eed0000-0000-4000-8000-000000000135', 'games', 'Board Game Nights', 'interest', 'Cozy evenings, new friends, zero screens.',
     ST_SetSRID(ST_MakePoint(11.575, 48.155), 4326)::geography, 5000)

ON CONFLICT DO NOTHING;

-- Creators of the user-made communities (the cities and districts have none)
UPDATE communities SET created_by = v.user_id::uuid
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000101', '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000105', '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000106', '5eed0000-0000-4000-8000-000000000006'),
    ('5eed0000-0000-4000-8000-000000000132', '5eed0000-0000-4000-8000-000000000010'),
    ('5eed0000-0000-4000-8000-000000000133', '5eed0000-0000-4000-8000-000000000005')
) AS v(community_id, user_id)
WHERE communities.id = v.community_id::uuid AND communities.created_by IS NULL;

-- Memberships: everyone is in Munich and Freimann, plus a few interest groups and districts
INSERT INTO memberships (community_id, user_id, role)
SELECT c::uuid, u.id, CASE WHEN co.created_by = u.id THEN 'admin' ELSE 'member' END
FROM (VALUES ('5eed0000-0000-4000-8000-000000000101'), ('5eed0000-0000-4000-8000-000000000105')) AS v(c)
CROSS JOIN users u
JOIN communities co ON co.id = v.c::uuid
WHERE starts_with(u.apple_sub, 'seed-user-')
ON CONFLICT DO NOTHING;

INSERT INTO memberships (community_id, user_id, role) VALUES
    ('5eed0000-0000-4000-8000-000000000106', '5eed0000-0000-4000-8000-000000000006', 'admin'),
    ('5eed0000-0000-4000-8000-000000000106', '5eed0000-0000-4000-8000-000000000007', 'member'),
    ('5eed0000-0000-4000-8000-000000000106', '5eed0000-0000-4000-8000-000000000008', 'member'),
    ('5eed0000-0000-4000-8000-000000000132', '5eed0000-0000-4000-8000-000000000010', 'admin'),
    ('5eed0000-0000-4000-8000-000000000132', '5eed0000-0000-4000-8000-000000000002', 'member'),
    ('5eed0000-0000-4000-8000-000000000133', '5eed0000-0000-4000-8000-000000000005', 'admin'),
    ('5eed0000-0000-4000-8000-000000000133', '5eed0000-0000-4000-8000-000000000009', 'member'),
    ('5eed0000-0000-4000-8000-000000000109', '5eed0000-0000-4000-8000-000000000003', 'member'),
    ('5eed0000-0000-4000-8000-000000000109', '5eed0000-0000-4000-8000-000000000009', 'member'),
    ('5eed0000-0000-4000-8000-000000000110', '5eed0000-0000-4000-8000-000000000007', 'member'),
    ('5eed0000-0000-4000-8000-000000000110', '5eed0000-0000-4000-8000-000000000008', 'member')
ON CONFLICT DO NOTHING;

-- Posts. Events ...0201-0211 (0207-0211 took place), needs ...0212-0216, offers ...0217-0225.
INSERT INTO events (id, community_id, kind, name, description, starts_at, place, location, type, status,
                    capacity, created_by) VALUES
    -- Upcoming events
    ('5eed0000-0000-4000-8000-000000000201', '5eed0000-0000-4000-8000-000000000105', 'event',
     'Clean-up at Fröttmaninger Heide',
     'Gloves and bags provided. We''ll sweep the paths around the heath, sort what we find and finish with coffee and cake at the viewpoint. Families and kids welcome!',
     date_trunc('day', now()) + interval '3 days 10 hours', 'Fröttmaninger Heide, main entrance',
     ST_SetSRID(ST_MakePoint(11.6020, 48.2105), 4326)::geography, 'cleanup', 'planned', NULL,
     '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000202', '5eed0000-0000-4000-8000-000000000106', 'event',
     'Sunrise 8K along the Isar',
     'Easy-paced 8 km from Flaucher to the Deutsches Museum and back. Everyone gets a croissant at the end. Pace: about 6:00 min/km.',
     date_trunc('day', now()) + interval '2 days 7 hours', 'Flaucher, Isarbrücke',
     ST_SetSRID(ST_MakePoint(11.5580, 48.1073), 4326)::geography, 'sport', 'planned', NULL,
     '5eed0000-0000-4000-8000-000000000006'),
    ('5eed0000-0000-4000-8000-000000000203', '5eed0000-0000-4000-8000-000000000105', 'event',
     'Community garden planting day',
     'We''re planting herbs, tomatoes and sunflowers in the new raised beds. Bring a watering can if you have one. Seeds, soil and snacks are on us.',
     date_trunc('day', now()) + interval '6 days 14 hours', 'Gemeinschaftsgarten Ackermannbogen',
     ST_SetSRID(ST_MakePoint(11.5555, 48.1745), 4326)::geography, 'garden', 'planned', 20,
     '5eed0000-0000-4000-8000-000000000005'),
    ('5eed0000-0000-4000-8000-000000000204', '5eed0000-0000-4000-8000-000000000101', 'event',
     'Repair Café: bring your broken things',
     'Toasters, bikes, lamps, jeans: volunteers help you fix it instead of tossing it. Tea and waffles for everyone.',
     date_trunc('day', now()) + interval '9 days 15 hours', 'Nachbarschaftstreff Giesing',
     ST_SetSRID(ST_MakePoint(11.5800, 48.1180), 4326)::geography, 'repair', 'planned', NULL,
     '5eed0000-0000-4000-8000-000000000010'),
    ('5eed0000-0000-4000-8000-000000000205', '5eed0000-0000-4000-8000-000000000101', 'event',
     'Critical Mass Ride',
     'Monthly ride through the city center. Lights on, good mood on. We meet at Marienplatz and roll out at 18:30.',
     date_trunc('day', now()) + interval '5 days 18 hours', 'Marienplatz',
     ST_SetSRID(ST_MakePoint(11.5755, 48.1374), 4326)::geography, 'cycling', 'planned', NULL,
     '5eed0000-0000-4000-8000-000000000008'),
    ('5eed0000-0000-4000-8000-000000000206', '5eed0000-0000-4000-8000-000000000105', 'event',
     'Neighbors'' summer picnic',
     'Bring a blanket and something to share. We''ll have games for kids and a small swap table for books and plants.',
     date_trunc('day', now()) + interval '12 days 16 hours', 'Park am Ackermannbogen',
     ST_SetSRID(ST_MakePoint(11.5590, 48.1722), 4326)::geography, 'social', 'planned', NULL,
     '5eed0000-0000-4000-8000-000000000005'),
    -- Events that took place (0207-0210 are posted below, 0211 is waiting to be posted)
    ('5eed0000-0000-4000-8000-000000000207', '5eed0000-0000-4000-8000-000000000101', 'event',
     'Isar riverbank clean-up', 'A sunny Saturday on the Isar with 31 volunteers.',
     date_trunc('day', now()) - interval '2 days' + interval '10 hours', 'Isar, Wittelsbacherbrücke',
     ST_SetSRID(ST_MakePoint(11.5640, 48.1260), 4326)::geography, 'cleanup', 'took_place', NULL,
     '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000208', '5eed0000-0000-4000-8000-000000000106', 'event',
     'Saturday long run: 15K', 'Long run through Englischer Garten.',
     date_trunc('day', now()) - interval '4 days' + interval '8 hours', 'Chinesischer Turm',
     ST_SetSRID(ST_MakePoint(11.5922, 48.1523), 4326)::geography, 'sport', 'took_place', NULL,
     '5eed0000-0000-4000-8000-000000000006'),
    ('5eed0000-0000-4000-8000-000000000209', '5eed0000-0000-4000-8000-000000000105', 'event',
     'Tree planting in Freimann', 'Twelve young trees planted along the Mittlerer Ring.',
     date_trunc('day', now()) - interval '8 days' + interval '11 hours', 'Freimann, Parkstraße',
     ST_SetSRID(ST_MakePoint(11.6080, 48.1990), 4326)::geography, 'garden', 'took_place', NULL,
     '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000210', '5eed0000-0000-4000-8000-000000000105', 'event',
     'Winter clothes drive', 'Collecting warm clothes for families who just arrived in Freimann.',
     date_trunc('day', now()) - interval '6 days' + interval '14 hours', 'Nachbarschaftstreff Freimann',
     ST_SetSRID(ST_MakePoint(11.6100, 48.1960), 4326)::geography, 'social', 'took_place', NULL,
     '5eed0000-0000-4000-8000-000000000009'),
    ('5eed0000-0000-4000-8000-000000000211', '5eed0000-0000-4000-8000-000000000105', 'event',
     'Neighborhood flea market', 'Courtyard flea market with more than 20 tables.',
     date_trunc('day', now()) - interval '1 day' + interval '11 hours', 'Innenhof Ackermannbogen',
     ST_SetSRID(ST_MakePoint(11.5570, 48.1730), 4326)::geography, 'social', 'took_place', NULL,
     '5eed0000-0000-4000-8000-000000000009'),
    -- Needs: a person or charity is searching for something (type = SkillCategory case name)
    ('5eed0000-0000-4000-8000-000000000212', '5eed0000-0000-4000-8000-000000000105', 'need',
     'Food donations for the Freimann food bank',
     'Our food bank hands out groceries every Thursday. We are short on rice, pasta, tinned vegetables and baby food. Drop off anything unopened.',
     NULL, 'Nachbarschaftstreff Freimann', ST_SetSRID(ST_MakePoint(11.6100, 48.1960), 4326)::geography,
     'care', 'open', NULL, '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000213', '5eed0000-0000-4000-8000-000000000101', 'need',
     'Winter coats for newly arrived families',
     'Several families just moved into the shelter in Milbertshofen. Warm coats in all sizes, especially for kids, would help a lot.',
     NULL, 'Milbertshofen', ST_SetSRID(ST_MakePoint(11.5700, 48.1850), 4326)::geography,
     'care', 'open', NULL, '5eed0000-0000-4000-8000-000000000004'),
    ('5eed0000-0000-4000-8000-000000000214', '5eed0000-0000-4000-8000-000000000105', 'need',
     'Help setting up my new laptop',
     'Need a hand with email, backups and printer setup. About an hour, I''ll make tea!',
     NULL, 'Freimann', ST_SetSRID(ST_MakePoint(11.6110, 48.1975), 4326)::geography,
     'tech', 'open', 1, '5eed0000-0000-4000-8000-000000000003'),
    ('5eed0000-0000-4000-8000-000000000215', '5eed0000-0000-4000-8000-000000000105', 'need',
     'Carrying a sofa to the 3rd floor',
     'No elevator, 2 people are not enough. Pizza after!',
     date_trunc('day', now()) + interval '4 days 11 hours', 'Freimann, Hochstraße',
     ST_SetSRID(ST_MakePoint(11.6050, 48.1940), 4326)::geography,
     'moving', 'open', 3, '5eed0000-0000-4000-8000-000000000008'),
    ('5eed0000-0000-4000-8000-000000000216', '5eed0000-0000-4000-8000-000000000101', 'need',
     'German conversation partner',
     'I moved here recently and would love to practice casual German over coffee once a week.',
     NULL, 'Anywhere in Munich', NULL, 'language', 'open', 1, '5eed0000-0000-4000-8000-000000000009'),
    -- Offers: someone gives something away (type = ResourceCategory case name)
    ('5eed0000-0000-4000-8000-000000000217', '5eed0000-0000-4000-8000-000000000105', 'offer',
     '24" Dell monitor', 'Works perfectly, just upgraded. HDMI and DisplayPort cables included.',
     NULL, 'Freimann, near U-Bahn', ST_SetSRID(ST_MakePoint(11.6105, 48.1990), 4326)::geography,
     'electronics', 'open', 1, '5eed0000-0000-4000-8000-000000000002'),
    ('5eed0000-0000-4000-8000-000000000218', '5eed0000-0000-4000-8000-000000000105', 'offer',
     'Kids'' bike, 16 inch', 'Blue, training wheels included. Outgrown by my daughter, needs a new owner.',
     NULL, 'Ackermannbogen', ST_SetSRID(ST_MakePoint(11.5580, 48.1735), 4326)::geography,
     'bikes', 'open', 1, '5eed0000-0000-4000-8000-000000000001'),
    ('5eed0000-0000-4000-8000-000000000219', '5eed0000-0000-4000-8000-000000000105', 'offer',
     'Apples from my tree', 'Way too many! Come with a bag or basket and pick as many as you like.',
     NULL, 'Freimann, Garden', ST_SetSRID(ST_MakePoint(11.6070, 48.1955), 4326)::geography,
     'food', 'open', NULL, '5eed0000-0000-4000-8000-000000000005'),
    ('5eed0000-0000-4000-8000-000000000220', '5eed0000-0000-4000-8000-000000000101', 'offer',
     'Bookshelf (white)', 'Solid shelf, 80 × 200 cm. You''d need to pick it up and carry it down two floors.',
     NULL, 'Schwabing', ST_SetSRID(ST_MakePoint(11.5800, 48.1650), 4326)::geography,
     'furniture', 'open', 1, '5eed0000-0000-4000-8000-000000000009'),
    ('5eed0000-0000-4000-8000-000000000221', '5eed0000-0000-4000-8000-000000000105', 'offer',
     '20 moving boxes', 'Sturdy boxes, used once. Great for your next move. Free to a good home.',
     NULL, 'Freimann, Hochstraße', ST_SetSRID(ST_MakePoint(11.6050, 48.1940), 4326)::geography,
     'other', 'open', 1, '5eed0000-0000-4000-8000-000000000008'),
    ('5eed0000-0000-4000-8000-000000000222', '5eed0000-0000-4000-8000-000000000101', 'offer',
     'Garden tool set', 'Spade, rake, hand trowel and gloves. Lightly used, still sharp.',
     NULL, 'Milbertshofen', ST_SetSRID(ST_MakePoint(11.5700, 48.1850), 4326)::geography,
     'garden', 'open', 1, '5eed0000-0000-4000-8000-000000000004'),
    ('5eed0000-0000-4000-8000-000000000223', '5eed0000-0000-4000-8000-000000000105', 'offer',
     'Paperbacks (German & English)', 'About 30 novels and a few cookbooks. Take what you like, leave the rest.',
     NULL, 'Freimann', ST_SetSRID(ST_MakePoint(11.6115, 48.1968), 4326)::geography,
     'books', 'open', NULL, '5eed0000-0000-4000-8000-000000000003'),
    ('5eed0000-0000-4000-8000-000000000224', '5eed0000-0000-4000-8000-000000000101', 'offer',
     'Road bike, 56 cm', 'Needs new brake pads, otherwise in good shape. Great project for the Bike Repair crowd!',
     NULL, 'Haidhausen', ST_SetSRID(ST_MakePoint(11.5968, 48.1333), 4326)::geography,
     'bikes', 'open', 1, '5eed0000-0000-4000-8000-000000000006'),
    ('5eed0000-0000-4000-8000-000000000225', '5eed0000-0000-4000-8000-000000000105', 'offer',
     'Warm winter jackets', 'Three adult jackets (M, L, XL), clean and in good shape. For anyone who needs one.',
     NULL, 'Freimann', ST_SetSRID(ST_MakePoint(11.6090, 48.1950), 4326)::geography,
     'other', 'open', 3, '5eed0000-0000-4000-8000-000000000007')
ON CONFLICT DO NOTHING;

-- The garden day (capacity 20) is still looking for people: shows as a reminder card in the newsfeed.
UPDATE events SET reminder_at = now() - interval '2 hours', reminder_message = 'We still need a few more hands!'
 WHERE id = '5eed0000-0000-4000-8000-000000000203' AND reminder_at IS NULL;

-- Newsfeed: posted events with caption, story and impact
UPDATE events SET posted_at = v.posted_at, caption = v.caption, story = v.story
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000207', now() - interval '3 hours',
     '31 neighbors, 14 full bags and one very proud dog. Thank you all! 🌱',
     'We met at the Wittelsbacherbrücke at ten, handed out gloves and bags and split into five groups along the riverbank. By noon the paths were clean, the bags were full and we celebrated with coffee on the gravel bank.'),
    ('5eed0000-0000-4000-8000-000000000208', now() - interval '30 hours',
     'Perfect weather and 42 happy legs. Same time next week?',
     'Forty-two runners, one long loop through the Englischer Garten, and not a single cloud. We started at the Chinese Tower, followed the Eisbach and finished with pretzels.'),
    ('5eed0000-0000-4000-8000-000000000209', now() - interval '7 days',
     'Twelve new trees for the neighborhood. We''ll water them in turns, sign up in the group!',
     'Twelve young trees, a handful of spades and a lot of mud. With the help of the district garden office we planted them along the Mittlerer Ring.'),
    ('5eed0000-0000-4000-8000-000000000210', now() - interval '5 days',
     '120 donations for families who just arrived. Thank you, Freimann!',
     'Coats, scarves, boots and a whole box of children''s hats. Everything is sorted and on its way to the families.')
) AS v(id, posted_at, caption, story)
WHERE events.id = v.id::uuid AND events.posted_at IS NULL;

INSERT INTO event_impact_tags (event_id, tag_id, amount)
SELECT v.event_id::uuid, t.id, v.amount
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000207', 'litter-bags', 14),
    ('5eed0000-0000-4000-8000-000000000208', 'km-run', 630),
    ('5eed0000-0000-4000-8000-000000000210', 'donations', 120)
) AS v(event_id, slug, amount)
JOIN impact_tags t ON t.slug = v.slug
ON CONFLICT DO NOTHING;

-- Participants: every post has its author as organizer (as the API does), plus the people who joined
INSERT INTO event_participants (event_id, user_id, role)
SELECT id, created_by, 'organizer' FROM events
WHERE starts_with(id::text, '5eed0000-') AND created_by IS NOT NULL
ON CONFLICT DO NOTHING;

INSERT INTO event_participants (event_id, user_id, role)
SELECT v.event_id::uuid, ('5eed0000-0000-4000-8000-0000000000' || v.user_no)::uuid, 'participant'
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000201', '02'), ('5eed0000-0000-4000-8000-000000000201', '03'),
    ('5eed0000-0000-4000-8000-000000000202', '07'), ('5eed0000-0000-4000-8000-000000000202', '08'),
    ('5eed0000-0000-4000-8000-000000000203', '09'), ('5eed0000-0000-4000-8000-000000000203', '04'),
    ('5eed0000-0000-4000-8000-000000000204', '02'), ('5eed0000-0000-4000-8000-000000000204', '09'),
    ('5eed0000-0000-4000-8000-000000000204', '08'), ('5eed0000-0000-4000-8000-000000000204', '07'),
    ('5eed0000-0000-4000-8000-000000000205', '06'), ('5eed0000-0000-4000-8000-000000000205', '03'),
    ('5eed0000-0000-4000-8000-000000000205', '05'), ('5eed0000-0000-4000-8000-000000000205', '02'),
    ('5eed0000-0000-4000-8000-000000000206', '01'), ('5eed0000-0000-4000-8000-000000000206', '09'),
    ('5eed0000-0000-4000-8000-000000000207', '02'), ('5eed0000-0000-4000-8000-000000000207', '03'),
    ('5eed0000-0000-4000-8000-000000000207', '04'), ('5eed0000-0000-4000-8000-000000000207', '05'),
    ('5eed0000-0000-4000-8000-000000000207', '06'),
    ('5eed0000-0000-4000-8000-000000000208', '07'), ('5eed0000-0000-4000-8000-000000000208', '08'),
    ('5eed0000-0000-4000-8000-000000000209', '05'), ('5eed0000-0000-4000-8000-000000000209', '09'),
    ('5eed0000-0000-4000-8000-000000000209', '02'),
    ('5eed0000-0000-4000-8000-000000000210', '01'), ('5eed0000-0000-4000-8000-000000000210', '05'),
    ('5eed0000-0000-4000-8000-000000000211', '04'), ('5eed0000-0000-4000-8000-000000000211', '03'),
    ('5eed0000-0000-4000-8000-000000000211', '05'),
    ('5eed0000-0000-4000-8000-000000000212', '05'), ('5eed0000-0000-4000-8000-000000000212', '09'),
    ('5eed0000-0000-4000-8000-000000000214', '02'),
    ('5eed0000-0000-4000-8000-000000000215', '06'), ('5eed0000-0000-4000-8000-000000000215', '07'),
    ('5eed0000-0000-4000-8000-000000000218', '03')
) AS v(event_id, user_no)
ON CONFLICT DO NOTHING;

-- Reactions on the posted events
INSERT INTO event_reactions (event_id, user_id, reaction)
SELECT v.event_id::uuid, ('5eed0000-0000-4000-8000-0000000000' || v.user_no)::uuid, v.reaction
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000207', '02', 'party'), ('5eed0000-0000-4000-8000-000000000207', '03', 'party'),
    ('5eed0000-0000-4000-8000-000000000207', '04', 'heart'), ('5eed0000-0000-4000-8000-000000000207', '05', 'wow'),
    ('5eed0000-0000-4000-8000-000000000208', '07', 'party'), ('5eed0000-0000-4000-8000-000000000208', '08', 'heart'),
    ('5eed0000-0000-4000-8000-000000000209', '05', 'heart'), ('5eed0000-0000-4000-8000-000000000209', '09', 'party'),
    ('5eed0000-0000-4000-8000-000000000210', '01', 'heart'), ('5eed0000-0000-4000-8000-000000000210', '03', 'wow')
) AS v(event_id, user_no, reaction)
ON CONFLICT DO NOTHING;

-- Group chats: one per post (...03xx for post ...02xx) and one per community (...04xx for ...01xx)
INSERT INTO chats (id, kind, event_id)
SELECT overlay(id::text PLACING '3' FROM 34)::uuid, 'event', id FROM events WHERE starts_with(id::text, '5eed0000-')
ON CONFLICT DO NOTHING;

INSERT INTO chats (id, kind, community_id)
SELECT overlay(id::text PLACING '4' FROM 34)::uuid, 'community', id FROM communities WHERE starts_with(id::text, '5eed0000-')
ON CONFLICT DO NOTHING;

-- Messages (...05xx)
INSERT INTO messages (id, chat_id, user_id, text, created_at)
SELECT v.id::uuid, v.chat_id::uuid, ('5eed0000-0000-4000-8000-0000000000' || v.user_no)::uuid, v.text,
       now() - make_interval(mins => v.minutes_ago)
FROM (VALUES
    ('5eed0000-0000-4000-8000-000000000501', '5eed0000-0000-4000-8000-000000000301', '01', 'Hi all! Meeting at the main entrance at 10. Gloves and bags are on me.', 600),
    ('5eed0000-0000-4000-8000-000000000502', '5eed0000-0000-4000-8000-000000000301', '02', 'I''ll bring a cargo bike for the full bags.', 420),
    ('5eed0000-0000-4000-8000-000000000503', '5eed0000-0000-4000-8000-000000000301', '03', 'Amazing, see you there 🙌', 380),
    ('5eed0000-0000-4000-8000-000000000504', '5eed0000-0000-4000-8000-000000000302', '06', 'Forecast looks great: 11°C and dry.', 300),
    ('5eed0000-0000-4000-8000-000000000505', '5eed0000-0000-4000-8000-000000000302', '07', 'Is there still room at the 6:00 pace group?', 240),
    ('5eed0000-0000-4000-8000-000000000506', '5eed0000-0000-4000-8000-000000000302', '06', 'Sure, we''ll split in two groups.', 200),
    ('5eed0000-0000-4000-8000-000000000507', '5eed0000-0000-4000-8000-000000000303', '05', 'I''ll pick up the seeds on Friday. Who can bring watering cans?', 1500),
    ('5eed0000-0000-4000-8000-000000000508', '5eed0000-0000-4000-8000-000000000303', '09', 'I''ll bring snacks and my kids 😄', 1300),
    ('5eed0000-0000-4000-8000-000000000509', '5eed0000-0000-4000-8000-000000000304', '10', 'We still need two volunteers for electronics!', 2200),
    ('5eed0000-0000-4000-8000-000000000510', '5eed0000-0000-4000-8000-000000000305', '08', 'Lights on, bells ready.', 800),
    ('5eed0000-0000-4000-8000-000000000511', '5eed0000-0000-4000-8000-000000000307', '01', 'Thank you all! We collected 14 bags 🎉', 2800),
    ('5eed0000-0000-4000-8000-000000000512', '5eed0000-0000-4000-8000-000000000312', '01', 'Thursday is our busiest day, drop-offs before noon help most.', 900),
    ('5eed0000-0000-4000-8000-000000000513', '5eed0000-0000-4000-8000-000000000315', '08', 'We need one more person, then we''re set.', 400),
    ('5eed0000-0000-4000-8000-000000000514', '5eed0000-0000-4000-8000-000000000405', '01', 'Welcome to Freimann! Say hi and tell us what you could use a hand with.', 4000),
    ('5eed0000-0000-4000-8000-000000000515', '5eed0000-0000-4000-8000-000000000401', '08', 'Critical Mass is on Friday, everyone welcome 🚲', 700)
) AS v(id, chat_id, user_no, text, minutes_ago)
ON CONFLICT DO NOTHING;
