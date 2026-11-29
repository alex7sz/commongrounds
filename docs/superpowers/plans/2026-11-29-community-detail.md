# Community Detail Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every place a community is shown opens one full community page with join/leave, chat, manage, events, posts, impact, map and (members only) the member list.

**Architecture:** Extend the existing `CommunityDetailView` (`ios/CommonGrounds/Features/Communities/CommunityDetailView.swift`). A small pure helper on `Store` selects what the page lists (testable). A `.opensCommunity(_:)` view modifier (same pattern as `OpensProfile.swift`) presents the page as a sheet from any entry point. iOS only; no backend change.

**Tech Stack:** SwiftUI, MapKit, XCTest (`ios/CommonGroundsTests`), xcodegen.

**Spec:** `docs/superpowers/specs/2026-11-29-community-detail-design.md`

## Global Constraints

- Branch `feat/community-detail`. Commit only when the user asks (AGENTS.md); the commit steps below are therefore "stage and wait".
- Views talk only to `Store` (`Mock/Store.swift`); backend calls live in `Core/`. Mock mode (email preview, `store.api == nil`) must keep working.
- Members list is members-only: show it only when `store.isJoined(id)`; non-members see the count and the text `Join to see who's in`.
- Reuse existing `community.impact` text; add no backend fields.
- A new Swift file needs `cd ios && xcodegen generate` (`project.yml` is the source).
- Update `docs/agents/index.md` only if where things live changes.

## Review Focus

- Community with no events / no wanted / no offers: those sections are hidden, not empty headers.
- Mock community with no `impact`, no boundary, no `imageName`: page still renders (gradient header, no impact/map section).
- Non-member opens page, joins from it: members row and Chat/Leave appear without reopening.
- Only admin taps Leave: existing block (`store.leaveBlockedID`) is shown, page stays consistent.
- Community id that is no longer in `store.communities` (left/deleted while open): page dismisses instead of showing blank.

---

### Task 1: Page content selection (pure, tested)

**Files:**
- Create: `ios/CommonGrounds/Features/Communities/CommunityPageContent.swift`
- Test: `ios/CommonGroundsTests/CommunityPageContentTests.swift`

**Interfaces:**
- Produces: `struct CommunityPageContent { var upcomingEvents: [Event]; var wanted: [WantedRequest]; var offers: [OfferItem] }` and `extension Store { func pageContent(for communityID: String, now: Date = .now) -> CommunityPageContent }`.

- [ ] **Step 1: Write failing tests** in `CommunityPageContentTests`: `testUpcomingEventsAreOnlyThisCommunitiesNext3SortedByDate` (5 events across 2 communities, mix of past and future → 3 future events of the asked community, ascending), `testPostedAndPastEventsAreExcluded` (events with `posted == true` or `date < now` are absent), `testWantedAndOffersAreFilteredByCommunity`, `testEmptyCommunityGivesEmptyContent`. Build `Store()` in mock mode and replace `store.events`, `store.wanted`, `store.offers` with fixtures (look at `PastEventVisibilityTests.swift` for how events/Store are constructed there).
- [ ] **Step 2: Run** `cd ios && xcodebuild test -project CommonGrounds.xcodeproj -scheme CommonGrounds -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:CommonGroundsTests/CommunityPageContentTests` → fails to compile (type missing).
- [ ] **Step 3: Implement** `pageContent(for:now:)` in the new file: events = `events` where `communityID` matches, `!posted`, `date >= now`, sorted ascending, `prefix(3)`; wanted/offers = items with matching `communityID` (skip finished ones if the model has a closed/done flag; check `WantedRequest`/`OfferItem` and the Wanted/Offered tabs for the rule they use to hide done items and reuse it). Run `xcodegen generate`.
- [ ] **Step 4: Re-run the command from Step 2** → all 4 tests PASS.
- [ ] **Step 5: Stage** the two files.

### Task 2: The full `CommunityDetailView`

**Files:**
- Modify: `ios/CommonGrounds/Features/Communities/CommunityDetailView.swift` (keep init `CommunityDetailView(communityID: String)`; the chat origin card at `ChatsView.swift:377` keeps working)
- Create: `ios/CommonGrounds/Features/Communities/CommunityMap.swift` (small read-only map of the outline)

**Interfaces:**
- Consumes: `Store.pageContent(for:)` (Task 1), `store.members(of:) async -> [CommunityMember]?`, `store.isJoined`, `store.toggleCommunity`, `store.community(_:)`, `store.boundaries[id]`, `CityBoundaries.all` / `DistrictBoundaries.all` (see `rings(_:)` in `CommunityFinderView.swift:70`; move that function to a shared `Store` extension `func rings(for: Community) -> [[CLLocationCoordinate2D]]?` and use it from both places), `ManageCommunityView(communityID:)`, `MembersView(communityID:)`.
- Produces: `struct CommunityMap: View { let community: Community; let rings: [[CLLocationCoordinate2D]]? }`.

