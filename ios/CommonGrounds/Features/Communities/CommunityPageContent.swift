import Foundation

/// What the community page lists: the next events and the still-open requests and offers of one community.
struct CommunityPageContent {
    var upcomingEvents: [Event]
    var wanted: [WantedRequest]
    var offers: [OfferItem]
}

extension Store {
    func pageContent(for communityID: String, now: Date = .now) -> CommunityPageContent {
        CommunityPageContent(
            upcomingEvents: Array(events
                .filter { $0.communityID == communityID && $0.exchange == nil && $0.status == .upcoming && !$0.posted && $0.date >= now }
                .sorted { $0.date < $1.date }
                .prefix(3)),
            wanted: wanted.filter { $0.communityID == communityID && !$0.isFulfilled },
            offers: offers.filter { $0.communityID == communityID && !$0.isGiven })
    }
}
