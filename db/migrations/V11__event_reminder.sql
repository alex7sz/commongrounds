-- V11: an organizer can call for more people; active reminders show up in the community newsfeed.
ALTER TABLE events
    ADD COLUMN reminder_at timestamptz,
    ADD COLUMN reminder_message text,
    ADD CONSTRAINT events_reminder_message_length CHECK (reminder_message IS NULL OR char_length(reminder_message) <= 280),
    ADD CONSTRAINT events_reminder_only_events CHECK (reminder_at IS NULL OR kind = 'event');