- [ ] **Step 1: Implement the page** top to bottom per the spec: photo/gradient header; name, kind pill; `members · distance`; action row; About (`details`); Our impact (only if `impact` non-empty); Upcoming events (rows as today, each tapping opens the event the way the Events tab does: check how `EventsView` selects an event and use the same navigation, else leave rows non-tappable and say so in the report); Wanted and Offered sections (title, category, tap = same as above rule); `CommunityMap` section; Members row.
- [ ] **Step 2: Action row:** non-member `PrimaryButton("Join")` → `store.toggleCommunity(id)`; member: `Chat` (find the chat with `kind == .community && communityID == id`, open via `store.openChat(_:)`; check what it does and how `ChatsView` opens a community chat; hide the button if none exists) and `Leave` (`toggleCommunity`); admin: `Manage` presenting `ManageCommunityView` as a sheet.
- [ ] **Step 3: Members section** only when `store.isJoined(id)`: `.task { members = await store.members(of: id) }`, first 5 avatars (`AvatarView`, as in `MembersView.memberRow`), `+N` overflow, `See all` → `NavigationLink { MembersView(communityID:) }`. Non-members: `Text("Join to see who's in")` under the count. Reload members when `isJoined` flips (`.task(id: store.isJoined(id))`).
- [ ] **Step 4: If `store.community(id)` becomes nil**, dismiss (same `Color.clear.onAppear { dismiss() }` pattern as `ManageCommunityView`).
- [ ] **Step 5: Verify:** build (`scripts/check.sh --skip-ios` is backend only; use the `xcodebuild … build` line from `scripts/check.sh`) → succeeds. Launch in the simulator with `-devLogin <name>`, open the page for a joined and a non-joined seeded community, and confirm: header, sections hide when empty, Join/Leave flips the members row and buttons.
- [ ] **Step 6: Stage** the files.

### Task 3: `opensCommunity` modifier and entry points

**Files:**
- Create: `ios/CommonGrounds/Features/Communities/OpensCommunity.swift`
- Modify: `ProfileView.swift` (`communityCard`, ~line 183), `CommunityFinderView.swift` (`row`, line ~284), `EventsView.swift` (pill ~272, news detail ~356, event detail InfoRow ~499), `WantedView.swift` (~146), `OfferedView.swift` (~159); check `NewsfeedView.swift`, `ReminderCard.swift`, `TopHeader.swift` and wire any place that shows a community name/card.

**Interfaces:**
- Produces: `extension View { func opensCommunity(_ id: String?) -> some View }` — tap presents `NavigationStack { CommunityDetailView(communityID:) }` as a `.sheet` with a `CloseToolbarButton` (exists, used in `ManageCommunityView`); `nil`/empty id returns the content unchanged.

- [ ] **Step 1: Implement the modifier** like `OpensProfile.swift` (private `ViewModifier`, `@State private var show`, `.onTapGesture`, `.sheet`).
- [ ] **Step 2: Wire** each entry point listed above. Profile card: apply to the card but keep the gear button and context menu working (gear button sits in the overlay; verify taps on it do not open the page). Finder row: the row tap (`onTapGesture { focus(c) }`) becomes `opensCommunity(c.id)`; map pin tap keeps calling `focus`; Join button stays. Info rows / pills: `.opensCommunity(communityID)`.
- [ ] **Step 3: Verify in the simulator:** tap each entry point listed in the spec and confirm the page opens and closes; confirm gear/long-press on profile cards and Join on finder rows still work; confirm mock mode (email preview) opens the page.
- [ ] **Step 4: Run all iOS tests:** `cd ios && xcodebuild test -project CommonGrounds.xcodeproj -scheme CommonGrounds -destination 'platform=iOS Simulator,name=iPhone 16'` → PASS.
- [ ] **Step 5: Stage** the files.

### Task 4: Docs and final check

**Files:** Modify `docs/agents/index.md` (add `Features/Communities/CommunityDetailView.swift` as the single community page and `opensCommunity` as the way to open it, one line in "Where things live"); add a dated entry to `docs/agents/decisions.md`: member list visible to members only, the page is the one destination for every community tap.

- [ ] **Step 1: Edit both docs.**
- [ ] **Step 2: Run** `scripts/check.sh` → `==> All checks passed`.
- [ ] **Step 3: Stage everything; report and wait** for the user to ask for a commit/PR.
