# API and data model

All endpoints except `/health`, `/auth/*` and `/impact-tags` need `Authorization: Bearer <token>`.
JSON is snake_case; ids are UUIDs; times are ISO 8601 with time zone. Errors: `{"detail": "..."}`
(422 from validation has a list instead). Live spec: `GET /docs` on a running backend.

## Endpoints
| Method, path | What |
|---|---|
| `POST /auth/apple` `{identity_token, name?}` | Sign in with Apple → `{access_token, user_id}` |
| `POST /auth/email/register` `{email, password, name}` | Create a regular email account. Returns `{access_token, user_id}`, or `{verification_required: true}` (no session) when the account must be confirmed by email first (`SMTP_HOST` + `REQUIRE_EMAIL_VERIFICATION=1`) |
| `POST /auth/email/login` `{email, password}` | Sign in with a regular email account |
| `POST /auth/email/verify` `{token}` | Consume a one-time email verification token |
| `GET /auth/email/confirm?token=` | Small HTML page with a Confirm button (linked from the confirmation email; calls `POST /auth/email/verify`). Emails are only sent when `SMTP_HOST` and `REQUIRE_EMAIL_VERIFICATION=1` are set; `PUBLIC_BASE_URL` sets the link's host |
| `POST /auth/password-reset/request` `{email}` | Send a password reset email (always returns a generic response) |
| `POST /auth/password-reset/confirm` `{token, new_password}` | Consume a one-time password reset token |
| `POST /auth/charity/register` `{email, password, name, legal_name, website_url, donation_url, city, demo_code?}` | Create a charity account; pending until verified, except the local-only demo code |
| `POST /auth/dev` `{name}` | Dev login (only `DEV_LOGIN=1`, else 404); one user per name |
| `GET /me` | `{id, name, email, account_type, photo_url, created_at}` |
| `PUT /me/photo` (multipart `file`) | Set or replace my profile photo (JPEG/PNG/HEIC by magic bytes, ≤ 5 MB) → the `/me` object; the old file is deleted |
| `DELETE /me/photo` | 204; back to initials |
| `GET /me/charity` | Current charity profile, including `verification_status` and external donation link |
| `POST /charities/{id}/verify` (`X-Admin-Token`) | Verify a charity when the backend has an admin token configured |
| `GET /admin/charities/pending` (`X-Admin-Token`) | List pending charity applications for review |
| `POST /charities/{id}/reject` (`X-Admin-Token`) | Reject a charity application |
| `POST /communities` `{name, description?, kind, lat, lon, radius_m, boundary?}` | Create; creator becomes admin; community chat created. `boundary` = GeoJSON Polygon/MultiPolygon (≤ 5000 points). 409 if the same community already exists (same type + name within 25 km, or city/neighborhood center within 500 m) |
| `PATCH /communities/{id}` `{name?, description?, lat?+lon?, radius_m?, boundary?}` | Admin only (403). Omitted = unchanged, `boundary: null` clears. Seeded communities (`slug`) refuse location fields (403) |
| `DELETE /communities/{id}` | Admin only; 403 for seeded communities; cascades members, chat, posts |
| `GET /communities/{id}/members` | Members only: `[{user_id, name, photo_url, role, joined_at}]`, admins first |
| `PATCH /communities/{id}/members/{user_id}` `{role}` | Admin only; 409 when it would leave no admin |
| `DELETE /communities/{id}/members/{user_id}` | Admin only; 409 for the last admin |
| `GET /me/communities` | Communities I am a member of |
| `GET /communities/nearby?lat&lon&max_km=25` | Nearest first, with `distance_km` |
| `GET /communities/{id}` | One community |
| `POST /communities/{id}/join`, `/leave` | 204; leave is 409 for the only admin |
| `POST /communities/{id}/events` `{kind, name, description?, starts_at?, place?, lat?, lon?, type?, capacity?}` | Create a post (members only); organizer = me; group chat created |
| `GET /communities/{id}/events?kind=` | Posts of one community |
| `GET /events?kind=&lat=&lon=` | Posts in all my communities; lat/lon add `distance_km` |
| `GET /events/{id}` | One post |
| `POST /events/{id}/join`, `/leave` | 204; 409 if full / not open / organizer leaving |
| `PATCH /events/{id}/status` `{status}` | Organizer only; allowed values depend on kind |
| `PATCH /events/{id}` `{name?, description?, starts_at?, place?, lat?+lon?, type?, capacity?}` | Organizer edits a planned event; only sent fields change, `null` clears; 409 if not a planned event, 422 if capacity is below the joined count |
| `POST /events/{id}/reminder` `{message?}` | Organizer "calls for people" (message ≤ 280) for a planned event or an open request (not offers): it shows in `/news`. 409 if not planned/open / started / full / a reminder was sent in the last 24 h. `EventOut` has `reminder_at`, `reminder_message`, `spots_left` |
| `DELETE /events/{id}/reminder` | 204; organizer removes the reminder |
| `POST /events/{id}/post` `{caption?, story?, impacts: [{tag, amount}]}` | Organizer; the post must be finished (event `took_place`, request or offer `done`); puts it in the feed |
| `PATCH /events/{id}/post` `{caption?, story?, impacts: [{tag, amount}]}` | Organizer edits an already posted event: caption, story and impacts are replaced by what is sent; `posted_at` stays; 409 if not posted yet |
| `PUT` / `DELETE /events/{id}/reactions/{party,heart,wow}` | 204; PUT needs membership |
| `GET /news` | Posted events plus active reminders ("needs people") in my communities, newest first; a reminder card has `posted_at = null`. The iOS app builds its feed from `GET /events` with the same rule instead |
| `GET /impact-tags` | `[{slug, name, unit}]` |
| `GET /chats` | My chats (event, community, direct) with `members[{id,name,photo_url}]`, `last_message`, `unread`; messages carry `user_photo_url` |
| `POST /chats/direct` `{user_id}` | Get or create the private chat with that user |
| `GET /chats/{id}` | One chat (403 if I am not in it) |
| `GET /chats/{id}/messages?since=` | Oldest first, latest 200; poll with `since` = newest `created_at` |
| `POST /chats/{id}/messages` `{text}` | 201 message; also marks the chat read for me; pushes an APNs alert to the other members' registered devices when APNs is configured |
| `POST /chats/{id}/read` | 204; unread = messages from others after this |
| `POST /events/{id}/photos` (multipart `file`, optional `width`, `height`) | 201 `{id, url, uploaded_by, width, height, position, created_at}`; participants (offers: owner) |
| `PUT /events/{id}/photos/order` `{ids: [photo ids]}` | 204; organizer only; `ids` must list every photo of the post exactly once (else 422); the first is the cover |
| `DELETE /photos/{id}` | 204; uploader or organizer |
| `WS /chats/{id}/socket?token=` | Live chat stream; sends `message` and ephemeral `typing` events. Reconnect clients and use HTTP history to recover missed messages. |
| `POST /notifications/device-token` `{token, platform: "ios"}` | Register an APNs device token for chat pushes (204); moves the token away from any other user |
| `DELETE /notifications/device-token` `{token, platform: "ios"}` | Remove an APNs device token (204) |

