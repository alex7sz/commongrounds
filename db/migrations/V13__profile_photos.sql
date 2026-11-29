-- V13: profile photos. users.photo_key is the object name in the photo store (users/<user>/<uuid>.<ext>),
-- NULL while the person has not set a photo (the app shows initials).
ALTER TABLE users ADD COLUMN photo_key text;
