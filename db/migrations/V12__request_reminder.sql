-- V12: requests (needs) and offers can be posted to the newsfeed once they are done, and open requests can
-- call for more helpers, not only events.
ALTER TABLE events DROP CONSTRAINT events_reminder_only_events;
ALTER TABLE events ADD CONSTRAINT events_reminder_only_events
    CHECK (reminder_at IS NULL OR kind IN ('event', 'need'));

ALTER TABLE events DROP CONSTRAINT events_posted_only_after_it_took_place;
ALTER TABLE events ADD CONSTRAINT events_posted_only_when_finished CHECK (
    posted_at IS NULL
    OR (kind = 'event' AND status = 'took_place')
    OR (kind <> 'event' AND status = 'done')
);