Post response (`EventOut`, also used by `/news`): `id, community_id, kind, name, description, starts_at,
place, lat, lon, type, status, capacity, created_at, organizer_id, participants[{id,name,role,status,photo_url}],
participant_count, chat_id, distance_km, posted_at, caption, story, impacts[{slug,name,unit,amount}],
reactions{party: n,...}, my_reactions[], photos[{id,url,uploaded_by,width,height,position,created_at}]`.

Community response: `id, name, description, kind, slug, lat, lon, radius_m, boundary, created_at, member_count,
is_member, role, chat_id, posted_event_count, impact[{slug,name,unit,amount}]` (+ `distance_km` nearby).

## Tables (after V5)
| Table | Key columns / rules |
|---|---|
| `users` | `photo_key` (object name `users/<id>/<uuid>.<ext>`, NULL = no photo; `photo_url` in responses), nullable unique `apple_sub`, optional unique email, optional scrypt password hash, `account_type` (`member` or `charity`), `name` |
| `charities` | One profile per charity account: legal name, official website/donation URLs, city, and pending/verified status |
| `communities` | `location` geography point + `radius_m` (≤ 100 km), `boundary` jsonb GeoJSON outline (nullable), `kind` city/neighborhood/interest, `slug` unique nullable |
| `memberships` | (community, user), `role` member/admin |
| `events` | all posts: `kind` event/need/offer, `status` (per kind, DB-checked), `type`, `place`, `location`, `starts_at`, `capacity`, `posted_at`/`caption`/`story` (only when kind=event and took_place) |
| `event_participants` | (event, user), `role` organizer/participant, `status` pending/accepted |
| `event_reactions` | (event, user, reaction) reaction in party/heart/wow |
| `impact_tags` | `slug`, `name`, `unit`: litter-bags, km-run, donations |
| `event_impact_tags` | (event, tag), `amount` > 0 |
| `photos` | `event_id`, `storage_key` (object name `events/<event>/<photo>.jpg`, unique), `content_type`, `position`, `width`, `height` |
| `chats` | `kind` event/community/direct; `event_id` or `community_id` or `direct_key` (`<smaller uuid>:<larger uuid>`) |
| `chat_members` | members of direct chats (event/community chat members come from participants/memberships) |
| `chat_reads` | (chat, user) `last_read_at` for unread counts |
| `messages` | `chat_id`, `user_id` (null after account deletion), `text`, `created_at` |
| `device_tokens` | `(user_id, token)`, `platform`, `created_at`; APNs tokens are device-scoped and removable |

Deleting a user keeps their content (`created_by`, `messages.user_id`, `photos.uploaded_by` → NULL) and
removes memberships, participations, reactions and direct-chat memberships.
