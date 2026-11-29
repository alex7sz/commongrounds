# Community detail page

Date: 2026-11-29. Approved in conversation.

## Intent
Everywhere a community can be tapped, it should open one real community page. Today `CommunityDetailView`
is a compact page reachable only from the community-chat origin card, with no actions, and most other
places (profile cards, finder rows, community names on event/wanted/offered screens) open nothing.

## Goals
- One shared `CommunityDetailView`, opened from every place a community is shown.
- The page is full enough to decide whether to join, and useful once you are a member.

## Non-goals
- Showing who is in a community to non-members (backend stays members-only, decided by the user).
- Member profiles, posting from the page, any change to privacy rules.
- New backend fields: reuse the existing `impact` text.

## Approaches
1. **One shared view, opened everywhere (chosen).** One place to maintain; matches the "views only talk to `Store`" rule.
2. A separate view per entry point: rejected, the same page would drift apart in several places.

## Design
- **Page, top to bottom:** photo header, name + kind, member count + distance, action row, About, Our impact
  (existing `impact` text), Upcoming events (next 3, tap opens the event), open Wanted and Offered posts of this
  community, small map with the community outline. Members row (avatars, "See all") only for members;
  non-members see the count and "Join to see who's in".
- **Actions:** non-member: Join. Member: Chat and Leave. Admin: also Manage (existing `ManageCommunityView`).
  Leave keeps the existing only-admin block (`store.leaveBlockedID`).
- **Entry points:** profile community cards (gear + long-press menu stay); finder rows (row tap opens the page,
  map-pin tap still focuses the map, Join button stays); community name/pill on event, wanted and offered
  screens; chat origin card (already works). Newsfeed cards and the top header are checked and wired if they
  show a community.
- **Backend:** none expected. Members come from `GET /communities/{id}/members` (members only). Mock mode
  (email preview) must keep working.
- **Left to the builder:** push vs. sheet per entry point depending on the surrounding `NavigationStack`,
  member loading/caching in `Store`/`Backend.swift`, map styling, empty states.
- **Docs:** update `docs/agents/index.md` if where-things-live changes.
